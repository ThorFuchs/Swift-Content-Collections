import Crypto
import Foundation
import JSON

/// Loads a configuration into a snapshot: all or nothing.
public struct ContentLoader: Sendable {
    public let root: URL
    public let configuration: ContentConfiguration

    public init(root: URL, configuration: ContentConfiguration) {
        self.root = root; self.configuration = configuration
    }

    /// Reads, decodes, validates and identifies every collection.
    ///
    /// - Returns: A complete snapshot.
    /// - Throws: `ContentLoadFailure` with every collected error, or `CancellationError`. Never a partial snapshot.
    public func load() async throws -> ContentSnapshot {
        // Swift-JSON reports cancellation as an ordinary failure; check here and before every failure we throw.
        try Task.checkCancellation()
        let limits = configuration.limits
        var collector = ErrorCollector(limit: max(limits.maxErrors, 1))
        let configurationErrors = configuration.validate()
        guard configurationErrors.isEmpty else {
            try Task.checkCancellation()
            configurationErrors.forEach { collector.add($0) }
            throw collector.failure()
        }
        let contentRoot: ContentRoot
        do { contentRoot = try ContentRoot(root) } catch {
            collector.add(error); throw collector.failure()
        }

        var run = LoadRun(root: contentRoot, limits: limits, collector: collector)
        run.hash("configuration", configuration.identityDescription.utf8)
        var stored: [String: ContentSnapshot.Stored] = [:]
        // Entries that passed their own checks, also for collections that failed elsewhere,
        // so their references are still reported in the same run.
        var validEntries: [String: [ContentEntry]] = [:]
        do {
            for definition in configuration.collections {
                let result = try run.load(definition)
                validEntries[definition.name] = result.validEntries
                if let collection = result.stored { stored[definition.name] = collection }
            }
        } catch is LoadRun.Abort {
            try Task.checkCancellation()
            throw run.collector.failure().sorted(collectionOrder: configuration.collections.map(\.name))
        }
        try Task.checkCancellation()

        // References: checked for every valid entry whose target collection loaded completely
        // (a partly failed target could make a correct reference look dangling).
        var targets: [String: ContentRecords] = [:]
        for (name, value) in stored { if case .records(let records) = value { targets[name] = records } }
        for definition in configuration.collections {
            let entries = validEntries[definition.name] ?? []
            let checks = definition.references.compactMap { reference -> (ContentReference, ReferencePattern, ContentRecords)? in
                guard let target = targets[reference.collection], let pattern = ReferencePattern(reference.pattern) else { return nil }
                return (reference, pattern, target)
            }
            for entry in entries {   // entry-major, so errors stay in file order
                for (reference, pattern, target) in checks {
                    for error in ReferenceChecker.check(entry, pattern: pattern, reference: reference, target: target) {
                        run.collector.add(error)
                    }
                }
            }
        }

        // Views: evaluated only when their source collection loaded.
        var views: [String: ContentView] = [:]
        for view in configuration.views {
            guard case .records(let records)? = stored[view.from] else { continue }
            do { views[view.name] = try ViewEvaluator.evaluate(view, records: records) } catch { run.collector.add(error) }
        }

        guard run.collector.isEmpty else { throw run.collector.failure().sorted(collectionOrder: configuration.collections.map(\.name)) }
        var referenceMap: [String: [ContentReference]] = [:]
        for definition in configuration.collections { referenceMap[definition.name] = definition.references.references }
        return ContentSnapshot(generation: run.generation(), loadedAt: Date(),
                               collectionNames: configuration.collections.map(\.name), collections: stored,
                               annotationCatalog: run.annotationCatalog,
                               references: referenceMap, views: views, viewNames: configuration.views.map(\.name))
    }
}

/// Mutable state of one load.
private struct LoadRun {
    struct Abort: Error {}

    let root: ContentRoot
    let limits: ContentLimits
    var collector: ErrorCollector
    private var hasher = SHA256()
    private var totalBytes = 0
    private var filesRead = 0
    private var entryCount = 0
    private var schemas: [String: ContentSchema?] = [:]
    var annotationCatalog: [String: [JSONKey: ContentPropertyAnnotations]] = [:]

    init(root: ContentRoot, limits: ContentLimits, collector: ErrorCollector) {
        self.root = root; self.limits = limits; self.collector = collector
    }

