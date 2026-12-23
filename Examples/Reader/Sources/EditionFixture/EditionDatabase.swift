import Foundation
import SQLiteSwift

/// The writing side: another application's database with the people and passages of the project.
///
/// The tables have no keys on purpose. A producer can be wrong, and the reader has to notice.
public struct EditionDatabase: Sendable {
    public let database: SQLiteDatabase

    static let migrations = [SQLiteMigration(version: 1, name: "editions", sql: """
        CREATE TABLE release (label TEXT NOT NULL) STRICT;
        CREATE TABLE person (person_id TEXT NOT NULL, display_name TEXT NOT NULL, canonical_url TEXT NOT NULL) STRICT;
        CREATE TABLE passage (
            edition_code TEXT NOT NULL, passage_id TEXT NOT NULL, ordinal INTEGER NOT NULL, body TEXT NOT NULL,
            person_id TEXT, canonical_url TEXT NOT NULL
        ) STRICT;
        """)]

    public struct Change: Sendable {
        let sql: String, values: [SQLiteValue]
        public init(_ sql: String, _ values: [SQLiteValue] = []) { self.sql = sql; self.values = values }

        public static func person(_ id: String, _ name: String, source: String) -> Self {
            Self("INSERT INTO person VALUES (?, ?, ?)", [.text(id), .text(name), .text(source)])
        }

        public static func passage(_ edition: String, _ id: String, at position: Int64, _ text: String, person: String? = nil,
                                   source: String) -> Self {
            Self("INSERT INTO passage VALUES (?, ?, ?, ?, ?, ?)",
                 [.text(edition), .text(id), .integer(position), .text(text), person.map { .text($0) } ?? .null, .text(source)])
        }
    }

    public static func open(path: String) async throws(SQLiteError) -> EditionDatabase {
        EditionDatabase(database: try await .open(SQLiteConfiguration(path: path), migrations: migrations))
    }

    /// Commits changes together with the label of the new release.
    public func commit(release: String, _ changes: [Change]) async throws(SQLiteError) {
        try await database.write { (tx) throws(SQLiteError) in
            for change in changes { try tx.execute(change.sql, change.values) }
            try tx.execute("DELETE FROM release")
            try tx.execute("INSERT INTO release VALUES (?)", [.text(release)])
        }
    }

    public func close() async { await database.close() }

    /// The rows for the record files below `project`, decoded with Foundation and not with the library under test.
    /// They come in reverse, so that a query without `ORDER BY` would show.
    public static func rows(of project: URL) throws -> [Change] {
        struct Person: Decodable { let id: String, name: String, source: String }
        struct Passage: Decodable { let id: String, edition: String, position: Int64, text: String, person: String?, source: String }
        func read<T: Decodable>(_ path: String, _: T.Type) throws -> T {
            try JSONDecoder().decode(T.self, from: Data(contentsOf: project.appendingPathComponent(path)))
        }
        let people = try read("people.json", [Person].self).map { Change.person($0.id, $0.name, source: $0.source) }
        let passages = try ["en", "de"].flatMap { try read("editions/\($0).json", [Passage].self) }.map {
            Change.passage($0.edition, $0.id, at: $0.position, $0.text, person: $0.person, source: $0.source)
        }
        return (people + passages).reversed()
    }
}
