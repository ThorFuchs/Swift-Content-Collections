/// Whether a collection holds an ordered list of object entries or exactly one document of any JSON kind.
public enum ContentMode: String, Sendable, Hashable {
    case records
    case document
}

/// Where a collection's bytes come from. Paths are relative to the content root and use `/` separators.
public enum ContentSource: Sendable, Hashable, CustomStringConvertible {
    /// One file. A missing file is an error unless `optional` is true.
    case file(String, optional: Bool = false)
    /// Files below a directory whose relative path matches a glob (`*`, `?`, `**`).
    /// Files are visited in UTF-8 byte order of their relative path. Hidden names (starting with `.`)
    /// match only when the corresponding glob segment starts with `.`. Symlinked directories are not followed.
    /// Matching nothing is an error unless `optional` is true.
    case directory(String, matching: String = "*", optional: Bool = false)
    /// Bytes supplied from Swift. `name` is used as the location in errors and as the file name for ID strategies.
    case inline(name: String, bytes: [UInt8])

    public var description: String {
        switch self {
        case .file(let path, let optional): "file(\(path)\(optional ? ", optional" : ""))"
        case .directory(let path, let pattern, let optional): "directory(\(path), \(pattern)\(optional ? ", optional" : ""))"
        case .inline(let name, let bytes): "inline(\(name), \(bytes.count) bytes)"
        }
    }
}

/// How an entry's ID is determined.
public enum ContentIDStrategy: Sendable, Hashable, CustomStringConvertible {
    /// No ID. Entries are addressed by position only.
    case none
    /// File name without its last extension, e.g. `hello-world` for `posts/hello-world.json`.
    case fileStem
    /// Path relative to the source directory without the last extension, e.g. `2026/hello-world`.
    /// For `.file` and `.inline` sources this is the file stem.
    case relativePathWithoutExtension
    /// The value at a JSON Pointer in the entry's data. Must be a string or an integer.
    case field(String)

    public var description: String {
        switch self {
        case .none: "none"
        case .fileStem: "fileStem"
        case .relativePathWithoutExtension: "relativePathWithoutExtension"
        case .field(let pointer): "field(\(pointer))"
        }
    }
}

/// One named collection.
public struct ContentCollectionDefinition: Sendable {
    public var name: String
    public var mode: ContentMode
    public var sources: [ContentSource]
    public var format: any ContentFormat
    /// Path of the Draft 2020-12 JSON Schema file, relative to the content root.
    public var schema: String
    public var id: ContentIDStrategy

    public init(name: String, mode: ContentMode, sources: [ContentSource], format: any ContentFormat,
                schema: String, id: ContentIDStrategy) {
        self.name = name; self.mode = mode; self.sources = sources; self.format = format
        self.schema = schema; self.id = id
    }

    /// An ordered list of entries. Every entry's data must be a JSON object.
    public static func records(_ name: String, sources: [ContentSource], format: any ContentFormat = .json,
                               schema: String, id: ContentIDStrategy = .none) -> Self {
        .init(name: name, mode: .records, sources: sources, format: format, schema: schema, id: id)
    }

    /// Exactly one entry whose data may be any JSON value. Documents have no ID.
    public static func document(_ name: String, sources: [ContentSource], format: any ContentFormat = .json,
                                schema: String) -> Self {
        .init(name: name, mode: .document, sources: sources, format: format, schema: schema, id: .none)
    }
}

/// The complete description of what to load.
public struct ContentConfiguration: Sendable {
    /// Collections in snapshot order.
    public var collections: [ContentCollectionDefinition]
    public var limits: ContentLimits

    public init(collections: [ContentCollectionDefinition], limits: ContentLimits = .default) {
        self.collections = collections; self.limits = limits
    }

    /// Checks names, strategies and paths that can be checked without touching the file system.
    func validate() -> [ContentError] {
        var errors: [ContentError] = []
        do { try limits.validate() } catch { errors.append(error) }
        if collections.isEmpty { errors.append(ContentError(.configuration, "configuration declares no collections")) }
        var seen = Set<String>()
        for collection in collections {
            let name = collection.name
            if !Self.isValidName(name) {
                errors.append(ContentError(.configuration, "collection name must match [a-z][a-z0-9_-]*", collection: name))
            }
            if !seen.insert(name).inserted {
                errors.append(ContentError(.configuration, "collection name is declared more than once", collection: name))
            }
            if collection.sources.isEmpty {
                errors.append(ContentError(.configuration, "collection declares no sources", collection: name))
            }
            if collection.mode == .document && collection.id != .none {
                errors.append(ContentError(.configuration, "document collections have no ID strategy", collection: name))
            }
            if case .field(let pointer) = collection.id, ContentPointer.parse(pointer) == nil {
                errors.append(ContentError(.invalidPointer, "ID field is not a valid JSON Pointer", collection: name, pointer: pointer))
            }
            do { _ = try RelativePath(collection.schema) } catch {
                errors.append(ContentError(error.code, "schema path: \(error.message)", collection: name))
            }
            for source in collection.sources {
                switch source {
                case .file(let path, _):
                    do { _ = try RelativePath(path) } catch {
                        errors.append(ContentError(error.code, "source path: \(error.message)", collection: name))
                    }
                case .directory(let path, let pattern, _):
                    do { _ = try RelativePath(path, allowRoot: true) } catch {
                        errors.append(ContentError(error.code, "source directory: \(error.message)", collection: name))
                    }
                    if Glob(pattern) == nil {
                        errors.append(ContentError(.configuration, "invalid glob pattern", collection: name))
                    }
                case .inline(let inlineName, _):
                    if inlineName.isEmpty || inlineName.contains("/") {
                        errors.append(ContentError(.configuration, "inline source name must be a non-empty file name", collection: name))
                    }
                }
            }
        }
        return errors
    }

    static func isValidName(_ name: String) -> Bool {
        let scalars = Array(name.unicodeScalars)
        guard let first = scalars.first, ("a"..."z").contains(first) else { return false }
        return scalars.allSatisfy { ("a"..."z").contains($0) || ("0"..."9").contains($0) || $0 == "_" || $0 == "-" }
    }

    /// Deterministic description used for the generation identity.
    var identityDescription: String {
        var lines = ["limits \(limits.maxFileBytes) \(limits.maxTotalBytes) \(limits.maxFiles) \(limits.maxEntries) \(limits.maxDepth)"]
        for c in collections {
            lines.append("collection \(c.name) \(c.mode.rawValue) format=\(c.format.identity) schema=\(c.schema) id=\(c.id)")
            for source in c.sources { lines.append("  source \(source)") }
        }
        return lines.joined(separator: "\n")
    }
}
