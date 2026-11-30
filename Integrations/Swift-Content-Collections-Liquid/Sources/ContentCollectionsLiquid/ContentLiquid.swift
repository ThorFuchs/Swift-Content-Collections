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
    /// - Throws: `ContentLiquidError` for the first value that cannot be projected.
    public init(snapshot: ContentSnapshot, options: Options = .init()) throws {
        self.snapshot = snapshot; self.options = options
        let projector = Projector(options: options)
        var collections: [LiquidObject.Entry] = []
        var byID: [String: [JSONKey: LiquidValue]] = [:]
        for name in snapshot.collectionNames {
            if let records = try? snapshot.records(name) {
                var items: [LiquidValue] = []
                var ids: [JSONKey: LiquidValue] = [:]
                for entry in records {
                    let value = try projector.entry(entry)
                    items.append(value)
                    if let id = entry.id { ids[JSONKey(id)] = value }
                }
                byID[name] = ids
                collections.append(.init(name, .array(items)))
            } else {
                collections.append(.init(name, try projector.entry(try snapshot.document(name))))
            }
        }
        var views: [LiquidObject.Entry] = []
        for name in snapshot.viewNames {
            let view = try snapshot.view(name)
            if let groups = view.groups {
                let items = try groups.map { group -> LiquidValue in
                    let key = try projector.value(group.key, collection: view.collection, location: nil, pointer: "")
                    return .object(LiquidObject([.init("key", key), .init("entries", .array(try group.entries.map { try projector.entry($0) }))]))
                }
                views.append(.init(name, .array(items)))
            } else {
                views.append(.init(name, .array(try view.entries.map { try projector.entry($0) })))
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
    /// - Throws: `CancellationError` or `LiquidSystemEnvironment.AdmissionError`.
    public func residentEnvironment(limits: LiquidSystemEnvironment.Limits = .default) throws -> LiquidSystemEnvironment {
        let entries = try context.entries.map { entry in
            LiquidSystemValue.Entry(entry.key, try residentValue(entry.value))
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
        try prepareResident(markdown: policy, catalog: [:], descriptorLimits: .default, limits: limits)
    }

    /// Admits directly authored property descriptors for the selected collections.
    /// Descriptor preparation can be combined with an explicit Markdown policy.
    /// Unknown collection names throw `ContentError.unknownCollection`.
    public func residentEnvironment(descriptors collections: Set<String>, markdown: MarkdownPolicy? = nil,
                                    descriptorLimits: LiquidSystemDescriptor.Limits = .default,
                                    limits: LiquidSystemEnvironment.Limits = .default) throws -> LiquidSystemEnvironment {
        try Task.checkCancellation()
        var catalog: [String: [JSONKey: ContentPropertyAnnotations]] = [:]
        for name in collections.sorted(by: { $0.utf8.lexicographicallyPrecedes($1.utf8) }) {
            try Task.checkCancellation()
            catalog[name] = try snapshot.annotations(in: name)
        }
        return try prepareResident(markdown: markdown, catalog: catalog, descriptorLimits: descriptorLimits, limits: limits)
    }

    private func prepareResident(markdown policy: MarkdownPolicy?, catalog: [String: [JSONKey: ContentPropertyAnnotations]],
                                 descriptorLimits: LiquidSystemDescriptor.Limits,
                                 limits: LiquidSystemEnvironment.Limits) throws -> LiquidSystemEnvironment {
        let projector = Projector(options: options)
        var collections: [LiquidSystemValue.Entry] = []
        for name in snapshot.collectionNames {
            try Task.checkCancellation()
            if let records = try? snapshot.records(name) {
                let entries = try records.map { try projector.residentEntry($0, policy: policy, annotations: catalog[name] ?? [:], descriptorLimits: descriptorLimits) }
                collections.append(.init(name, residentArray(entries)))
            } else {
                collections.append(.init(name, try projector.residentEntry(snapshot.document(name), policy: policy, annotations: catalog[name] ?? [:], descriptorLimits: descriptorLimits)))
            }
        }
        var views: [LiquidSystemValue.Entry] = []
        for name in snapshot.viewNames {
            try Task.checkCancellation()
            let view = try snapshot.view(name)
            if let groups = view.groups {
                let items = try groups.map { group -> LiquidSystemValue in
                    let key = try projector.value(group.key, collection: view.collection, location: nil, pointer: "")
                    let entries = try group.entries.map { try projector.residentEntry($0, policy: policy, annotations: catalog[view.collection] ?? [:], descriptorLimits: descriptorLimits) }
                    return residentObject([.init("key", try residentValue(key)), .init("entries", residentArray(entries))])
                }
                views.append(.init(name, residentArray(items)))
            } else {
                views.append(.init(name, residentArray(try view.entries.map { try projector.residentEntry($0, policy: policy, annotations: catalog[view.collection] ?? [:], descriptorLimits: descriptorLimits) })))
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

private func residentArray(_ entries: [LiquidSystemValue]) -> LiquidSystemValue {
    .decorated(.init(primary: .array(entries)))
}

private func residentObject(_ entries: [LiquidSystemValue.Entry]) -> LiquidSystemValue {
    .decorated(.init(primary: .object(entries)))
}

private func residentValue(_ value: LiquidValue, descriptor: LiquidSystemDescriptor? = nil) throws -> LiquidSystemValue {
    try Task.checkCancellation()
    let primary: LiquidSystemValue
    switch value {
    case .array(let values):
        primary = .array(try values.map { try residentValue($0) })
    case .object(let object):
        primary = .object(try object.entries.map { .init($0.key, try residentValue($0.value)) })
    default:
        primary = .ordinary(value)
    }
    return .decorated(.init(primary: primary, descriptor: descriptor))
}

/// Converts entries and JSON values to Liquid values.
struct Projector {
    let options: ContentLiquid.Options
    static let reserved: Set<String> = ["id", "content", "source"]

    func entry(_ entry: ContentEntry) throws -> LiquidValue {
        .object(try entryObject(entry))
    }

    func entryObject(_ entry: ContentEntry) throws -> LiquidObject {
        let projection = options.projections[entry.collection] ?? options.projection
        var fields: [LiquidObject.Entry] = []
        if let id = entry.id { fields.append(.init("id", .string(id))) }
        if let body = entry.body { fields.append(.init("content", .string(body.html))) }
        fields.append(.init("source", .string(entry.location.file)))
        switch (projection, entry.data) {
        case (.flat, .object(let object)):
            for member in object.members {
                let key = member.key.string
                guard !Self.reserved.contains(key) else {
                    throw ContentLiquidError(collection: entry.collection, location: entry.location, pointer: "/" + key,
                                             message: "data field '\(key)' collides with the entry's '\(key)'; use nested projection for this collection")
                }
                fields.append(.init(key, try value(member.value, collection: entry.collection, location: entry.location, pointer: "/" + escape(key))))
            }
        case (.flat, _):
            throw ContentLiquidError(collection: entry.collection, location: entry.location, pointer: "",
                                     message: "document data is not an object; use nested projection for this collection")
        case (.nested, let data):
            fields.append(.init("data", try value(data, collection: entry.collection, location: entry.location, pointer: "")))
        }
        return LiquidObject(fields)
    }

    func residentEntry(_ entry: ContentEntry, policy: ContentLiquid.MarkdownPolicy?,
                       annotations: [JSONKey: ContentPropertyAnnotations],
                       descriptorLimits: LiquidSystemDescriptor.Limits) throws -> LiquidSystemValue {
        try Task.checkCancellation()
        let selected = policy?.collections.contains(entry.collection) ?? false
        let projection = options.projections[entry.collection] ?? options.projection
        if selected, projection == .flat, case .object(let data) = entry.data,
           data.members.contains(where: { $0.key.string == "body" }) {
            throw ContentLiquidError(collection: entry.collection, location: entry.location, pointer: "/body",
                                     message: "data field 'body' collides with the resident Markdown body; use nested projection for this collection")
        }
        let object = try entryObject(entry)
        func annotated(_ value: LiquidValue, key: String) throws -> LiquidSystemValue {
            guard let authored = annotations[JSONKey(key)] else { return try residentValue(value) }
            var fields: [LiquidSystemDescriptor.Entry] = []
            if let title = authored.title { fields.append(.init("title", .text(title))) }
            if let description = authored.description { fields.append(.init("description", .text(description))) }
            if let deprecated = authored.deprecated { fields.append(.init("deprecated", .boolean(deprecated))) }
            guard !fields.isEmpty else { return try residentValue(value) }
            let descriptor = try LiquidSystemDescriptor(fields, limits: descriptorLimits)
            return try residentValue(value, descriptor: descriptor)
        }
        var fields = try object.entries.map { field -> LiquidSystemValue.Entry in
            if projection == .nested, field.key == "data", case .object(let data) = field.value {
                let members = try data.entries.map { member in
                    LiquidSystemValue.Entry(member.key, try annotated(member.value, key: member.key))
                }
                return .init(field.key, residentObject(members))
            }
            if projection == .flat, case .object(let data) = entry.data, data[JSONKey(field.key)] != nil {
                return .init(field.key, try annotated(field.value, key: field.key))
            }
            return .init(field.key, try residentValue(field.value))
        }
        if selected, let body = entry.body, let policy {
            let value = LiquidSystemValue.decorated(.init(primary: .ordinary(.string(body.markdown)),
                                                          html: .qualified(body.html, policy.identity)))
            fields.append(.init("body", value))
        }
        return residentObject(fields)
    }

    func value(_ json: JSON, collection: String, location: ContentLocation?, pointer: String) throws -> LiquidValue {
        switch json {
        case .null: return .null
        case .boolean(let flag): return .bool(flag)
        case .string(let text): return .string(text)
        case .number(let number): return try self.number(number, collection: collection, location: location, pointer: pointer)
        case .array(let items):
            return .array(try items.enumerated().map { try value($1, collection: collection, location: location, pointer: "\(pointer)/\($0)") })
        case .object(let object):
            return .object(LiquidObject(try object.members.map { member in
                .init(member.key.string, try value(member.value, collection: collection, location: location, pointer: "\(pointer)/\(escape(member.key.string))"))
            }))
        }
    }

    func number(_ number: JSONNumber, collection: String, location: ContentLocation?, pointer: String) throws -> LiquidValue {
        if number.isInteger, let integer = try? number.integer(as: Int.self) { return .integer(integer) }
        // A decimal round-trips when Swift's shortest Double text denotes the same value (0.1 does; 0.10000000000000000001 does not).
        if let double = try? number.doubleValue(policy: .rounded), double.isFinite,
           let back = try? JSONNumber(parsing: "\(double)"), back == number {
            return .number(double)
        }
        switch options.numbers {
        case .string:
            return .string((try? number.numericText(style: .preserved)) ?? number.originalLexeme ?? "")
        case .lossless:
            let text = (try? number.numericText(style: .preserved)) ?? "number"
            throw ContentLiquidError(collection: collection, location: location, pointer: pointer,
                                     message: "\(text) cannot be represented exactly as a Liquid Int or Double; use the .string number policy or store it as a string")
        }
    }

    func escape(_ key: String) -> String {
        key.replacingOccurrences(of: "~", with: "~0").replacingOccurrences(of: "/", with: "~1")
    }
}
