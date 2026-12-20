import JSON

/// Whether a collection holds an ordered list of object entries or exactly one document of any JSON kind.
public enum ContentMode: String, Sendable, Hashable {
    /// A list of object entries, each validated on its own; IDs and references apply.
    case records
    /// Exactly one entry of any JSON kind, for example site settings.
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
    /// The collection name used in the snapshot, references and views.
    public var name: String
    /// Whether the collection holds records or one document.
    public var mode: ContentMode
    /// Where the files come from, read in this order.
    public var sources: [ContentSource]
    /// How each file is decoded; ``JSONContentFormat`` by default.
    public var format: any ContentFormat
    /// Path of the Draft 2020-12 JSON Schema file, relative to the content root.
    public var schema: String
    /// How a record gets its ID. Documents have no ID.
    public var id: ContentIDStrategy
    /// Records only: a JSON object whose members fill in keys that are *missing* from an entry
    /// (never keys that are present, including `null`). Shallow; applied before validation.
    public var defaults: JSON?
    /// Fields whose values are IDs of entries in other records collections; checked at load time.
    public var references: ContentReferences

    /// Creates a collection definition. Prefer ``records(_:sources:format:schema:id:defaults:references:)`` and
    /// ``document(_:sources:format:schema:references:)``.
    public init(name: String, mode: ContentMode, sources: [ContentSource], format: any ContentFormat,
                schema: String, id: ContentIDStrategy, defaults: JSON? = nil, references: ContentReferences = []) {
        self.name = name; self.mode = mode; self.sources = sources; self.format = format
        self.schema = schema; self.id = id; self.defaults = defaults; self.references = references
    }

    /// An ordered list of entries. Every entry's data must be a JSON object.
    public static func records(_ name: String, sources: [ContentSource], format: any ContentFormat = .json,
                               schema: String, id: ContentIDStrategy = .none, defaults: JSON? = nil,
                               references: ContentReferences = []) -> Self {
        .init(name: name, mode: .records, sources: sources, format: format, schema: schema, id: id,
              defaults: defaults, references: references)
    }

    /// Exactly one entry whose data may be any JSON value. Documents have no ID.
    public static func document(_ name: String, sources: [ContentSource], format: any ContentFormat = .json,
                                schema: String, references: ContentReferences = []) -> Self {
        .init(name: name, mode: .document, sources: sources, format: format, schema: schema, id: .none,
              references: references)
    }
}

/// One declared reference: values matching `pattern` are IDs in the records collection `collection`.
public struct ContentReference: Sendable, Hashable {
    /// A JSON Pointer in which a `*` segment stands for every element of an array, e.g. `/tags/*`.
    public var pattern: String
    /// The records collection that holds the referenced entries. It needs an ID strategy.
    public var collection: String
    /// Whether an explicit `null` is allowed. A missing field is always allowed; use the schema to require it.
    public var nullable: Bool

    /// Declares that values at `pattern` are IDs in `collection`.
    public init(_ pattern: String, to collection: String, nullable: Bool = false) {
        self.pattern = pattern; self.collection = collection; self.nullable = nullable
    }

    public static func == (lhs: Self, rhs: Self) -> Bool {
        JSONKey(lhs.pattern) == JSONKey(rhs.pattern) && lhs.collection == rhs.collection && lhs.nullable == rhs.nullable
    }

    public func hash(into hasher: inout Hasher) {
        hasher.combine(JSONKey(pattern)); hasher.combine(collection); hasher.combine(nullable)
    }
}

/// An ordered list of references. Write it as a dictionary literal (`["/author": "authors"]`, order preserved)
/// or as an array of `ContentReference` values.
public struct ContentReferences: Sendable, Hashable, ExpressibleByDictionaryLiteral, ExpressibleByArrayLiteral, Sequence {
    /// The declared references in declaration order.
    public var references: [ContentReference]

