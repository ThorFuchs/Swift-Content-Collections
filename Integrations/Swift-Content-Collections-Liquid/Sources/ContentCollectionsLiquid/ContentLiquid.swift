import ContentCollections
import Foundation
import JSON
import Liquid

/// A projection problem: a value that cannot be represented in Liquid under the chosen policy.
public struct ContentLiquidError: Error, Sendable, Hashable, CustomStringConvertible {
    public let collection: String
    public let location: ContentLocation?
    public let pointer: String?
    public let message: String

    public var description: String {
        var text = "[\(collection)] "
        if let location { text = "\(location) " + text }
        text += message
        if let pointer { text += " (at \(pointer.isEmpty ? "/" : pointer))" }
        return text
    }
}

/// Exposes one `ContentSnapshot` to Liquid as plain Liquid 2.0 values.
///
/// The projection is computed once, in the initializer, so rendering never touches files or another generation.
///
/// Context shape:
/// - `collections.<name>`: an array of entries (records) or one entry (document)
/// - `views.<name>`: an array of entries, or for grouped views an array of `{ "key", "entries" }`
///
/// Each entry is its data fields plus `id` (records with IDs), `content` (Markdown HTML, when present)
/// and `source` (relative file path). With `.nested` projection the data goes under `data` instead.
public struct ContentLiquid: Sendable {
    /// Logical bounds for one temporary projection build, independent of Liquid admission limits.
    public struct ProjectionLimits: Sendable {
        public var maxNodes: Int
        public var maxSlots: Int
        public var maxTextBytes: Int
        /// Resident depth starts at zero for the `collections` and `views` values;
        /// each object member or array element adds one level.
        public var maxDepth: Int

        public init(maxNodes: Int = 1_000_000, maxSlots: Int = 1_000_000,
                    maxTextBytes: Int = 256 << 20, maxDepth: Int = 128) {
            self.maxNodes = maxNodes; self.maxSlots = maxSlots
            self.maxTextBytes = maxTextBytes; self.maxDepth = maxDepth
        }
    }
    /// How exact JSON numbers become Liquid's `Int` / `Double`.
    public enum NumberPolicy: Sendable, Hashable {
        /// Integers that fit `Int` become `.integer`; other numbers become `.number` only if the `Double` round-trips
        /// to the same decimal value (`0.1` does, `0.10000000000000000001` does not).
        /// Anything else is a projection error naming the field.
        case lossless
        /// Like `.lossless`, but numbers that are not exactly representable are passed as their exact decimal text.
        case string
    }

    /// Where an entry's data goes in its Liquid object.
    public enum Projection: Sendable, Hashable {
        /// Data fields at the top level, next to `id`, `content` and `source`. A data field with one of those names is an error.
        case flat
        /// Data under `data`; required for documents whose data is not an object.
        case nested
    }

    public struct Options: Sendable {
        public var numbers: NumberPolicy
        public var projection: Projection
        /// Per-collection overrides of `projection`.
        public var projections: [String: Projection]
        public var projectionLimits: ProjectionLimits
        public var residentProjectionLimits: ProjectionLimits

        public init(numbers: NumberPolicy = .lossless, projection: Projection = .flat, projections: [String: Projection] = [:],
                    projectionLimits: ProjectionLimits = .init(), residentProjectionLimits: ProjectionLimits = .init()) {
            self.numbers = numbers; self.projection = projection; self.projections = projections
            self.projectionLimits = projectionLimits; self.residentProjectionLimits = residentProjectionLimits
        }
    }

    /// A host assertion authorizing prepared Markdown HTML for selected collections.
    /// The host is responsible for the selected authors, content and HTML placement.
    public struct MarkdownPolicy: Sendable {
        public let collections: Set<String>
        public let identity: LiquidSystemPolicyIdentity

        /// The identity must describe a reviewed HTML flow-fragment policy and carry
        /// nonempty, versioned host policy bytes. It is not a safety certificate.
        public init(collections: Set<String>, identity: LiquidSystemPolicyIdentity) throws {
            try Task.checkCancellation()
            guard identity.context == .htmlFlowFragmentV1 else {
                throw LiquidSystemEnvironment.AdmissionError.invalidRepresentationContext
            }
            guard !identity.bytes.isEmpty else { throw MarkdownPolicyError.emptyIdentity }
            self.collections = collections
            self.identity = identity
        }

