import Foundation
import JSON

/// Identity of a snapshot: SHA-256 over the configuration and every input file's path and bytes.
/// Identical inputs give identical generations on every machine.
public struct ContentGeneration: Sendable, Hashable, CustomStringConvertible {
    /// Lower-case hexadecimal SHA-256.
    public let hex: String
    public var description: String { hex }
}

/// The ordered entries of a records collection.
public struct ContentRecords: RandomAccessCollection, Sendable {
    /// The collection name.
    public let collection: String
    let entries: [ContentEntry]
    let idIndex: [JSONKey: Int]

    public var startIndex: Int { entries.startIndex }
    public var endIndex: Int { entries.endIndex }
    public subscript(position: Int) -> ContentEntry { entries[position] }

    /// The entry with this exact ID, or nil.
    public subscript(id id: String) -> ContentEntry? { idIndex[JSONKey(id)].map { entries[$0] } }
}

/// Direct annotations authored on one top-level schema property.
/// A nil member means that annotation was not authored.
public struct ContentPropertyAnnotations: Sendable {
    /// The property schema's `title`.
    public let title: String?
    /// The property schema's `description`.
    public let description: String?
    /// The property schema's `deprecated`.
    public let deprecated: Bool?
}

/// An immutable, fully validated result of one successful load.
public final class ContentSnapshot: Sendable {
    enum Stored: Sendable {
        case records(ContentRecords)
        case document(ContentEntry)
    }

    /// The snapshot's identity; equal inputs give equal generations.
    public let generation: ContentGeneration
    /// Informational only; not part of the generation.
    public let loadedAt: Date
    /// Collection names in configuration order.
    public let collectionNames: [String]
    /// View names in configuration order.
    public let viewNames: [String]
    private let collections: [String: Stored]
    private let annotationCatalog: [String: [JSONKey: ContentPropertyAnnotations]]
    private let references: [String: [ContentReference]]
    private let views: [String: ContentView]
    private let limits: ContentLimits

    init(generation: ContentGeneration, loadedAt: Date, collectionNames: [String], collections: [String: Stored],
         annotationCatalog: [String: [JSONKey: ContentPropertyAnnotations]],
         references: [String: [ContentReference]], views: [String: ContentView], viewNames: [String], limits: ContentLimits) {
        self.generation = generation; self.loadedAt = loadedAt
        self.collectionNames = collectionNames; self.collections = collections
        self.annotationCatalog = annotationCatalog
        self.references = references; self.views = views; self.viewNames = viewNames
        self.limits = limits
    }

    /// Directly authored top-level property annotations for this collection.
    /// Keys use JSON's exact Unicode-scalar identity. Properties without a supported
    /// annotation are absent; this catalogue does not describe an effective schema.
    public func annotations(in collection: String) throws(ContentError) -> [JSONKey: ContentPropertyAnnotations] {
        guard collections[collection] != nil else {
            throw ContentError(.unknownCollection, "no collection with this name", collection: collection)
        }
        return annotationCatalog[collection] ?? [:]
    }

    /// A view evaluated at load time.
    public func view(_ name: String) throws(ContentError) -> ContentView {
        guard let view = views[name] else { throw ContentError(.unknownView, "no view named '\(name)'") }
        return view
    }

    /// Resolves the reference at a concrete pointer (e.g. `/author` or `/tags/0`) of an entry.
    ///
    /// - Returns: The referenced entry, or nil when the field is missing or (for nullable references) `null`.
    /// - Throws: `invalidPointer` when no declared reference covers the pointer.
    public func resolve(_ entry: ContentEntry, at pointer: String) throws(ContentError) -> ContentEntry? {
        guard let parsed = ContentPointer.parse(pointer) else {
            throw ContentError(.invalidPointer, "malformed JSON Pointer", collection: entry.collection, pointer: pointer)
        }
        guard let reference = references[entry.collection]?.first(where: { ReferencePattern($0.pattern)?.covers(parsed) == true }) else {
            throw ContentError(.invalidPointer, "no reference is declared at this pointer", collection: entry.collection, pointer: pointer)
        }
        switch try entry.value(at: pointer) {
        case .absent, .null: return nil
        case .value(let value):
            // References were checked at load time, so the ID and the target exist.
            return idText(of: value).flatMap { try? records(reference.collection)[id: $0] }
        }
    }