    /// Creates a list from reference values, keeping their order.
    public init(_ references: [ContentReference]) { self.references = references }
    /// Creates non-nullable references from `pattern: collection` pairs, keeping their order.
    public init(dictionaryLiteral elements: (String, String)...) {
        references = elements.map { ContentReference($0.0, to: $0.1) }
    }
    /// Creates a list from reference values, keeping their order.
    public init(arrayLiteral elements: ContentReference...) { references = elements }
    public func makeIterator() -> IndexingIterator<[ContentReference]> { references.makeIterator() }
}

/// The complete description of what to load.
public struct ContentConfiguration: Sendable {
    /// Collections in snapshot order.
    public var collections: [ContentCollectionDefinition]
    /// Prepared records collections, evaluated in declaration order after base references.
    public var materializations: [ContentMaterializationDefinition]
    /// Views evaluated at load time, in declaration order.
    public var views: [ContentViewDefinition]
    /// Logical bounds for one load.
    public var limits: ContentLimits
    /// Load-wide bounds for prepared collections, in addition to each definition's transform limits.
    public var materializationLimits: ContentMaterializationLimits
    /// Whether schema `format` keywords are asserted instead of only annotated.
    ///
    /// Off by default, as JSON Schema Draft 2020-12 specifies. When on, every known format
    /// (`date`, `date-time`, `email`, `uri`, `uuid`, …) is checked with Swift-JSON's native
    /// recognizers and a mismatch is a `schemaViolation`. Unknown format names stay annotations.
    /// Turning it on changes the generation; leaving it off keeps earlier generations.
    public var formatAssertion: Bool

