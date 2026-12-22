import Foundation
import JSON
import JSONTransform

/// Loads a configuration into a snapshot: all or nothing.
public struct ContentLoader: Sendable {
    private let files: ContentFiles
    /// What the loader loads.
    public let configuration: ContentConfiguration

    /// The content directory, or nil for a loader that reads a ``ContentFileTree``.
    public var root: URL? { files.url }

    /// A loader that reads the directory at `root`. The directory must exist when ``load()`` runs.
    public init(root: URL, configuration: ContentConfiguration) {
        files = .directory(root); self.configuration = configuration
    }

    /// A loader that reads its files from `files`, for example a ``ContentMemoryFileTree``.
    public init(files: some ContentFileTree, configuration: ContentConfiguration) {
        self.files = .tree(files); self.configuration = configuration
    }

    init(files: ContentFiles, configuration: ContentConfiguration) {
        self.files = files; self.configuration = configuration
    }

    /// Reads, decodes, validates and identifies every collection.
    ///
    /// - Returns: A complete snapshot.
    /// - Throws: `ContentLoadFailure` with every collected error, or `CancellationError`. Never a partial snapshot.
    ///
    /// Loading reads files synchronously and is CPU-bound. It never runs on the caller's actor. Hosts that must keep
    /// the cooperative thread pool free (for example a server under load) can run it on their own executor with
    /// `withTaskExecutorPreference(_:operation:)`; `ContentStore.reload()` honours the same preference.
    @concurrent
    public func load() async throws -> ContentSnapshot {
        // Check at load boundaries and before translating collected errors.
        try Task.checkCancellation()
        let limits = configuration.limits
        var collector = ErrorCollector(limit: max(limits.maxErrors, 1))
        let configurationErrors = configuration.validate()
        guard configurationErrors.isEmpty else {
            try Task.checkCancellation()
            configurationErrors.forEach { collector.add($0) }
            throw collector.failure()
        }
        let contentRoot: any ContentFileTree
        do { contentRoot = try files.resolve() } catch {
            try Task.checkCancellation()
            collector.add(error); throw collector.failure()
        }

        var run = LoadRun(root: contentRoot, limits: limits, collector: collector)
        do {
            try run.hashConfiguration(configuration)
        } catch let error as ContentError {
            try Task.checkCancellation()
            collector.add(error)
            throw collector.failure()
        }
        run.hashMaterializations(configuration)
        run.formatAssertion = configuration.formatAssertion
        // Hashed only when on, so configurations that leave it off keep their generations.
        if configuration.formatAssertion { run.hash("schema.formatAssertion", [UInt8(1)]) }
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
        var referenceCounts = ReferenceTraversalCounts()
        do {
            for definition in configuration.collections {
                let entries = validEntries[definition.name] ?? []
                let checks = definition.references.compactMap { reference -> (ContentReference, ReferencePattern, ContentRecords)? in
                    guard let target = targets[reference.collection], let pattern = ReferencePattern(reference.pattern) else { return nil }
                    return (reference, pattern, target)
                }
                for entry in entries {   // entry-major, so errors stay in file order
                    try Task.checkCancellation()
                    for (reference, pattern, target) in checks {
                        try ReferenceChecker.check(entry, pattern: pattern, reference: reference, target: target,
                                                   counts: &referenceCounts, limits: limits) { run.collector.add($0) }
                    }
                }
            }
        } catch let error as ContentError {
            try Task.checkCancellation()
            run.collector.add(error)
            throw run.collector.failure().sorted(collectionOrder: configuration.collections.map(\.name))
        }

        if !configuration.materializations.isEmpty {
            // Derivation is never started against an invalid or incomplete base.
            guard run.collector.isEmpty else {
                try Task.checkCancellation()
                throw run.collector.failure().sorted(collectionOrder: configuration.collections.map(\.name))
            }
            do {
                try run.materialize(configuration.materializations, sources: configuration.collections, targets: targets,
                                    limits: configuration.materializationLimits, stored: &stored)
            } catch is LoadRun.Abort {
                try Task.checkCancellation()
                throw run.collector.failure().sorted(collectionOrder: configuration.collections.map(\.name) + configuration.materializations.map(\.name))
            }
        }

        // Views: evaluated only when their source collection loaded.
        var views: [String: ContentView] = [:]
        var viewCounts = ViewPreparationCounts()
        var viewTraversal = ReferenceTraversalCounts()
        for view in configuration.views {
            guard case .records(let records)? = stored[view.from] else { continue }
            do {
                views[view.name] = try ViewEvaluator.evaluate(view, records: records, counts: &viewCounts, traversal: &viewTraversal, limits: limits)
            } catch let error as ContentError {
                try Task.checkCancellation()
                run.collector.add(error)
                if error.code == .limitExceeded { break }
            }
        }

        guard run.collector.isEmpty else {
            try Task.checkCancellation()
            throw run.collector.failure().sorted(collectionOrder: configuration.collections.map(\.name) + configuration.materializations.map(\.name))
        }
        var referenceMap: [String: [ContentReference]] = [:]
        for definition in configuration.collections { referenceMap[definition.name] = definition.references.references }
        let generation: ContentGeneration
        do { generation = try run.generation() } catch let error as ContentError {
            try Task.checkCancellation()
            run.collector.add(error)
            throw run.collector.failure()
        }
        let snapshot = ContentSnapshot(generation: generation, loadedAt: Date(),
                                       collectionNames: configuration.collections.map(\.name) + configuration.materializations.map(\.name), collections: stored,
                                       annotationCatalog: run.annotationCatalog,
                                       references: referenceMap, views: views, viewNames: configuration.views.map(\.name), limits: limits)
        try Task.checkCancellation()
        return snapshot
    }
}

