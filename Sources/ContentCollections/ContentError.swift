/// Where an entry or error came from. Paths are relative to the content root.
public struct ContentLocation: Sendable, Hashable, CustomStringConvertible {
    /// File path relative to the content root, using `/` separators. Inline sources use their name.
    public let file: String
    /// 1-based line, where the format can provide it.
    public let line: Int?
    /// Item index inside a multi-item file (array element, CSV row), if any.
    public let index: Int?

    /// Creates a location from a root-relative path and optional line and item index.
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
    /// A stable, machine-readable error category.
    ///
    /// `Code` is an open set: new codes may be added in minor releases, so `switch` statements
    /// over codes need a `default` branch. Compare with `==` against the static constants.
    /// The `rawValue` strings are part of the public contract and never change.
    public struct Code: RawRepresentable, Sendable, Hashable, Codable, CustomStringConvertible {
        /// The stable string form of the code, such as `schemaViolation`.
        public let rawValue: String
        /// Creates a code from its string form.
        public init(rawValue: String) { self.rawValue = rawValue }
        public var description: String { rawValue }

        /// The configuration itself is invalid (names, paths, strategies, options).
        public static let configuration = Code(rawValue: "configuration")
        /// A configured file, directory or the content root does not exist, or a required source matched nothing.
        public static let fileNotFound = Code(rawValue: "fileNotFound")
        /// A path escapes the content root (absolute, `..`, or a symlink pointing outside).
        public static let pathOutsideRoot = Code(rawValue: "pathOutsideRoot")
        /// A file exists but could not be read.
        public static let readFailed = Code(rawValue: "readFailed")
        /// The bytes are not valid for the collection's format.
        public static let decode = Code(rawValue: "decode")
        /// A schema file is not a valid Draft 2020-12 schema.
        public static let invalidSchema = Code(rawValue: "invalidSchema")
        /// An entry does not satisfy its collection's schema.
        public static let schemaViolation = Code(rawValue: "schemaViolation")
        /// A records collection item is not a JSON object.
        public static let recordNotObject = Code(rawValue: "recordNotObject")
        /// A document collection did not produce exactly one item.
        public static let documentCardinality = Code(rawValue: "documentCardinality")
        /// The ID strategy found no ID value.
        public static let missingID = Code(rawValue: "missingID")
        /// The ID value has the wrong kind or cannot be represented.
        public static let invalidID = Code(rawValue: "invalidID")
        /// Two entries in one collection have the same ID.
        public static let duplicateID = Code(rawValue: "duplicateID")
        /// A configured limit was exceeded.
        public static let limitExceeded = Code(rawValue: "limitExceeded")
        /// A materialization could not produce exactly one object for a source entry.
        public static let materialization = Code(rawValue: "materialization")
        /// A snapshot lookup named a collection that does not exist or has the other mode.
        public static let unknownCollection = Code(rawValue: "unknownCollection")
        /// A JSON Pointer is malformed.
        public static let invalidPointer = Code(rawValue: "invalidPointer")
        /// A lookup traversed through a value of the wrong kind.
        public static let wrongKind = Code(rawValue: "wrongKind")
        /// A reference names an ID that does not exist in the target collection.
        public static let danglingReference = Code(rawValue: "danglingReference")
        /// A reference value is not an ID (string or integer), is `null` where not allowed, or sits inside the wrong kind.
        public static let invalidReference = Code(rawValue: "invalidReference")
        /// A view could not be evaluated (unsortable or mixed-kind values, wrong kinds on its pointers).
        public static let viewEvaluation = Code(rawValue: "viewEvaluation")
        /// A snapshot lookup named a view that does not exist.
        public static let unknownView = Code(rawValue: "unknownView")
        /// ``ContentEntry/decode(_:coding:)`` could not decode an entry's data into the requested Swift type.
        public static let modelDecoding = Code(rawValue: "modelDecoding")
    }

    /// What kind of problem this is.
    public let code: Code
    /// The collection the problem belongs to, if any.
    public let collection: String?
    /// The file, line and item index of the problem, if known.
    public let location: ContentLocation?
    /// Instance JSON Pointer inside the entry's data, if relevant.
    public let pointer: String?
    /// Schema keyword location, for schema violations.
    public let schemaLocation: String?
    /// Human-readable message. Never contains absolute paths.
    public let message: String

    /// Creates an error. Formats and file trees usually pass only a code and a message; the loader adds
    /// the collection and location.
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
    /// Every collected error, in deterministic order.
    public let errors: [ContentError]
    /// True when more errors existed than `ContentLimits.maxErrors` allowed to collect.
    public let truncated: Bool

    /// Creates a failure from collected errors.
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