        /// Explicitly trust local authors for reviewed HTML flow-fragment placement.
        /// This does not sanitize HTML or establish the provenance of a snapshot.
        public static func trustedLocalAuthors(collections: Set<String>) throws -> Self {
            let identity = try LiquidSystemPolicyIdentity(
                role: "scc.markdown.trusted-local-authors.v1",
                bytes: Array("content-body-html-flow-v1".utf8), context: .htmlFlowFragmentV1)
            return try Self(collections: collections, identity: identity)
        }
    }

    public enum MarkdownPolicyError: Error, Sendable, Equatable {
        case emptyIdentity
    }

    public let snapshot: ContentSnapshot
    public let options: Options
    /// The root context: `collections` and `views`.
    public let context: LiquidObject
    /// Projected records by collection and ID, used by the lookup filters.
    private let byID: [String: [JSONKey: LiquidValue]]

    /// Projects the whole snapshot.
    /// - Throws: `ContentLiquidError` for a projection or limit failure, or `CancellationError`.
    public init(snapshot: ContentSnapshot, options: Options = .init()) throws {
        self.snapshot = snapshot; self.options = options
        let projector = Projector(options: options)
        var counts = try ProjectionCounts(options.projectionLimits)
        try counts.admit(nodes: 2, slots: 2, textBytes: 16, collection: "projection")
        var collections: [LiquidObject.Entry] = []
        var byID: [String: [JSONKey: LiquidValue]] = [:]
        for name in snapshot.collectionNames {
            try counts.admit(nodes: 1, slots: 1, textBytes: name.utf8.count, collection: name)
            if let records = try? snapshot.records(name) {
                try counts.admit(nodes: 1, slots: records.count, collection: name)
                var items: [LiquidValue] = []
                var ids: [JSONKey: LiquidValue] = [:]
                for entry in records {
                    let value = try projector.entry(entry, counts: &counts)
                    items.append(value)
                    if let id = entry.id {
                        try counts.admit(slots: 1, textBytes: id.utf8.count, collection: name, location: entry.location)
                        ids[JSONKey(id)] = value
                    }
                }
                try counts.admit(slots: 1, textBytes: name.utf8.count, collection: name)
                byID[name] = ids
                collections.append(.init(name, .array(items)))
            } else {
                collections.append(.init(name, try projector.entry(try snapshot.document(name), counts: &counts)))
            }
        }
        var views: [LiquidObject.Entry] = []
        for name in snapshot.viewNames {
            let view = try snapshot.view(name)
            try counts.admit(nodes: 1, slots: 1, textBytes: name.utf8.count, collection: view.collection)
            if let groups = view.groups {
                try counts.admit(slots: groups.count, collection: view.collection)
                let items = try groups.map { group -> LiquidValue in
                    try counts.admit(nodes: 2, slots: 2, textBytes: 10, collection: view.collection)
                    try counts.admit(slots: group.entries.count, collection: view.collection)
                    let key = try projector.value(group.key, collection: view.collection, location: nil, pointer: "", counts: &counts, depth: 0)
                    return .object(LiquidObject([.init("key", key), .init("entries", .array(try group.entries.map { try projector.entry($0, counts: &counts) }))]))
                }
                views.append(.init(name, .array(items)))
            } else {
                try counts.admit(slots: view.entries.count, collection: view.collection)
                views.append(.init(name, .array(try view.entries.map { try projector.entry($0, counts: &counts) })))
            }
        }
        context = LiquidObject([.init("collections", .object(LiquidObject(collections))), .init("views", .object(LiquidObject(views)))])
        self.byID = byID
    }

    /// The projected entry with this ID, or nil.
    public func entry(_ collection: String, id: String) -> LiquidValue? { byID[collection]?[JSONKey(id)] }