/// Mutable state of one load.
private struct LoadRun {
    struct Abort: Error {}

    let root: any ContentFileTree
    let limits: ContentLimits
    var collector: ErrorCollector
    private let hasher = GenerationDigest()
    private var totalBytes = 0
    private var filesRead = 0
    private var discovery = DirectoryDiscovery()
    private var entryCount = 0
    private var schemas: [JSONKey: ContentSchema?] = [:]
    private var transformFiles: [JSONKey: [UInt8]] = [:]
    var annotationCatalog: [String: [JSONKey: ContentPropertyAnnotations]] = [:]
    var formatAssertion = false

    init(root: any ContentFileTree, limits: ContentLimits, collector: ErrorCollector) {
        self.root = root; self.limits = limits; self.collector = collector
    }

    mutating func hash(_ tag: String, _ bytes: some Sequence<UInt8>) {
        let payload = Array(bytes)
        hasher.update(Array("\(tag)\u{0}\(payload.count)\u{0}".utf8))
        hasher.update(payload)
    }

    mutating func hashConfiguration(_ configuration: ContentConfiguration) throws {
        var encoder = ConfigurationIdentityEncoder(hasher: hasher)
        try encoder.encode(configuration)
    }

    func generation() throws -> ContentGeneration {
        ContentGeneration(hex: try hasher.finalize())
    }

    /// Records an error that makes further work pointless, then stops the load.
    mutating func abort(_ error: ContentError) throws -> Never {
        collector.add(error)
        throw Abort()
    }