    mutating func hash(_ tag: String, _ bytes: some Sequence<UInt8>) {
        let payload = Array(bytes)
        hasher.update(data: Array("\(tag)\u{0}\(payload.count)\u{0}".utf8))
        hasher.update(data: payload)
    }

    func generation() -> ContentGeneration {
        ContentGeneration(hex: hasher.finalize().map { String(format: "%02x", $0) }.joined())
    }

    /// Records an error that makes further work pointless, then stops the load.
    mutating func abort(_ error: ContentError) throws -> Never {
        collector.add(error)
        throw Abort()
    }

    // MARK: Collections

    /// Loads one collection. `stored` is nil when anything failed; `validEntries` holds every entry that passed.
    mutating func load(_ definition: ContentCollectionDefinition) throws -> (stored: ContentSnapshot.Stored?, validEntries: [ContentEntry]) {
        let name = definition.name
        let errorsBefore = collector.errors.count
        let schema = try loadSchema(definition.schema, collection: name)
        if let schema { annotationCatalog[name] = schema.annotations }
        var entries: [ContentEntry] = []
        var firstLocationByID: [String: ContentLocation] = [:]
        var itemCount = 0
        var failed = schema == nil

        for source in definition.sources {
            for input in try inputs(of: source, collection: name) {
                try Task.checkCancellation()
                let items: [ContentDecodedItem]
                do {
                    items = try definition.format.decode(input.bytes, context: ContentFormatContext(
                        collection: name, mode: definition.mode, file: input.file, limits: limits, schema: schema?.compiled.document.raw))
                } catch let error as ContentError {
                    collector.add(error.filling(collection: name, location: ContentLocation(file: input.file)))
                    failed = true; continue
                } catch {
                    collector.add(ContentError(.decode, "file could not be decoded", collection: name, location: ContentLocation(file: input.file)))
                    failed = true; continue
                }
                for item in items {
                    itemCount += 1; entryCount += 1
                    if entryCount > limits.maxEntries {
                        try abort(ContentError(.limitExceeded, "more than \(limits.maxEntries) entries (maxEntries)", collection: name,
                                               location: ContentLocation(file: input.file, line: item.line, index: item.index)))
                    }
                    if entryCount % 1024 == 0 { try Task.checkCancellation() }
                    let location = ContentLocation(file: input.file, line: item.line, index: item.index)
                    guard let entry = admit(item, location: location, input: input, definition: definition, schema: schema) else {
                        failed = true; continue
                    }
                    if let id = entry.id {
                        if let first = firstLocationByID[id] {
                            collector.add(ContentError(.duplicateID, "ID '\(Self.excerpt(id))' is already used by \(first)", collection: name, location: location))
                            failed = true; continue
                        }
                        firstLocationByID[id] = location
                    }
                    entries.append(entry)
                }
            }
        }

        // Only report cardinality when nothing else failed: a file that cannot be read or decoded already explains it.
        if definition.mode == .document && itemCount != 1 && collector.errors.count == errorsBefore && !collector.truncated {
            collector.add(ContentError(.documentCardinality, "a document collection needs exactly one item, found \(itemCount)", collection: name))
            return (nil, entries)
        }
        if definition.mode == .document && itemCount != 1 { return (nil, entries) }
        guard !failed else { return (nil, entries) }
        switch definition.mode {
        case .document: return (.document(entries[0]), entries)
        case .records:
            let index = Dictionary(uniqueKeysWithValues: entries.enumerated().compactMap { offset, entry in entry.id.map { ($0, offset) } })
            return (.records(ContentRecords(collection: name, entries: entries, idIndex: index)), entries)
        }
    }