    /// Admits the existing projection as resident values for Liquid's closed-system profile.
    ///
    /// Each present value is decorated, so ordinary access and `.$value` use the same
    /// primary value. No descriptors or representations are prepared. Swift-Liquid
    /// validates the complete environment against `limits` before returning it.
    /// Values returned by custom filters are ordinary Liquid values.
    /// - Throws: `ContentLiquidError` for a temporary-build limit, `CancellationError`, or `LiquidSystemEnvironment.AdmissionError`.
    public func residentEnvironment(limits: LiquidSystemEnvironment.Limits = .default) throws -> LiquidSystemEnvironment {
        var counts = try ProjectionCounts(options.residentProjectionLimits)
        try counts.admit(slots: context.entries.count, collection: "projection")
        let entries = try context.entries.map { entry in
            try counts.admit(textBytes: entry.key.utf8.count, collection: "projection")
            return LiquidSystemValue.Entry(entry.key, try residentValue(entry.value, counts: &counts, collection: "projection"))
        }
        return try LiquidSystemEnvironment(entries, limits: limits)
    }

    /// Prepares selected entries' existing Markdown and HTML using a host policy.
    ///
    /// The source is the primary `body` value and the existing HTML is qualified
    /// as a flow fragment. Flat authored `body` fields in selected collections
    /// are errors; nested authored fields remain under `data.body`. The default
    /// resident environment and the ordinary projection are unchanged.
    public func residentEnvironment(markdown policy: MarkdownPolicy,
                                    limits: LiquidSystemEnvironment.Limits = .default) throws -> LiquidSystemEnvironment {
        var counts = try ProjectionCounts(options.residentProjectionLimits)
        return try prepareResident(markdown: policy, catalog: [:], descriptorLimits: .default, limits: limits, counts: &counts)
    }

    /// Admits directly authored property descriptors for the selected collections.
    /// Descriptor preparation can be combined with an explicit Markdown policy.
    /// Unknown collection names throw `ContentError.unknownCollection`.
    public func residentEnvironment(descriptors collections: Set<String>, markdown: MarkdownPolicy? = nil,
                                    descriptorLimits: LiquidSystemDescriptor.Limits = .default,
                                    limits: LiquidSystemEnvironment.Limits = .default) throws -> LiquidSystemEnvironment {
        try Task.checkCancellation()
        var counts = try ProjectionCounts(options.residentProjectionLimits)
        try counts.admit(slots: collections.count, collection: "projection")
        for name in collections { try counts.admit(textBytes: name.utf8.count, collection: "projection") }
        var catalog: [String: [JSONKey: ContentPropertyAnnotations]] = [:]
        for name in collections.sorted(by: { $0.utf8.lexicographicallyPrecedes($1.utf8) }) {
            try Task.checkCancellation()
            catalog[name] = try snapshot.annotations(in: name)
        }
        return try prepareResident(markdown: markdown, catalog: catalog, descriptorLimits: descriptorLimits, limits: limits, counts: &counts)
    }