    /// Hash the authored definitions and limits using length-delimited fields and fixed metric order.
    mutating func hashMaterializations(_ configuration: ContentConfiguration) {
        guard !configuration.materializations.isEmpty else { return }
        func bytes(_ number: UInt64) -> [UInt8] {
            var big = number.bigEndian
            return withUnsafeBytes(of: &big) { Array($0) }
        }
        hash("materializations.count", bytes(UInt64(configuration.materializations.count)))
        for value in configuration.materializationLimits.values { hash("materializations.limit", bytes(value)) }
        for definition in configuration.materializations {
            hash("materialization.name", definition.name.utf8)
            hash("materialization.source", definition.source.utf8)
            switch definition.transform {
            case .inline(let source): hash("materialization.transform", source.utf8)
            case .file(let path): hash("materialization.transform.file", path.utf8)
            }
            hash("materialization.schema", definition.schema.utf8)
            for policy in [definition.compilationLimits, definition.executionLimits] {
                for metric in JSONTransformLimits.Metric.allCases {
                    hash("materialization.transform-limit", metric.rawValue.utf8)
                    hash("materialization.limit-value", bytes(policy[metric]))
                }
                for metric in JSONResourceMetric.allCases {
                    hash("materialization.json-limit", metric.rawValue.utf8)
                    hash("materialization.limit-value", bytes(policy.json[metric]))
                }
            }
        }
        // Preserve the established identity byte-for-byte when no bindings are declared.
        if configuration.materializations.contains(where: { !$0.bindings.isEmpty }) {
            hash("materialization-bindings.version", [1])
            for value in configuration.materializationLimits.bindingValues { hash("materialization-bindings.limit", bytes(value)) }
            for definition in configuration.materializations where !definition.bindings.isEmpty {
                hash("materialization-bindings.owner", definition.name.utf8)
                hash("materialization-bindings.count", bytes(UInt64(definition.bindings.count)))
                let source = configuration.collections.first { $0.name == definition.source }
                for binding in definition.bindings {
                    hash("binding.name", binding.name.utf8)
                    hash("binding.pattern", binding.pattern.utf8)
                    hash("binding.missing", binding.missing.rawValue.utf8)
                    if let pattern = ReferencePattern(binding.pattern),
                       let reference = source?.references.first(where: { ReferencePattern($0.pattern)?.segments == pattern.segments }) {
                        hash("binding.target", reference.collection.utf8)
                        hash("binding.nullable", [reference.nullable ? 1 : 0])
                    }
                }
            }
        }
    }

