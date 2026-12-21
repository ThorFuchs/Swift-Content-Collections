import Foundation
import JSON

/// The v2 configuration domain is a sequence of typed, length-framed fields.
/// Human-readable descriptions never participate in identity.
struct ConfigurationIdentityEncoder {
    let hasher: GenerationDigest
    private var work: UInt64 = 0
    private let maximumWork: UInt64

    init(hasher: GenerationDigest, maximumWork: UInt64 = JSONLimits.offline[.workUnits]) {
        self.hasher = hasher
        self.maximumWork = maximumWork
    }

    private mutating func charge(_ amount: UInt64) throws {
        try Task.checkCancellation()
        let (next, overflow) = work.addingReportingOverflow(amount)
        guard !overflow, next <= maximumWork else {
            throw ContentError(.limitExceeded, "configuration identity exceeds its finite work limit")
        }
        work = next
    }

    private mutating func field<C: Collection>(_ tag: String, _ bytes: C) throws where C.Element == UInt8 {
        let prefix = Array("\(tag)\u{0}\(bytes.count)\u{0}".utf8)
        let (amount, overflow) = UInt64(prefix.count).addingReportingOverflow(UInt64(bytes.count))
        guard !overflow else { throw ContentError(.limitExceeded, "configuration identity size overflow") }
        try charge(amount)
        hasher.update(prefix)
        hasher.update(bytes)
    }

    private mutating func text(_ tag: String, _ value: String) throws { try field(tag, value.utf8) }
    private mutating func flag(_ tag: String, _ value: Bool) throws { try field(tag, [value ? 1 : 0]) }
    private mutating func number(_ tag: String, _ value: Int) throws {
        // Configuration validation has already rejected negative counts and limits.
        guard let unsigned = UInt64(exactly: value) else {
            throw ContentError(.configuration, "negative configuration identity value")
        }
        var big = unsigned.bigEndian
        try withUnsafeBytes(of: &big) { try field(tag, $0) }
    }

    private mutating func json(_ tag: String, _ value: JSON) throws {
        try Task.checkCancellation()
        guard work < maximumWork else { throw ContentError(.limitExceeded, "configuration identity exceeds its finite work limit") }
        var limits = JSONLimits.offline
        limits[.workUnits] = maximumWork - work
        do {
            let report = try JSONOperationReport.collecting { statistics in
                try JSONWriter(options: .init(limits: limits, numberStyle: .preserved)).write(value, statistics: &statistics)
            }
            try charge(report.statistics[.workUnits])
            try field(tag, report.result)
        } catch is CancellationError {
            throw CancellationError()
        } catch let error as ContentError {
            // Our own work and size checks already carry the precise diagnostic.
            throw error
        } catch let failure as JSONFailure where failure.resource != nil {
            try Task.checkCancellation()
            throw ContentError(.limitExceeded, "configuration identity JSON exceeds finite serialization limits")
        } catch {
            try Task.checkCancellation()
            throw ContentError(.configuration, "configuration identity JSON cannot be serialized: \(error)")
        }
    }