    private func prepareResident(markdown policy: MarkdownPolicy?, catalog: [String: [JSONKey: ContentPropertyAnnotations]],
                                 descriptorLimits: LiquidSystemDescriptor.Limits,
                                 limits: LiquidSystemEnvironment.Limits, counts: inout ProjectionCounts) throws -> LiquidSystemEnvironment {
        let projector = Projector(options: options)
        try counts.admit(nodes: 4, slots: 2, textBytes: 16, collection: "projection")
        var collections: [LiquidSystemValue.Entry] = []
        for name in snapshot.collectionNames {
            try Task.checkCancellation()
            try counts.admit(slots: 1, textBytes: name.utf8.count, collection: name)
            if let records = try? snapshot.records(name) {
                try counts.admit(nodes: 2, slots: records.count, depth: 1, collection: name)
                let entries = try records.map { try projector.residentEntry($0, policy: policy, annotations: catalog[name] ?? [:], descriptorLimits: descriptorLimits, counts: &counts, depth: 2) }
                collections.append(.init(name, residentArray(entries)))
            } else {
                collections.append(.init(name, try projector.residentEntry(snapshot.document(name), policy: policy, annotations: catalog[name] ?? [:], descriptorLimits: descriptorLimits, counts: &counts, depth: 1)))
            }
        }
        var views: [LiquidSystemValue.Entry] = []
        for name in snapshot.viewNames {
            try Task.checkCancellation()
            let view = try snapshot.view(name)
            try counts.admit(nodes: 2, slots: 1, textBytes: name.utf8.count, depth: 1, collection: view.collection)
            if let groups = view.groups {
                try counts.admit(slots: groups.count, collection: view.collection)
                let items = try groups.map { group -> LiquidSystemValue in
                    try counts.admit(nodes: 4, slots: 2, textBytes: 10, depth: 2, collection: view.collection)
                    try counts.admit(slots: group.entries.count, depth: 3, collection: view.collection)
                    let key = try projector.value(group.key, collection: view.collection, location: nil, pointer: "", counts: &counts, depth: 3)
                    let entries = try group.entries.map { try projector.residentEntry($0, policy: policy, annotations: catalog[view.collection] ?? [:], descriptorLimits: descriptorLimits, counts: &counts, depth: 4) }
                    return residentObject([.init("key", try residentValue(key, counts: &counts, collection: view.collection, depth: 3)), .init("entries", residentArray(entries))])
                }
                views.append(.init(name, residentArray(items)))
            } else {
                try counts.admit(slots: view.entries.count, collection: view.collection)
                views.append(.init(name, residentArray(try view.entries.map { try projector.residentEntry($0, policy: policy, annotations: catalog[view.collection] ?? [:], descriptorLimits: descriptorLimits, counts: &counts, depth: 2) })))
            }
        }
        return try LiquidSystemEnvironment([
            .init("collections", residentObject(collections)),
            .init("views", residentObject(views)),
        ], limits: limits)
    }

    /// Lookup filters bound to this snapshot:
    /// - `{{ post.author | content_ref: "authors" }}` → the referenced entry (`nil` input → `nil`)
    /// - `{{ post.tags | content_refs: "tags" }}` → an array of entries
    ///
    /// An unknown collection or ID is a `LiquidFilterFailure`; references were already checked at load time.
    public var filters: [LiquidFilter] {
        let lookup = byID
        @Sendable func resolve(_ value: LiquidValue, _ arguments: [LiquidValue], filter: String) throws -> LiquidValue {
            guard arguments.count == 1, case .string(let collection) = arguments[0] else {
                throw LiquidFilterFailure("\(filter) needs one collection name argument")
            }
            guard let entries = lookup[collection] else { throw LiquidFilterFailure("\(filter): unknown records collection '\(collection)'") }
            let id: String
            switch value {
            case .null: return .null
            case .string(let text): id = text
            case .integer(let number): id = String(number)
            default: throw LiquidFilterFailure("\(filter) expects an ID string or integer")
            }
            guard let entry = entries[JSONKey(id)] else { throw LiquidFilterFailure("\(filter): no entry '\(id)' in '\(collection)'") }
            return entry
        }
        return [
            LiquidFilter("content_ref") { value, arguments, _ in try resolve(value, arguments, filter: "content_ref") },
            LiquidFilter("content_refs") { value, arguments, _ in
                switch value {
                case .null: return .array([])
                case .array(let items): return .array(try items.map { try resolve($0, arguments, filter: "content_refs") })
                default: throw LiquidFilterFailure("content_refs expects an array of IDs")
                }
            },
        ]
    }

    /// A Liquid engine with this snapshot's filters plus any of your own.
    public func engine(filters extra: [LiquidFilter] = [], limits: LiquidLimits = .default) throws -> LiquidEngine {
        try LiquidEngine(filters: filters + extra, limits: limits)
    }
}

/// Per-build logical counters. They are not shared with Liquid's native admission.
struct ProjectionCounts {
    let limits: ContentLiquid.ProjectionLimits
    private(set) var nodes = 0
    private(set) var slots = 0
    private(set) var textBytes = 0

    init(_ limits: ContentLiquid.ProjectionLimits) throws {
        try Task.checkCancellation()
        guard limits.maxNodes >= 0, limits.maxSlots >= 0, limits.maxTextBytes >= 0,
              limits.maxDepth >= 0, limits.maxDepth <= 128 else {
            throw ContentLiquidError(collection: "projection", location: nil, pointer: nil, message: "invalid projection limits")
        }
        self.limits = limits
    }