    mutating func materialize(_ definitions: [ContentMaterializationDefinition],
                              sources: [ContentCollectionDefinition], targets: [String: ContentRecords],
                              limits policy: ContentMaterializationLimits,
                              stored: inout [String: ContentSnapshot.Stored]) throws {
        var work: UInt64 = 0
        var inputs: UInt64 = 0
        var outputs: UInt64 = 0
        var retained: UInt64 = 0
        var referenceItems: UInt64 = 0
        var sourceBytes: UInt64 = 0
        func charge(_ counter: inout UInt64, _ amount: UInt64, maximum: UInt64,
                    name: String, collection: String, location: ContentLocation? = nil) throws {
            let (next, overflow) = counter.addingReportingOverflow(amount)
            guard !overflow, next <= maximum else {
                throw ContentError(.limitExceeded, "materialization exceeded \(name)", collection: collection, location: location)
            }
            counter = next
        }
        for definition in definitions {
            try Task.checkCancellation()
            var activeLocation: ContentLocation?
            var activeEntry: ContentEntry?
            // The location and pointer of a failed output describe the source file and the prepared field. This adds
            // which validated input the output was prepared from.
            func withOrigin(_ error: ContentError) -> ContentError {
                guard let entry = activeEntry else { return error }
                let id = entry.id.map { " entry '\(LoadRunExcerpt.text($0))'" } ?? ""
                return ContentError(error.code, "\(error.message) (prepared from '\(definition.source)'\(id))", collection: error.collection,
                                    location: error.location, pointer: error.pointer, schemaLocation: error.schemaLocation)
            }
            do {
                guard case .records(let source)? = stored[definition.source] else {
                    throw ContentError(.configuration, "materialization source is unavailable", collection: definition.name)
                }
                guard let sourceDefinition = sources.first(where: { $0.name == definition.source && $0.mode == .records }) else {
                    throw ContentError(.configuration, "materialization base definition is unavailable", collection: definition.name)
                }
                let bindings = try referenceBindingPlans(definition, source: sourceDefinition)
                let sourceText: String
                switch definition.transform {
                case .inline(let text):
                    sourceText = text
                case .file(let text):
                    activeLocation = ContentLocation(file: text)
                    let allowance = min(policy.maxSourceBytes - sourceBytes, definition.compilationLimits[.sourceBytes])
                    let bytes = try transformFile(text, collection: definition.name, remainingSourceBytes: allowance)
                    guard let decoded = String(validating: bytes, as: UTF8.self) else {
                        throw ContentError(.decode, "transform file is not valid UTF-8", collection: definition.name, location: activeLocation)
                    }
                    hash("materialization.transform.file-bytes", bytes)
                    sourceText = decoded
                }
                try charge(&sourceBytes, UInt64(sourceText.utf8.count), maximum: policy.maxSourceBytes,
                           name: "maxSourceBytes", collection: definition.name, location: activeLocation)
                var compileLimits = definition.compilationLimits
                compileLimits[.workUnits] = min(compileLimits[.workUnits], policy.maxWorkUnits - work)
                let compiled = try JSONOperationReport.collecting { statistics in
                    try JSONTransformProgram.compile(sourceText,
                        variables: Set(definition.bindings.map(\.name)), limits: compileLimits, statistics: &statistics)
                }
                try charge(&work, compiled.statistics[.workUnits], maximum: policy.maxWorkUnits,
                           name: "maxWorkUnits", collection: definition.name)
                activeLocation = nil
                guard let schema = try loadSchema(definition.schema, collection: definition.name) else { throw Abort() }
                annotationCatalog[definition.name] = schema.annotations
                var entries: [ContentEntry] = []
                for original in source {
                    activeLocation = original.location
                    activeEntry = original
                    try Task.checkCancellation()
                    try charge(&inputs, 1, maximum: policy.maxInputRecords, name: "maxInputRecords", collection: definition.name, location: original.location)
                    try charge(&outputs, 1, maximum: policy.maxOutputRecords, name: "maxOutputRecords", collection: definition.name, location: original.location)
                    let (nextEntryCount, overflow) = entryCount.addingReportingOverflow(1)
                    guard !overflow, nextEntryCount <= limits.maxEntries else {
                        throw ContentError(.limitExceeded, "materialized entries exceed maxEntries", collection: definition.name, location: original.location)
                    }
                    entryCount = nextEntryCount
                    let values = try resolveReferenceBindings(bindings, entry: original, targets: targets, output: definition.name,
                                                              limits: policy, totalItems: &referenceItems)
                    var executionLimits = definition.executionLimits
                    executionLimits[.workUnits] = min(executionLimits[.workUnits], policy.maxWorkUnits - work)
                    let report = try materializationOutput(compiled.result, input: original.data, bindings: values, limits: executionLimits,
                                                           collection: definition.name, location: original.location)
                    try charge(&work, report.statistics[.workUnits], maximum: policy.maxWorkUnits,
                               name: "maxWorkUnits", collection: definition.name, location: original.location)
                    var admissionLimits = definition.executionLimits.json
                    admissionLimits[.maxDepth] = min(admissionLimits[.maxDepth], UInt64(limits.maxDepth))
                    admissionLimits[.retainedBytes] = min(admissionLimits[.retainedBytes], policy.maxRetainedOutputBytes - retained)
                    let admission = try JSON.withComposition(limits: admissionLimits) { (scope: borrowing JSONCompositionScope) in
                        _ = try scope.admitTrusted(report.result)
                    }
                    try charge(&retained, admission.statistics.peakLogicalRetainedBytes, maximum: policy.maxRetainedOutputBytes,
                               name: "maxRetainedOutputBytes", collection: definition.name, location: original.location)
                    let errors = schema.violations(of: ContentDecodedItem(data: report.result), collection: definition.name, location: original.location)
                    try Task.checkCancellation()
                    if !errors.isEmpty {
                        errors.forEach { collector.add(withOrigin($0)) }
                        throw Abort()
                    }
                    entries.append(ContentEntry(collection: definition.name, id: original.id, data: report.result,
                                                body: original.body, location: original.location))
                }
                let index = Dictionary(uniqueKeysWithValues: entries.enumerated().compactMap { offset, entry in entry.id.map { (JSONKey($0), offset) } })
                stored[definition.name] = .records(ContentRecords(collection: definition.name, entries: entries, idIndex: index))
            } catch is CancellationError {
                throw CancellationError()
            } catch let failure as JSONTransformFailure {
                if failure.category == .cancelled { throw CancellationError() }
                let code: ContentError.Code = switch failure.category {
                case .resource: .limitExceeded
                case .compilation, .configuration: .configuration
                default: .materialization
                }
                // Native fixed identifiers carry no transform source or instance data.
                var detail = failure.metric.map { " (\($0))" } ?? ""
                if let limit = failure.limit { detail += " limit=\(limit)" }
                if let offset = failure.byteOffset { detail += " at transform byte \(offset)" }
                try abort(withOrigin(ContentError(code, "materialization transform failed: \(failure.code)\(detail)", collection: definition.name, location: activeLocation)))
            } catch let failure as JSONFailure {
                let metric = failure.resource.map { " (\($0.metric.rawValue))" } ?? ""
                try abort(withOrigin(ContentError(failure.category == .resource ? .limitExceeded : .materialization,
                                                  "materialization output admission failed: \(failure.code.rawValue)\(metric)", collection: definition.name, location: activeLocation)))
            } catch let error as ContentError {
                try abort(withOrigin(error))
            }
        }
    }