    /// Resolves every reference a declared pattern reaches (e.g. `/tags/*`), in document order. `null`s are skipped.
    public func resolveAll(_ entry: ContentEntry, at pattern: String) throws -> [ContentEntry] {
        try Task.checkCancellation()
        guard let compiled = ReferencePattern(pattern),
              let reference = references[entry.collection]?.first(where: { ReferencePattern($0.pattern)?.segments == compiled.segments }),
              let target = try? records(reference.collection) else {
            try Task.checkCancellation()
            throw ContentError(.invalidPointer, "no reference is declared with this pattern", collection: entry.collection, pointer: pattern)
        }
        var counts = ReferenceTraversalCounts()
        var result: [ContentEntry] = []
        try compiled.visit(in: entry.data, counts: &counts, limits: limits, collection: entry.collection, location: entry.location) { match in
            guard case .value(_, let value) = match, let id = idText(of: value), let found = target[id: id] else { return }
            result.append(found)
        }
        return result
    }

    /// The entries of a records collection, in collection order.
    public func records(_ collection: String) throws(ContentError) -> ContentRecords {
        guard case .records(let records)? = collections[collection] else {
            throw ContentError(.unknownCollection, collections[collection] == nil
                               ? "no collection with this name" : "collection is a document, not records", collection: collection)
        }
        return records
    }

    /// The single entry of a document collection.
    public func document(_ collection: String) throws(ContentError) -> ContentEntry {
        guard case .document(let entry)? = collections[collection] else {
            throw ContentError(.unknownCollection, collections[collection] == nil
                               ? "no collection with this name" : "collection is records, not a document", collection: collection)
        }
        return entry
    }

    /// The records entry with this exact ID, or nil if no entry has it.
    public func entry(_ collection: String, id: String) throws(ContentError) -> ContentEntry? {
        try records(collection)[id: id]
    }
}