    mutating func admit(nodes newNodes: Int = 0, slots newSlots: Int = 0, textBytes newBytes: Int = 0,
                        depth: Int = 0, collection: String, location: ContentLocation? = nil,
                        pointer: String? = nil,
                        checkpoint: () throws -> Void = { try Task.checkCancellation() }) throws {
        try checkpoint()
        func checked(_ current: Int, _ amount: Int, _ maximum: Int, _ name: String) throws -> Int {
            let (next, overflow) = current.addingReportingOverflow(amount)
            guard amount >= 0, !overflow, next <= maximum else {
                throw ContentLiquidError(collection: collection, location: location, pointer: pointer, message: "projection exceeds \(name)")
            }
            return next
        }
        guard depth >= 0, depth <= limits.maxDepth else {
            throw ContentLiquidError(collection: collection, location: location, pointer: pointer, message: "projection exceeds maxDepth")
        }
        let nodeCount = try checked(nodes, newNodes, limits.maxNodes, "maxNodes")
        let slotCount = try checked(slots, newSlots, limits.maxSlots, "maxSlots")
        let byteCount = try checked(textBytes, newBytes, limits.maxTextBytes, "maxTextBytes")
        nodes = nodeCount; slots = slotCount; textBytes = byteCount
    }
}

private func residentArray(_ entries: [LiquidSystemValue]) -> LiquidSystemValue {
    .decorated(.init(primary: .array(entries)))
}

private func residentObject(_ entries: [LiquidSystemValue.Entry]) -> LiquidSystemValue {
    .decorated(.init(primary: .object(entries)))
}

private func residentValue(_ value: LiquidValue, descriptor: LiquidSystemDescriptor? = nil,
                           counts: inout ProjectionCounts, collection: String,
                           location: ContentLocation? = nil, depth: Int = 0) throws -> LiquidSystemValue {
    try counts.admit(nodes: 2, depth: depth, collection: collection, location: location)
    let primary: LiquidSystemValue
    switch value {
    case .array(let values):
        try counts.admit(slots: values.count, depth: depth, collection: collection, location: location)
        primary = .array(try values.map { try residentValue($0, counts: &counts, collection: collection, location: location, depth: depth + 1) })
    case .object(let object):
        try counts.admit(slots: object.entries.count, depth: depth, collection: collection, location: location)
        primary = .object(try object.entries.map { entry in
            try counts.admit(textBytes: entry.key.utf8.count, depth: depth, collection: collection, location: location)
            return .init(entry.key, try residentValue(entry.value, counts: &counts, collection: collection, location: location, depth: depth + 1))
        })
    case .string(let text):
        try counts.admit(textBytes: text.utf8.count, depth: depth, collection: collection, location: location)
        primary = .ordinary(value)
    default:
        primary = .ordinary(value)
    }
    return .decorated(.init(primary: primary, descriptor: descriptor))
}

/// Converts entries and JSON values to Liquid values.
struct Projector {
    let options: ContentLiquid.Options
    static let reserved: Set<String> = ["id", "content", "source"]

    func entry(_ entry: ContentEntry, counts: inout ProjectionCounts) throws -> LiquidValue {
        .object(try entryObject(entry, counts: &counts))
    }