    // MARK: Collections

    /// Loads one collection. `stored` is nil when anything failed; `validEntries` holds every entry that passed.
    mutating func load(_ definition: ContentCollectionDefinition) throws -> (stored: ContentSnapshot.Stored?, validEntries: [ContentEntry]) {
        let name = definition.name
        let errorsBefore = collector.errors.count
        let schema = try loadSchema(definition.schema, collection: name)
        if let schema { annotationCatalog[name] = schema.annotations }
        var entries: [ContentEntry] = []
        var firstLocationByID: [JSONKey: ContentLocation] = [:]
        var itemCount = 0
        var failed = schema == nil

        for source in definition.sources {
            for input in try inputs(of: source, collection: name) {
                try Task.checkCancellation()
                let items: [ContentDecodedItem]
                do {
                    items = try definition.format.decode(input.bytes, context: ContentFormatContext(
                        collection: name, mode: definition.mode, file: input.file, limits: limits, schema: schema?.compiled.document.raw))
                } catch is CancellationError {
                    throw CancellationError()
                } catch let error as ContentError {
                    try Task.checkCancellation()
                    collector.add(error.filling(collection: name, location: ContentLocation(file: input.file)))
                    failed = true; continue
                } catch {
                    try Task.checkCancellation()
                    collector.add(ContentError(.decode, "file could not be decoded", collection: name, location: ContentLocation(file: input.file)))
                    failed = true; continue
                }
                for item in items {
                    let (nextItems, itemOverflow) = itemCount.addingReportingOverflow(1)
                    let (nextEntries, entryOverflow) = entryCount.addingReportingOverflow(1)
                    if itemOverflow || entryOverflow || nextEntries > limits.maxEntries {
                        try abort(ContentError(.limitExceeded, "more than \(limits.maxEntries) entries (maxEntries)", collection: name,
                                               location: ContentLocation(file: input.file, line: item.line, index: item.index)))
                    }
                    itemCount = nextItems; entryCount = nextEntries
                    if entryCount % 1024 == 0 { try Task.checkCancellation() }
                    let location = ContentLocation(file: input.file, line: item.line, index: item.index)
                    guard let entry = admit(item, location: location, input: input, definition: definition, schema: schema) else {
                        failed = true; continue
                    }
                    if let id = entry.id {
                        if let first = firstLocationByID[JSONKey(id)] {
                            collector.add(ContentError(.duplicateID, "ID '\(Self.excerpt(id))' is already used by \(first)", collection: name, location: location))
                            failed = true; continue
                        }
                        firstLocationByID[JSONKey(id)] = location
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
            let index = Dictionary(uniqueKeysWithValues: entries.enumerated().compactMap { offset, entry in entry.id.map { (JSONKey($0), offset) } })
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
        let id: String?
        do { id = try identify(item.data, strategy: definition.id, input: input, collection: name, location: location) } catch {
            collector.add(error); return nil
        }
        if let schema {
            let violations = schema.violations(of: item, collection: name, location: location)
            if !violations.isEmpty { violations.forEach { collector.add($0) }; return nil }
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
            guard bytes.count <= limits.maxFileBytes else {
                collector.add(ContentError(.limitExceeded, "inline source is larger than \(limits.maxFileBytes) bytes (maxFileBytes)",
                                           collection: collection, location: ContentLocation(file: name)))
                return []
            }
            try count(bytes.count, file: name, collection: collection)
            hash("inline\u{0}\(collection)\u{0}\(name)", bytes)
            return [Input(file: name, relativeToSource: [name], bytes: bytes)]

        case .file(let text, let optional):
            guard let path = try? RelativePath(text) else { return [] }   // rejected during configuration validation
            do {
                guard let bytes = try read(path, collection: collection) else { return [] }
                return [Input(file: path.string, relativeToSource: [path.components.last ?? path.string], bytes: bytes)]
            } catch let error as ContentError {
                if error.code == .fileNotFound && optional { return [] }
                collector.add(error.filling(collection: collection, location: nil)); return []
            }

        case .directory(let text, let pattern, let optional):
            guard let directory = try? RelativePath(text, allowRoot: true), let glob = Glob(pattern) else { return [] }
            let paths: [RelativePath]
            do { paths = try root.files(in: directory, matching: glob, limits: limits, discovery: &discovery) } catch let error as ContentError {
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
                    if let bytes = try read(path, collection: collection) {
                        result.append(Input(file: path.string, relativeToSource: Array(path.components.dropFirst(directory.components.count)), bytes: bytes))
                    }
                } catch let error as ContentError {
                    collector.add(error.filling(collection: collection, location: nil))
                }
            }
            return result
        }
    }

    /// Reads a file within limits. Returns nil after recording a non-fatal error; throws `fileNotFound`.
    mutating func read(_ path: RelativePath, collection: String) throws -> [UInt8]? {
        let location = ContentLocation(file: path.string)
        guard filesRead < limits.maxFiles else {
            try abort(ContentError(.limitExceeded, "more than \(limits.maxFiles) files (maxFiles)", collection: collection, location: location))
        }
        let (remaining, overflow) = limits.maxTotalBytes.subtractingReportingOverflow(totalBytes)
        guard !overflow, remaining >= 0 else {
            try abort(ContentError(.limitExceeded, "total byte accounting exceeds maxTotalBytes", collection: collection, location: location))
        }
        let cap = min(limits.maxFileBytes, remaining)
        let aggregateBound = remaining < limits.maxFileBytes
        let message = aggregateBound ? "more than \(limits.maxTotalBytes) bytes in total (maxTotalBytes)" :
            "file is larger than \(limits.maxFileBytes) bytes (maxFileBytes)"
        let bytes: [UInt8]
        do {
            bytes = try root.boundedRead(path, maximum: cap, limitMessage: message)
        } catch let error as ContentError {
            if error.code == .limitExceeded && aggregateBound { try abort(error.filling(collection: collection, location: nil)) }
            // Missing files go to the caller, which knows whether the source is optional.
            if error.code == .fileNotFound { throw error.filling(collection: collection, location: nil) }
            collector.add(error.filling(collection: collection, location: nil))
            return nil
        }
        try count(bytes.count, file: path.string, collection: collection)
        hash("file\u{0}\(collection)\u{0}\(path.string)", bytes)
        return bytes
    }

    mutating func count(_ bytes: Int, file: String, collection: String) throws {
        let (nextFiles, fileOverflow) = filesRead.addingReportingOverflow(1)
        let (nextBytes, byteOverflow) = totalBytes.addingReportingOverflow(bytes)
        if fileOverflow || nextFiles > limits.maxFiles {
            try abort(ContentError(.limitExceeded, "more than \(limits.maxFiles) files (maxFiles)", collection: collection, location: ContentLocation(file: file)))
        }
        if bytes < 0 || byteOverflow || nextBytes > limits.maxTotalBytes {
            try abort(ContentError(.limitExceeded, "more than \(limits.maxTotalBytes) bytes in total (maxTotalBytes)", collection: collection, location: ContentLocation(file: file)))
        }
        filesRead = nextFiles
        totalBytes = nextBytes
    }

    /// Reads each transform path once per load. Source usage is charged separately per definition.
    /// The trusted-local-filesystem model does not promise race-free confinement under concurrent mutation.
    mutating func transformFile(_ text: String, collection: String, remainingSourceBytes: UInt64) throws -> [UInt8] {
        let path = try RelativePath(text)
        let location = ContentLocation(file: path.string)
        if let cached = transformFiles[JSONKey(path.string)] {
            guard UInt64(cached.count) <= remainingSourceBytes else {
                throw ContentError(.limitExceeded, "transform source exceeds maxSourceBytes or native sourceBytes", collection: collection, location: location)
            }
            return cached
        }
        try Task.checkCancellation()
        guard filesRead < limits.maxFiles else {
            throw ContentError(.limitExceeded, "transform file exceeds maxFiles", collection: collection, location: location)
        }
        let (remainingTotal, overflow) = limits.maxTotalBytes.subtractingReportingOverflow(totalBytes)
        guard !overflow, remainingTotal >= 0 else {
            throw ContentError(.limitExceeded, "total byte accounting exceeds maxTotalBytes", collection: collection, location: location)
        }
        let sourceCap = Int(min(remainingSourceBytes, UInt64(Int.max)))
        let cap = min(limits.maxFileBytes, remainingTotal, sourceCap)
        let bytes: [UInt8]
        do {
            bytes = try root.boundedRead(path, maximum: cap,
                                         limitMessage: "transform file exceeds maxFileBytes, maxTotalBytes, maxSourceBytes or native sourceBytes")
        } catch let error as ContentError {
            throw error.filling(collection: collection, location: nil)
        }
        try count(bytes.count, file: path.string, collection: collection)
        transformFiles[JSONKey(path.string)] = bytes
        return bytes
    }

    // MARK: Schemas

    /// Compiles a schema once per path. Returns nil after recording an error.
    mutating func loadSchema(_ text: String, collection: String) throws -> ContentSchema? {
        let key = JSONKey(text)
        if let cached = schemas[key] { return cached }
        var compiled: ContentSchema?
        do {
            let path = try RelativePath(text)
            if let bytes = try read(path, collection: collection) {
                compiled = try ContentSchema.compile(bytes, path: path.string, limits: limits)
                compiled?.formatAssertion = formatAssertion
            }
        } catch let error as ContentError {
            try Task.checkCancellation()
            collector.add(error.filling(collection: collection, location: nil))
        }
        schemas[key] = .some(compiled)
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
                      target: ContentRecords, counts: inout ReferenceTraversalCounts, limits: ContentLimits,
                      report: (ContentError) -> Void) throws {
        try pattern.visit(in: entry.data, counts: &counts, limits: limits, collection: entry.collection, location: entry.location) { match in
            switch match {
            case .null(let pointer):
                if !reference.nullable {
                    report(ContentError(.invalidReference, "reference to '\(reference.collection)' is null; declare it nullable to allow this",
                                               collection: entry.collection, location: entry.location, pointer: pointer))
                }
            case .wrongKind(let pointer, let found):
                report(ContentError(.invalidReference, "reference pattern \(reference.pattern) cannot look inside a \(found) value",
                                           collection: entry.collection, location: entry.location, pointer: pointer))
            case .value(let pointer, let value):
                guard let id = idText(of: value) else {
                    report(ContentError(.invalidReference, "reference must be a non-empty string or an integer ID, found \(ContentJSONText.excerpt(value))",
                                               collection: entry.collection, location: entry.location, pointer: pointer))
                    return
                }
                if target[id: id] == nil {
                    report(ContentError(.danglingReference, "no entry with ID '\(LoadRunExcerpt.text(id))' in collection '\(reference.collection)'",
                                               collection: entry.collection, location: entry.location, pointer: pointer))
                }
            }
        }
    }
}

enum LoadRunExcerpt {
    static func text(_ text: String) -> String { text.count <= 80 ? text : String(text.prefix(77)) + "..." }
}