    /// Creates a configuration. Names, paths and strategies are checked when a load starts.
    public init(collections: [ContentCollectionDefinition], materializations: [ContentMaterializationDefinition] = [],
                views: [ContentViewDefinition] = [], limits: ContentLimits = .default,
                materializationLimits: ContentMaterializationLimits = .init(), formatAssertion: Bool = false) {
        self.collections = collections; self.materializations = materializations
        self.views = views; self.limits = limits; self.materializationLimits = materializationLimits
        self.formatAssertion = formatAssertion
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
            if let defaults = collection.defaults {
                if collection.mode != .records {
                    errors.append(ContentError(.configuration, "defaults are only supported for records collections", collection: name))
                } else if case .object = defaults {} else {
                    errors.append(ContentError(.configuration, "defaults must be a JSON object", collection: name))
                }
            }
            for reference in collection.references {
                if ReferencePattern(reference.pattern) == nil {
                    errors.append(ContentError(.invalidPointer, "reference pattern is not a valid JSON Pointer", collection: name, pointer: reference.pattern))
                }
                guard let target = collections.first(where: { $0.name == reference.collection }) else {
                    errors.append(ContentError(.configuration, "reference at \(reference.pattern) names unknown collection '\(reference.collection)'", collection: name))
                    continue
                }
                if target.mode != .records || target.id == .none {
                    errors.append(ContentError(.configuration, "reference target '\(target.name)' must be a records collection with an ID strategy", collection: name))
                }
            }
            let validPatterns = collection.references.compactMap { ReferencePattern($0.pattern)?.segments }
            if Set(validPatterns).count != validPatterns.count {
                errors.append(ContentError(.configuration, "a reference pattern is declared more than once", collection: name))
            }
        }
        var preparedNames = Set<String>()
        if !materializationLimits.isValid {
            errors.append(ContentError(.configuration, "materialization limits must be finite and representable"))
        }
        if UInt64(materializations.count) > materializationLimits.maxDefinitions {
            errors.append(ContentError(.limitExceeded, "materialization count exceeds maxDefinitions"))
        }
        var sourceBytes: UInt64 = 0
        var bindingBytes: UInt64 = 0
        for definition in materializations {
            let name = definition.name
            if !Self.isValidName(name) {
                errors.append(ContentError(.configuration, "materialization name must match [a-z][a-z0-9_-]*", collection: name))
            }
            if !preparedNames.insert(name).inserted || seen.contains(name) {
                errors.append(ContentError(.configuration, "materialization output name is already declared", collection: name))
            }
            if let source = collections.first(where: { $0.name == definition.source }) {
                if source.mode != .records {
                    errors.append(ContentError(.configuration, "materialization source must be base records", collection: name))
                }
            } else {
                errors.append(ContentError(.configuration, "materialization source must name a base records collection", collection: name))
            }
            do { _ = try RelativePath(definition.schema) } catch {
                errors.append(ContentError(error.code, "output schema path: \(error.message)", collection: name))
            }
            if !definition.compilationLimits.isFiniteContentPolicy || !definition.executionLimits.isFiniteContentPolicy {
                errors.append(ContentError(.configuration, "materialization transform limits must be finite and valid", collection: name))
            }
            if UInt64(definition.bindings.count) > materializationLimits.maxBindingsPerDefinition {
                errors.append(ContentError(.limitExceeded, "binding count exceeds maxBindingsPerDefinition", collection: name))
                continue
            }
            var variables = Set<String>()
            let source = collections.first { $0.name == definition.source && $0.mode == .records }
            for binding in definition.bindings {
                let (size, sizeOverflow) = UInt64(binding.name.utf8.count).addingReportingOverflow(UInt64(binding.pattern.utf8.count))
                let (withPolicy, policyOverflow) = size.addingReportingOverflow(1)
                let (next, totalOverflow) = bindingBytes.addingReportingOverflow(withPolicy)
                if sizeOverflow || policyOverflow || totalOverflow || next > materializationLimits.maxBindingDeclarationBytes {
                    errors.append(ContentError(.limitExceeded, "binding declarations exceed maxBindingDeclarationBytes", collection: name))
                    continue
                }
                bindingBytes = next
                let bytes = binding.name.utf8
                func letter(_ byte: UInt8) -> Bool { byte == 95 || (65...90).contains(byte) || (97...122).contains(byte) }
                if bytes.first.map(letter) != true || !bytes.dropFirst().allSatisfy({ letter($0) || (48...57).contains($0) }) {
                    errors.append(ContentError(.configuration, "binding variable must be an ASCII identifier", collection: name))
                } else if !variables.insert(binding.name).inserted {
                    errors.append(ContentError(.configuration, "binding variable is declared more than once", collection: name))
                }
                guard let pattern = ReferencePattern(binding.pattern) else {
                    errors.append(ContentError(.invalidPointer, "binding reference pattern is malformed", collection: name))
                    continue
                }
                let wildcards = pattern.segments.enumerated().compactMap { index, segment in
                    if case .any = segment { return index }; return nil
                }
                if wildcards.count > 1 || (wildcards.count == 1 && wildcards[0] != pattern.segments.count - 1) {
                    errors.append(ContentError(.configuration, "binding supports only a single terminal wildcard", collection: name))
                    continue
                }
                if let source {
                    let matches = source.references.filter { ReferencePattern($0.pattern)?.segments == pattern.segments }
                    if matches.count != 1 {
                        errors.append(ContentError(.configuration, "binding must select exactly one declared source reference", collection: name))
                    }
                }
            }
            switch definition.transform {
            case .inline(let text):
                let (next, overflow) = sourceBytes.addingReportingOverflow(UInt64(text.utf8.count))
                if overflow || next > materializationLimits.maxSourceBytes {
                    errors.append(ContentError(.limitExceeded, "materialization transform source exceeds maxSourceBytes", collection: name))
                } else { sourceBytes = next }
            case .file(let text):
                do { _ = try RelativePath(text) } catch {
                    errors.append(ContentError(error.code, "transform path: \(error.message)", collection: name))
                }
            }
        }
        var viewNames = Set<String>()
        for view in views {
            errors += view.validate(collections: collections, preparedNames: preparedNames)
            if !viewNames.insert(view.name).inserted {
                errors.append(ContentError(.configuration, "view '\(view.name)' is declared more than once"))
            }
        }
        return errors
    }

    static func isValidName(_ name: String) -> Bool {
        let scalars = Array(name.unicodeScalars)
        guard let first = scalars.first, ("a"..."z").contains(first) else { return false }
        return scalars.allSatisfy { ("a"..."z").contains($0) || ("0"..."9").contains($0) || $0 == "_" || $0 == "-" }
    }

}