    func entryObject(_ entry: ContentEntry, counts: inout ProjectionCounts, dataDepth: Int = 1) throws -> LiquidObject {
        try counts.admit(nodes: 1, collection: entry.collection, location: entry.location)
        let projection = options.projections[entry.collection] ?? options.projection
        var fields: [LiquidObject.Entry] = []
        if let id = entry.id {
            try counts.admit(nodes: 1, slots: 1, textBytes: id.utf8.count, collection: entry.collection, location: entry.location)
            fields.append(.init("id", .string(id)))
        }
        if let body = entry.body {
            try counts.admit(nodes: 1, slots: 1, textBytes: body.html.utf8.count, collection: entry.collection, location: entry.location)
            fields.append(.init("content", .string(body.html)))
        }
        try counts.admit(nodes: 1, slots: 1, textBytes: entry.location.file.utf8.count, collection: entry.collection, location: entry.location)
        fields.append(.init("source", .string(entry.location.file)))
        switch (projection, entry.data) {
        case (.flat, .object(let object)):
            for member in object.members {
                let key = member.key.string
                guard !Self.reserved.contains(key) else {
                    throw ContentLiquidError(collection: entry.collection, location: entry.location, pointer: "/" + key,
                                             message: "data field '\(key)' collides with the entry's '\(key)'; use nested projection for this collection")
                }
                try counts.admit(slots: 1, textBytes: key.utf8.count, collection: entry.collection, location: entry.location)
                fields.append(.init(key, try value(member.value, collection: entry.collection, location: entry.location, pointer: "/" + escape(key), counts: &counts, depth: dataDepth)))
            }
        case (.flat, _):
            throw ContentLiquidError(collection: entry.collection, location: entry.location, pointer: "",
                                     message: "document data is not an object; use nested projection for this collection")
        case (.nested, let data):
            try counts.admit(slots: 1, textBytes: 4, collection: entry.collection, location: entry.location)
            fields.append(.init("data", try value(data, collection: entry.collection, location: entry.location, pointer: "", counts: &counts, depth: dataDepth)))
        }
        return LiquidObject(fields)
    }

    func residentEntry(_ entry: ContentEntry, policy: ContentLiquid.MarkdownPolicy?,
                       annotations: [JSONKey: ContentPropertyAnnotations],
                       descriptorLimits: LiquidSystemDescriptor.Limits, counts: inout ProjectionCounts,
                       depth: Int) throws -> LiquidSystemValue {
        try Task.checkCancellation()
        try counts.admit(depth: depth, collection: entry.collection, location: entry.location)
        let selected = policy?.collections.contains(entry.collection) ?? false
        let projection = options.projections[entry.collection] ?? options.projection
        if selected, projection == .flat, case .object(let data) = entry.data,
           data.members.contains(where: { $0.key.string == "body" }) {
            throw ContentLiquidError(collection: entry.collection, location: entry.location, pointer: "/body",
                                     message: "data field 'body' collides with the resident Markdown body; use nested projection for this collection")
        }
        let object = try entryObject(entry, counts: &counts, dataDepth: depth + 1)
        try counts.admit(nodes: 2, slots: object.entries.count, depth: depth, collection: entry.collection, location: entry.location)
        func annotated(_ value: LiquidValue, key: String, depth: Int) throws -> LiquidSystemValue {
            guard let authored = annotations[JSONKey(key)] else { return try residentValue(value, counts: &counts, collection: entry.collection, location: entry.location, depth: depth) }
            var fields: [LiquidSystemDescriptor.Entry] = []
            if let title = authored.title {
                try counts.admit(slots: 1, textBytes: title.utf8.count, collection: entry.collection, location: entry.location)
                fields.append(.init("title", .text(title)))
            }
            if let description = authored.description {
                try counts.admit(slots: 1, textBytes: description.utf8.count, collection: entry.collection, location: entry.location)
                fields.append(.init("description", .text(description)))
            }
            if let deprecated = authored.deprecated {
                try counts.admit(slots: 1, collection: entry.collection, location: entry.location)
                fields.append(.init("deprecated", .boolean(deprecated)))
            }
            guard !fields.isEmpty else { return try residentValue(value, counts: &counts, collection: entry.collection, location: entry.location, depth: depth) }
            let descriptor = try LiquidSystemDescriptor(fields, limits: descriptorLimits)
            return try residentValue(value, descriptor: descriptor, counts: &counts, collection: entry.collection, location: entry.location, depth: depth)
        }
        var fields = try object.entries.map { field -> LiquidSystemValue.Entry in
            try counts.admit(textBytes: field.key.utf8.count, collection: entry.collection, location: entry.location)
            if projection == .nested, field.key == "data", case .object(let data) = field.value {
                try counts.admit(nodes: 2, slots: data.entries.count, depth: depth + 1, collection: entry.collection, location: entry.location)
                let members = try data.entries.map { member in
                    try counts.admit(textBytes: member.key.utf8.count, collection: entry.collection, location: entry.location)
                    return LiquidSystemValue.Entry(member.key, try annotated(member.value, key: member.key, depth: depth + 2))
                }
                return .init(field.key, residentObject(members))
            }
            if projection == .flat, case .object(let data) = entry.data, data[JSONKey(field.key)] != nil {
                return .init(field.key, try annotated(field.value, key: field.key, depth: depth + 1))
            }
            return .init(field.key, try residentValue(field.value, counts: &counts, collection: entry.collection, location: entry.location, depth: depth + 1))
        }
        if selected, let body = entry.body, let policy {
            try counts.admit(nodes: 2, slots: 1, textBytes: body.markdown.utf8.count, depth: depth + 1, collection: entry.collection, location: entry.location)
            try counts.admit(textBytes: body.html.utf8.count, collection: entry.collection, location: entry.location)
            try counts.admit(textBytes: policy.identity.bytes.count, collection: entry.collection, location: entry.location)
            let value = LiquidSystemValue.decorated(.init(primary: .ordinary(.string(body.markdown)),
                                                          html: .qualified(body.html, policy.identity)))
            fields.append(.init("body", value))
        }
        return residentObject(fields)
    }

