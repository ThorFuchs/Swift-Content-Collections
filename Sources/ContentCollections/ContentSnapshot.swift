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
    public let collection: String
    let entries: [ContentEntry]
    let idIndex: [String: Int]

    public var startIndex: Int { entries.startIndex }
    public var endIndex: Int { entries.endIndex }
    public subscript(position: Int) -> ContentEntry { entries[position] }

    /// The entry with this exact ID, or nil.
    public subscript(id id: String) -> ContentEntry? { idIndex[id].map { entries[$0] } }
}

/// An immutable, fully validated result of one successful load.
public final class ContentSnapshot: Sendable {
    enum Stored: Sendable {
        case records(ContentRecords)
        case document(ContentEntry)
    }

    public let generation: ContentGeneration
    /// Informational only; not part of the generation.
    public let loadedAt: Date
    /// Collection names in configuration order.
    public let collectionNames: [String]
    private let collections: [String: Stored]

    init(generation: ContentGeneration, loadedAt: Date, collectionNames: [String], collections: [String: Stored]) {
        self.generation = generation; self.loadedAt = loadedAt
        self.collectionNames = collectionNames; self.collections = collections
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
    private let loader: ContentLoader
    public private(set) var current: ContentSnapshot?
    private var started = 0
    private var committed = 0

    public init(root: URL, configuration: ContentConfiguration) {
        loader = ContentLoader(root: root, configuration: configuration)
    }

    /// Loads a new snapshot. On success it becomes `current` and is returned.
    /// On failure this throws (`ContentLoadFailure` or `CancellationError`) and `current` is unchanged.
    ///
    /// Overlapping reloads are allowed; a reload that started earlier never replaces the result of one that
    /// started later, so `current` always reflects the most recently started successful load.
    @discardableResult
    public func reload() async throws -> ContentSnapshot {
        started += 1
        let ticket = started
        let snapshot = try await loader.load()
        if ticket > committed {
            committed = ticket
            current = snapshot
        }
        return snapshot
    }
}
