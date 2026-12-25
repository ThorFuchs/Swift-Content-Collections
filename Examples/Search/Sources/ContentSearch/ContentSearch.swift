import ContentCollections
import Foundation
import JSON
import SQLiteSwift
import SQLiteSwiftSearch

/// Full-text search over entries of one snapshot.
///
/// The index is a derived file: it is built from the entries, never changed, and removed with ``close()``. A new
/// snapshot gets a new search, so hits and entries always belong together.
///
/// Give it only entries that a reader may see, for example those of a view. Suggestions come from all indexed words.
public struct ContentSearch: Sendable {
    /// A text to search in.
    public struct Field: Sendable, Hashable {
        /// The JSON Pointer of a string or of an array of strings; nil for the Markdown body.
        public let pointer: String?
        /// How much a match counts, relative to the other fields.
        public let weight: Double

        /// The texts at a pointer.
        public static func text(_ pointer: String, weight: Double = 1) -> Field { Field(pointer: pointer, weight: weight) }
        /// The Markdown body.
        public static let body = Field(pointer: nil, weight: 1)
    }

    private static let data: SQLiteIdentifier = "data"
    private let entries: [ContentEntry]
    private let database: SQLiteDatabase
    private let searcher: SQLiteSearcher
    private let file: URL

    /// Builds an index over the entries.
    ///
    /// - Parameters:
    ///   - entries: The entries to find.
    ///   - fields: The texts to search in.
    ///   - folding: The spellings that count as equal.
    ///   - directory: An existing directory for the index file.
    /// - Throws: `ContentError` if a field is neither text nor missing, `SQLiteError`, or `CancellationError`.
    public init(
        _ entries: some Collection<ContentEntry>, fields: [Field], folding: SQLiteSearchFolding = .standard,
        in directory: URL = FileManager.default.temporaryDirectory
    ) async throws {
        let entries = Array(entries)
        var rows: [[SQLiteValue]] = []
        for (position, entry) in entries.enumerated() {
            try Task.checkCancellation()
            var row: [SQLiteValue] = [.integer(Int64(position)), .text(try StoredJSON.text(of: entry.data))]
            for field in fields { row.append(.text(try Self.text(of: field, in: entry))) }
            rows.append(row)
        }
        let columns = fields.indices.map { "field\($0)" }
        let index = SQLiteSearchIndex(
            "entries_search", table: "entries", rowID: "position",
            fields: zip(columns, fields).map { SQLiteSearchField(SQLiteIdentifier($0), weight: $1.weight) }, folding: folding)
        file = directory.appendingPathComponent("content-search-\(UUID().uuidString).sqlite")
        database = try await SQLiteDatabase.open(SQLiteConfiguration(path: file.path), migrations: [])
        searcher = SQLiteSearcher(database, index: index)
        self.entries = entries
        do {
            try await database.write { [rows] tx throws(SQLiteError) in
                try tx.execute("CREATE TABLE entries (position INTEGER PRIMARY KEY, data TEXT NOT NULL"
                    + columns.map { ", \($0) TEXT NOT NULL" }.joined() + ")")
                let insert = "INSERT INTO entries VALUES (?, ?" + String(repeating: ", ?", count: columns.count) + ")"
                for row in rows { try tx.execute(insert, row) }
                try tx.createSearchIndex(index)
            }
            try await searcher.prepare()
        } catch {
            await close()
            throw error
        }
    }

    /// Searches the entries.
    ///
    /// - Parameters:
    ///   - request: The text and the options. Its own `filter` is replaced.
    ///   - filter: The same filter that a view uses. It applies before the limit.
    public func callAsFunction(
        _ request: SQLiteSearchRequest, filter: ContentFilter? = nil
    ) async throws(SQLiteError) -> SQLiteSearchResults<ContentEntry> {
        var request = request
        if let filter { request.filter = try SQLitePredicate(filter, column: Self.data) } else { request.filter = nil }
        return try await searcher.search(request, columns: ["position"]) { [entries] row throws(SQLiteError) in
            entries[Int(try row.integer(0))]
        }
    }

    /// Closes the index and removes its files. A search afterwards fails.
    public func close() async {
        await database.close()
        for suffix in ["", "-wal", "-shm"] { try? FileManager.default.removeItem(atPath: file.path + suffix) }
    }

    private static func text(of field: Field, in entry: ContentEntry) throws -> String {
        guard let pointer = field.pointer else { return entry.body?.markdown ?? "" }
        switch try entry.value(at: pointer) {
        case .absent, .null: return ""
        case .value(.string(let text)): return text
        case .value(.array(let items)):
            return try items.map { item in
                guard case .string(let text) = item else { throw notText(pointer, entry) }
                return text
            }.joined(separator: "\n")
        default: throw notText(pointer, entry)
        }
    }

    private static func notText(_ pointer: String, _ entry: ContentEntry) -> ContentError {
        ContentError(.wrongKind, "a search field must be a string or an array of strings",
                     collection: entry.collection, location: entry.location, pointer: pointer)
    }
}