    func value(_ json: JSON, collection: String, location: ContentLocation?, pointer: String,
               counts: inout ProjectionCounts, depth: Int) throws -> LiquidValue {
        try counts.admit(nodes: 1, depth: depth, collection: collection, location: location, pointer: pointer)
        switch json {
        case .null: return .null
        case .boolean(let flag): return .bool(flag)
        case .string(let text):
            try counts.admit(textBytes: text.utf8.count, depth: depth, collection: collection, location: location, pointer: pointer)
            return .string(text)
        case .number(let number):
            if let lexeme = number.originalLexeme {
                try counts.admit(textBytes: lexeme.utf8.count, depth: depth, collection: collection, location: location, pointer: pointer)
            }
            let value = try self.number(number, collection: collection, location: location, pointer: pointer)
            if case .string(let text) = value {
                try counts.admit(textBytes: text.utf8.count, depth: depth, collection: collection, location: location, pointer: pointer)
            }
            return value
        case .array(let items):
            try counts.admit(slots: items.count, depth: depth, collection: collection, location: location, pointer: pointer)
            return .array(try items.enumerated().map { try value($1, collection: collection, location: location, pointer: "\(pointer)/\($0)", counts: &counts, depth: depth + 1) })
        case .object(let object):
            try counts.admit(slots: object.count, depth: depth, collection: collection, location: location, pointer: pointer)
            return .object(LiquidObject(try object.members.map { member in
                try counts.admit(textBytes: member.key.string.utf8.count, depth: depth, collection: collection, location: location, pointer: pointer)
                return .init(member.key.string, try value(member.value, collection: collection, location: location, pointer: "\(pointer)/\(escape(member.key.string))", counts: &counts, depth: depth + 1))
            }))
        }
    }

    func number(_ number: JSONNumber, collection: String, location: ContentLocation?, pointer: String) throws -> LiquidValue {
        try Task.checkCancellation()
        if number.isInteger, let integer = try? number.integer(as: Int.self) { return .integer(integer) }
        try Task.checkCancellation()
        // A decimal round-trips when Swift's shortest Double text denotes the same value (0.1 does; 0.10000000000000000001 does not).
        if let double = try? number.doubleValue(policy: .rounded), double.isFinite,
           let back = try? JSONNumber(parsing: "\(double)"), back == number {
            return .number(double)
        }
        try Task.checkCancellation()
        switch options.numbers {
        case .string:
            let text = (try? number.numericText(style: .preserved)) ?? number.originalLexeme ?? ""
            try Task.checkCancellation()
            return .string(text)
        case .lossless:
            let text = (try? number.numericText(style: .preserved)) ?? "number"
            try Task.checkCancellation()
            throw ContentLiquidError(collection: collection, location: location, pointer: pointer,
                                     message: "\(text) cannot be represented exactly as a Liquid Int or Double; use the .string number policy or store it as a string")
        }
    }

    func escape(_ key: String) -> String {
        key.replacingOccurrences(of: "~", with: "~0").replacingOccurrences(of: "/", with: "~1")
    }
}