/// Holds the current snapshot and replaces it atomically on a successful reload.
public actor ContentStore {
    private enum Source: Sendable {
        case fixed(ContentConfiguration)
        case manifest(path: String, formats: ContentFormatRegistry)
    }
    private let files: ContentFiles
    private let source: Source
    // Internal synchronization seam for exercising the real publication path in tests.
    private let beforePublication: (@Sendable (Int) async -> Void)?
    /// The most recently published snapshot, or nil before the first successful load.
    public private(set) var current: ContentSnapshot?
    private var started = 0
    private var committed = 0
    private var subscribers: [Int: AsyncStream<ContentSnapshot>.Continuation] = [:]
    private var nextSubscriber = 0

    /// Creates a store that loads `configuration` from the directory `root`. Nothing loads until ``reload()``.
    public init(root: URL, configuration: ContentConfiguration) {
        files = .directory(root); source = .fixed(configuration); beforePublication = nil
    }

    /// A store whose configuration is the manifest at `manifest` (relative to the root), re-read on every reload.
    public init(root: URL, manifest: String = "content.json", formats: ContentFormatRegistry = .standard) {
        files = .directory(root); source = .manifest(path: manifest, formats: formats); beforePublication = nil
    }

    /// A store that reads its files from `files`. Each reload reads the tree again.
    public init(files: some ContentFileTree, configuration: ContentConfiguration) {
        self.files = .tree(files); source = .fixed(configuration); beforePublication = nil
    }

    /// A store that reads its files and its manifest from `files`. Each reload reads both again.
    public init(files: some ContentFileTree, manifest: String = "content.json", formats: ContentFormatRegistry = .standard) {
        self.files = .tree(files); source = .manifest(path: manifest, formats: formats); beforePublication = nil
    }

    init(root: URL, configuration: ContentConfiguration, started: Int = 0,
         beforePublication: @escaping @Sendable (Int) async -> Void) {
        files = .directory(root); source = .fixed(configuration); self.started = started
        self.beforePublication = beforePublication
    }

    init(root: URL, manifest: String, formats: ContentFormatRegistry = .standard, started: Int = 0,
         beforePublication: @escaping @Sendable (Int) async -> Void) {
        files = .directory(root); source = .manifest(path: manifest, formats: formats); self.started = started
        self.beforePublication = beforePublication
    }

    init(files: some ContentFileTree, manifest: String = "content.json", formats: ContentFormatRegistry = .standard,
         beforePublication: @escaping @Sendable (Int) async -> Void) {
        self.files = .tree(files); source = .manifest(path: manifest, formats: formats)
        self.beforePublication = beforePublication
    }

    /// The published snapshots, starting with `current` if there is one.
    ///
    /// Each published snapshot is delivered in publication order. A slow consumer only sees the newest
    /// snapshot it has not yet received; intermediate ones are dropped. Failed reloads publish nothing.
    /// The stream ends when the consuming task is cancelled or the stream is dropped.
    public func snapshots() -> AsyncStream<ContentSnapshot> {
        let (stream, continuation) = AsyncStream.makeStream(of: ContentSnapshot.self, bufferingPolicy: .bufferingNewest(1))
        let id = nextSubscriber
        nextSubscriber &+= 1
        subscribers[id] = continuation
        continuation.onTermination = { [weak self] _ in
            Task { await self?.unsubscribe(id) }
        }
        if let current { continuation.yield(current) }
        return stream
    }

    private func unsubscribe(_ id: Int) { subscribers[id] = nil }

    /// Loads from the store's own files and returns this reload's candidate snapshot.
    ///
    /// A successful candidate becomes `current` unless a later-started reload has already published.
    /// Failed or cancelled reloads do not publish or prevent an older success from publishing.
    /// Cancellation observed before publication throws `CancellationError`; cancellation after publication
    /// does not roll back the committed snapshot. Ticket exhaustion throws `ContentLoadFailure`.
    @discardableResult
    public func reload() async throws -> ContentSnapshot { try await reload(from: files) }

    /// Loads from `files` instead of the store's own files, for this reload only.
    ///
    /// The tree supplies every file of the attempt: the manifest if the store uses one, schemas, sources and
    /// transform files. A store with a fixed configuration keeps that configuration. The next ``reload()`` reads
    /// the store's own files again. Publication, failures and cancellation work as in ``reload()``, and both kinds
    /// share one order: equal configuration and bytes give an equal ``ContentSnapshot/generation``.
    ///
    /// Give each reload an immutable tree that holds one revision of the source, such as a
    /// ``ContentMemoryFileTree``. The order of publication is the order in which the store admits the calls. If two
    /// captures overlap, the older one can reach the store last and is then published last. The store cannot detect
    /// that. A host that captures asynchronously has to run capture and reload one after the other, or fix the order
    /// before it starts to capture.
    @discardableResult
    public func reload(files: some ContentFileTree) async throws -> ContentSnapshot { try await reload(from: .tree(files)) }

    private func reload(from files: ContentFiles) async throws -> ContentSnapshot {
        try Task.checkCancellation()
        let (ticket, overflow) = started.addingReportingOverflow(1)
        guard !overflow else {
            try Task.checkCancellation()
            throw ContentLoadFailure(errors: [ContentError(.limitExceeded, "reload ticket capacity exhausted")], truncated: false)
        }
        started = ticket
        do {
            let configuration = switch source {
            case .fixed(let configuration): configuration
            case .manifest(let path, let formats): try ContentConfiguration.manifest(path, in: files, formats: formats)
            }
            let snapshot = try await ContentLoader(files: files, configuration: configuration).load()
            try Task.checkCancellation()
            if let beforePublication { await beforePublication(ticket) }
            try Task.checkCancellation()
            if ticket > committed {
                committed = ticket
                current = snapshot
                for subscriber in subscribers.values { subscriber.yield(snapshot) }
            }
            return snapshot
        } catch {
            try Task.checkCancellation()
            throw error
        }
    }
}