    mutating func encode(_ config: ContentConfiguration) throws {
        try field("configuration.v2", [UInt8]())
        let limits = config.limits
        // maxErrors is diagnostic-only and deliberately excluded.
        for (name, value) in [
            ("maxFileBytes", limits.maxFileBytes), ("maxTotalBytes", limits.maxTotalBytes),
            ("maxFiles", limits.maxFiles), ("maxEntries", limits.maxEntries), ("maxDepth", limits.maxDepth),
            ("maxVisitedEntries", limits.maxVisitedEntries), ("maxVisitedDirectories", limits.maxVisitedDirectories),
            ("maxTraversalDepth", limits.maxTraversalDepth), ("maxGlobMatchWork", limits.maxGlobMatchWork),
            ("maxReferenceWork", limits.maxReferenceWork), ("maxReferenceOccurrences", limits.maxReferenceOccurrences),
            ("maxViewWork", limits.maxViewWork), ("maxGroupMemberships", limits.maxGroupMemberships),
        ] { try number("limit.\(name)", value) }

        try number("collections.count", config.collections.count)
        for collection in config.collections {
            try text("collection.name", collection.name)
            try text("collection.mode", collection.mode.rawValue)
            try text("collection.format", collection.format.identity)
            try text("collection.schema", collection.schema)
            switch collection.id {
            case .none: try text("id.case", "none")
            case .fileStem: try text("id.case", "fileStem")
            case .relativePathWithoutExtension: try text("id.case", "relativePathWithoutExtension")
            case .field(let pointer):
                try text("id.case", "field")
                try text("id.pointer", pointer)
            }
            try number("sources.count", collection.sources.count)
            for source in collection.sources {
                switch source {
                case .file(let path, let optional):
                    try text("source.case", "file"); try text("source.path", path); try flag("source.optional", optional)
                case .directory(let path, let pattern, let optional):
                    try text("source.case", "directory"); try text("source.path", path)
                    try text("source.pattern", pattern); try flag("source.optional", optional)
                case .inline(let name, let bytes):
                    try text("source.case", "inline"); try text("source.name", name)
                    // The exact bytes are hashed later when the inline input is admitted.
                    try number("source.byteCount", bytes.count)
                }
            }
            try flag("defaults.present", collection.defaults != nil)
            if let defaults = collection.defaults { try json("defaults.value", defaults) }
            try number("references.count", collection.references.references.count)
            for reference in collection.references {
                try text("reference.pattern", reference.pattern)
                try text("reference.target", reference.collection)
                try flag("reference.nullable", reference.nullable)
            }
        }
        try number("views.count", config.views.count)
        for view in config.views {
            try text("view.name", view.name); try text("view.from", view.from)
            try flag("filter.present", view.filter != nil)
            if let filter = view.filter { try encodeFilter(filter) }
            try number("sort.count", view.sort.count)
            for key in view.sort {
                try text("sort.pointer", key.pointer); try text("sort.order", key.order.rawValue)
                try text("sort.missing", key.missing.rawValue)
            }
            try number("view.offset", view.offset)
            try flag("view.limit.present", view.limit != nil)
            if let limit = view.limit { try number("view.limit", limit) }
            try flag("view.group.present", view.groupBy != nil)
            if let group = view.groupBy { try text("view.group", group) }
            try text("view.groupOrder", view.groupOrder.rawValue)
        }
    }

    private mutating func encodeFilter(_ root: ContentFilter) throws {
        enum Frame { case filter(ContentFilter), children([ContentFilter], Int) }
        var stack: [Frame] = [.filter(root)]
        while let frame = stack.popLast() {
            try Task.checkCancellation()
            switch frame {
            case .children(let children, let index):
                if index < children.count {
                    stack.append(.children(children, index + 1))
                    stack.append(.filter(children[index]))
                }
            case .filter(let filter):
                switch filter {
                case .equals(let pointer, let value, let missing):
                    try text("filter.case", "equals"); try text("filter.pointer", pointer)
                    try json("filter.value", value); try text("filter.missing", missing.rawValue)
                case .notEquals(let pointer, let value, let missing):
                    try text("filter.case", "notEquals"); try text("filter.pointer", pointer)
                    try json("filter.value", value); try text("filter.missing", missing.rawValue)
                case .oneOf(let pointer, let values, let missing):
                    try text("filter.case", "oneOf"); try text("filter.pointer", pointer)
                    try number("filter.values.count", values.count)
                    for value in values { try json("filter.value", value) }
                    try text("filter.missing", missing.rawValue)
                case .exists(let pointer):
                    try text("filter.case", "exists"); try text("filter.pointer", pointer)
                case .missing(let pointer):
                    try text("filter.case", "missing"); try text("filter.pointer", pointer)
                case .not(let child):
                    try text("filter.case", "not"); stack.append(.filter(child))
                case .all(let children):
                    try text("filter.case", "all"); try number("filter.children.count", children.count)
                    stack.append(.children(children, 0))
                case .any(let children):
                    try text("filter.case", "any"); try number("filter.children.count", children.count)
                    stack.append(.children(children, 0))
                }
            }
        }
    }
}