    /// Validates and identifies one decoded item. Returns nil after recording errors.
    mutating func admit(_ original: ContentDecodedItem, location: ContentLocation, input: Input,
                        definition: ContentCollectionDefinition, schema: ContentSchema?) -> ContentEntry? {
        let name = definition.name
        var item = original
        if case .object(let defaults)? = definition.defaults, case .object(let data) = item.data {
            let missing = defaults.members.filter { data.presence(of: $0.key) == .absent }
            if !missing.isEmpty {
                do { item.data = .object(try JSONObject(members: data.members + missing)) } catch {
                    collector.add(ContentError(.limitExceeded, "applying defaults exceeded a JSON limit", collection: name, location: location))
                    return nil
                }
            }
        }
        if definition.mode == .records, case .object = item.data {} else if definition.mode == .records {
            collector.add(ContentError(.recordNotObject, "a record must be a JSON object, found \(ContentPointer.kindName(item.data))",
                                       collection: name, location: location, pointer: ""))
            return nil
        }
        if let schema {
            let violations = schema.violations(of: item, collection: name, location: location)
            if !violations.isEmpty { violations.forEach { collector.add($0) }; return nil }
        }
        let id: String?
        do { id = try identify(item.data, strategy: definition.id, input: input, collection: name, location: location) } catch {
            collector.add(error); return nil
        }
        return ContentEntry(collection: name, id: id, data: item.data, body: item.body, location: location)
    }

    func identify(_ data: JSON, strategy: ContentIDStrategy, input: Input, collection: String,
                  location: ContentLocation) throws(ContentError) -> String? {
        switch strategy {
        case .none:
            return nil
        case .fileStem:
            return Self.stem(input.relativeToSource.last ?? input.file)
        case .relativePathWithoutExtension:
            var parts = input.relativeToSource
            guard let last = parts.popLast() else { return Self.stem(input.file) }
            return (parts + [Self.stem(last)]).joined(separator: "/")
        case .field(let pointer):
            switch try ContentPointer.lookup(pointer, in: data, collection: collection, location: location) {
            case .absent, .null:
                throw ContentError(.missingID, "ID field is missing or null", collection: collection, location: location, pointer: pointer)
            case .value(let value):
                if let text = idText(of: value) { return text }
                throw ContentError(.invalidID, "ID must be a non-empty string or an integer in the 64-bit range, found \(ContentJSONText.excerpt(value))",
                                   collection: collection, location: location, pointer: pointer)
            }
        }
    }

    static func stem(_ name: String) -> String {
        guard let dot = name.lastIndex(of: "."), dot != name.startIndex else { return name }
        return String(name[..<dot])
    }

    static func excerpt(_ text: String) -> String { text.count <= 80 ? text : String(text.prefix(77)) + "..." }

    // MARK: Inputs

    struct Input {
        /// Path relative to the content root, or the inline name.
        let file: String
        /// Path components relative to the source directory, used by ID strategies.
        let relativeToSource: [String]
        let bytes: [UInt8]
    }

    mutating func inputs(of source: ContentSource, collection: String) throws -> [Input] {
        switch source {
        case .inline(let name, let bytes):
            try count(bytes.count, file: name, collection: collection)
            hash("inline\u{0}\(collection)\u{0}\(name)", bytes)
            return [Input(file: name, relativeToSource: [name], bytes: bytes)]

        case .file(let text, let optional):
            guard let path = try? RelativePath(text) else { return [] }   // rejected during configuration validation
            do {
                let url = try root.checkedFile(path)
                guard let bytes = try read(url, path: path, collection: collection) else { return [] }
                return [Input(file: path.string, relativeToSource: [path.components.last ?? path.string], bytes: bytes)]
            } catch let error as ContentError {
                if error.code == .fileNotFound && optional { return [] }
                collector.add(error.filling(collection: collection, location: nil)); return []
            }

        case .directory(let text, let pattern, let optional):
            guard let directory = try? RelativePath(text, allowRoot: true), let glob = Glob(pattern) else { return [] }
            let paths: [RelativePath]
            do { paths = try root.files(in: directory, matching: glob, maxFiles: limits.maxFiles) } catch {
                if error.code == .limitExceeded { try abort(error.filling(collection: collection, location: nil)) }
                if !(error.code == .fileNotFound && optional) { collector.add(error.filling(collection: collection, location: nil)) }
                return []
            }
            if paths.isEmpty && !optional {
                collector.add(ContentError(.fileNotFound, "source matched no files", collection: collection,
                                           location: ContentLocation(file: directory.string.isEmpty ? "." : directory.string)))
            }
            var result: [Input] = []
            for path in paths {
                try Task.checkCancellation()
                do {
                    let url = try root.checkedFile(path)
                    if let bytes = try read(url, path: path, collection: collection) {
                        result.append(Input(file: path.string, relativeToSource: Array(path.components.dropFirst(directory.components.count)), bytes: bytes))
                    }
                } catch let error as ContentError {
                    collector.add(error.filling(collection: collection, location: nil))
                }
            }
            return result
        }
    }

