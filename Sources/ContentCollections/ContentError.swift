/// Where an entry or error came from. Paths are relative to the content root.
public struct ContentLocation: Sendable, Hashable, CustomStringConvertible {
    /// File path relative to the content root, using `/` separators. Inline sources use their name.
    public let file: String
    /// 1-based line, where the format can provide it.
    public let line: Int?
    /// Item index inside a multi-item file (array element, CSV row), if any.
    public let index: Int?

    public init(file: String, line: Int? = nil, index: Int? = nil) {
        self.file = file; self.line = line; self.index = index
    }

    public var description: String {
        var text = file
        if let line { text += ":\(line)" }
        if let index { text += " [item \(index)]" }
        return text
    }
}

/// One content problem, with as much location context as is known.
public struct ContentError: Error, Sendable, Hashable, CustomStringConvertible {
    public enum Code: String, Sendable, Hashable, CaseIterable {
        /// The configuration itself is invalid (names, paths, strategies, options).
        case configuration
        /// A configured file, directory or the content root does not exist, or a required source matched nothing.
        case fileNotFound
        /// A path escapes the content root (absolute, `..`, or a symlink pointing outside).
        case pathOutsideRoot
        /// A file exists but could not be read.
        case readFailed
        /// The bytes are not valid for the collection's format.
        case decode
        /// A schema file is not a valid Draft 2020-12 schema.
        case invalidSchema
        /// An entry does not satisfy its collection's schema.
        case schemaViolation
        /// A records collection item is not a JSON object.
        case recordNotObject
        /// A document collection did not produce exactly one item.
        case documentCardinality
        /// The ID strategy found no ID value.
        case missingID
        /// The ID value has the wrong kind or cannot be represented.
        case invalidID
        /// Two entries in one collection have the same ID.
        case duplicateID
        /// A configured limit was exceeded.
        case limitExceeded
        /// A materialization could not produce exactly one object for a source entry.
        case materialization
        /// A snapshot lookup named a collection that does not exist or has the other mode.
        case unknownCollection
        /// A JSON Pointer is malformed.
        case invalidPointer
        /// A lookup traversed through a value of the wrong kind.
        case wrongKind
        /// A reference names an ID that does not exist in the target collection.
        case danglingReference
        /// A reference value is not an ID (string or integer), is `null` where not allowed, or sits inside the wrong kind.
        case invalidReference
        /// A view could not be evaluated (unsortable or mixed-kind values, wrong kinds on its pointers).
        case viewEvaluation
        /// A snapshot lookup named a view that does not exist.
        case unknownView
    }

    public let code: Code
    public let collection: String?
    public let location: ContentLocation?
    /// Instance JSON Pointer inside the entry's data, if relevant.
    public let pointer: String?
    /// Schema keyword location, for schema violations.
    public let schemaLocation: String?
    /// Human-readable message. Never contains absolute paths.
    public let message: String

    public init(_ code: Code, _ message: String, collection: String? = nil, location: ContentLocation? = nil,
                pointer: String? = nil, schemaLocation: String? = nil) {
        self.code = code; self.message = message; self.collection = collection
        self.location = location; self.pointer = pointer; self.schemaLocation = schemaLocation
    }

    public var description: String {
        var parts: [String] = []
        if let location { parts.append(location.description) }
        if let collection { parts.append("[\(collection)]") }
        var head = parts.joined(separator: " ")
        if !head.isEmpty { head += ": " }
        var text = "\(head)\(code.rawValue): \(message)"
        if let pointer { text += " (at \(pointer.isEmpty ? "/" : pointer))" }
        if let schemaLocation { text += " (schema \(schemaLocation.isEmpty ? "/" : schemaLocation))" }
        return text
    }
}

/// A failed load. Contains every collected error in deterministic order; no snapshot was produced.
public struct ContentLoadFailure: Error, Sendable, CustomStringConvertible {
    public let errors: [ContentError]
    /// True when more errors existed than `ContentLimits.maxErrors` allowed to collect.
    public let truncated: Bool

    public init(errors: [ContentError], truncated: Bool) {
        self.errors = errors; self.truncated = truncated
    }

    public var description: String {
        var lines = ["Content load failed with \(errors.count)\(truncated ? "+" : "") error\(errors.count == 1 ? "" : "s"):"]
        lines += errors.map { "  - \($0)" }
        if truncated { lines.append("  (further errors omitted)") }
        return lines.joined(separator: "\n")
    }
}

/// Collects errors up to a limit, then marks the result truncated.
struct ErrorCollector {
    let limit: Int
    private(set) var errors: [ContentError] = []
    private(set) var truncated = false

    init(limit: Int) { self.limit = limit }

    var isEmpty: Bool { errors.isEmpty && !truncated }

    mutating func add(_ error: ContentError) {
        if errors.count < limit { errors.append(error) } else { truncated = true }
    }

    func failure() -> ContentLoadFailure { ContentLoadFailure(errors: errors, truncated: truncated) }
}

extension ContentLoadFailure {
    /// Errors in reading order: configuration errors first, then by collection (configuration order),
    /// file (UTF-8 path order), line and item index. The sort is stable, so ties keep the order they were found in.
    func sorted(collectionOrder: [String]) -> ContentLoadFailure {
        let rank = Dictionary(uniqueKeysWithValues: collectionOrder.enumerated().map { ($1, $0) })
        func key(_ error: ContentError) -> (Int, [UInt8], Int, Int) {
            (error.collection.flatMap { rank[$0] } ?? -1, Array((error.location?.file ?? "").utf8),
             error.location?.line ?? 0, error.location?.index ?? -1)
        }
        let ordered = errors.enumerated().sorted { a, b in
            let x = key(a.element), y = key(b.element)
            if x.0 != y.0 { return x.0 < y.0 }
            if x.1 != y.1 { return x.1.lexicographicallyPrecedes(y.1) }
            if x.2 != y.2 { return x.2 < y.2 }
            if x.3 != y.3 { return x.3 < y.3 }
            return a.offset < b.offset
        }.map(\.element)
        return ContentLoadFailure(errors: ordered, truncated: truncated)
    }
}
