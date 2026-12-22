import SQLiteSwift

/// The writing side of the example: a content database that always changes files and revision together.
///
/// A real project has its own editorial database. What matters for a capture is only that every change of content and
/// its `revision` are committed in one transaction.
public struct ContentDatabase: Sendable {
    public let database: SQLiteDatabase

    static let migrations = [
        SQLiteMigration(version: 1, name: "content resources", sql: """
            CREATE TABLE meta (key TEXT PRIMARY KEY, value TEXT NOT NULL) STRICT;
            CREATE TABLE resources (
                path TEXT PRIMARY KEY,
                bytes BLOB NOT NULL,
                published INTEGER NOT NULL CHECK (published IN (0, 1))
            ) STRICT;
            """),
    ]

    /// Opens or creates a database in WAL mode, where readers and the writer do not block each other.
    public static func open(path: String) async throws(SQLiteError) -> ContentDatabase {
        ContentDatabase(database: try await .open(SQLiteConfiguration(path: path), migrations: migrations))
    }

    /// Commits a revision that writes and removes files.
    public func commit(revision: String, files: [String: [UInt8]] = [:], published: Bool = true, removing: [String] = []) async throws(SQLiteError) {
        try await database.write { (tx) throws(SQLiteError) in
            for path in removing { try tx.execute("DELETE FROM resources WHERE path = ?", [.text(path)]) }
            for (path, bytes) in files {
                try tx.execute("INSERT OR REPLACE INTO resources VALUES (?, ?, ?)", [.text(path), .blob(bytes), .integer(published ? 1 : 0)])
            }
            try tx.execute("INSERT OR REPLACE INTO meta VALUES ('revision', ?)", [.text(revision)])
        }
    }

    /// Writes a sealed copy with rollback journal, which can be opened as an immutable file.
    public func seal(into path: String) async throws(SQLiteError) { try await database.vacuum(into: path) }

    public func close() async { await database.close() }
}