    /// Reads a file within limits. Returns nil after recording a non-fatal error.
    mutating func read(_ url: URL, path: RelativePath, collection: String) throws -> [UInt8]? {
        let location = ContentLocation(file: path.string)
        if let size = (try? FileManager.default.attributesOfItem(atPath: url.path)[.size]) as? NSNumber, size.intValue > limits.maxFileBytes {
            collector.add(ContentError(.limitExceeded, "file is larger than \(limits.maxFileBytes) bytes (maxFileBytes)", collection: collection, location: location))
            return nil
        }
        let bytes: [UInt8]
        do { bytes = Array(try Data(contentsOf: url)) } catch {
            collector.add(ContentError(.readFailed, "file could not be read", collection: collection, location: location))
            return nil
        }
        guard bytes.count <= limits.maxFileBytes else {
            collector.add(ContentError(.limitExceeded, "file is larger than \(limits.maxFileBytes) bytes (maxFileBytes)", collection: collection, location: location))
            return nil
        }
        try count(bytes.count, file: path.string, collection: collection)
        hash("file\u{0}\(collection)\u{0}\(path.string)", bytes)
        return bytes
    }

    mutating func count(_ bytes: Int, file: String, collection: String) throws {
        filesRead += 1
        totalBytes += bytes
        if filesRead > limits.maxFiles {
            try abort(ContentError(.limitExceeded, "more than \(limits.maxFiles) files (maxFiles)", collection: collection, location: ContentLocation(file: file)))
        }
        if totalBytes > limits.maxTotalBytes {
            try abort(ContentError(.limitExceeded, "more than \(limits.maxTotalBytes) bytes in total (maxTotalBytes)", collection: collection, location: ContentLocation(file: file)))
        }
    }

    // MARK: Schemas

    /// Compiles a schema once per path. Returns nil after recording an error.
    mutating func loadSchema(_ text: String, collection: String) throws -> ContentSchema? {
        if let cached = schemas[text] { return cached }
        var compiled: ContentSchema?
        do {
            let path = try RelativePath(text)
            let url = try root.checkedFile(path)
            if let bytes = try read(url, path: path, collection: collection) {
                compiled = try ContentSchema.compile(bytes, path: path.string, limits: limits)
            }
        } catch let error as ContentError {
            collector.add(error.filling(collection: collection, location: nil))
        }
        schemas[text] = .some(compiled)
        return compiled
    }
}

extension ContentError {
    /// Fills in collection and location where they are not already set.
    func filling(collection: String?, location: ContentLocation?) -> ContentError {
        ContentError(code, message, collection: self.collection ?? collection, location: self.location ?? location,
                     pointer: pointer, schemaLocation: schemaLocation)
    }
}

enum ReferenceChecker {
    static func check(_ entry: ContentEntry, pattern: ReferencePattern, reference: ContentReference,
                      target: ContentRecords) -> [ContentError] {
        var errors: [ContentError] = []
        for match in pattern.matches(in: entry.data) {
            switch match {
            case .null(let pointer):
                if !reference.nullable {
                    errors.append(ContentError(.invalidReference, "reference to '\(reference.collection)' is null; declare it nullable to allow this",
                                               collection: entry.collection, location: entry.location, pointer: pointer))
                }
            case .wrongKind(let pointer, let found):
                errors.append(ContentError(.invalidReference, "reference pattern \(reference.pattern) cannot look inside a \(found) value",
                                           collection: entry.collection, location: entry.location, pointer: pointer))
            case .value(let pointer, let value):
                guard let id = idText(of: value) else {
                    errors.append(ContentError(.invalidReference, "reference must be a non-empty string or an integer ID, found \(ContentJSONText.excerpt(value))",
                                               collection: entry.collection, location: entry.location, pointer: pointer))
                    continue
                }
                if target[id: id] == nil {
                    errors.append(ContentError(.danglingReference, "no entry with ID '\(LoadRunExcerpt.text(id))' in collection '\(reference.collection)'",
                                               collection: entry.collection, location: entry.location, pointer: pointer))
                }
            }
        }
        return errors
    }
}

enum LoadRunExcerpt {
    static func text(_ text: String) -> String { text.count <= 80 ? text : String(text.prefix(77)) + "..." }
}
