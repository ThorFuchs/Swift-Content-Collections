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
        // Deliberately without foreign keys: an editorial database can be inconsistent, and the loader has to notice.
        SQLiteMigration(version: 2, name: "content records", sql: """
            CREATE TABLE authors (
                slug TEXT PRIMARY KEY, name TEXT NOT NULL, website TEXT, email TEXT,
                withdrawn INTEGER NOT NULL DEFAULT 0
            ) STRICT;
            CREATE TABLE tags (slug TEXT PRIMARY KEY, label TEXT NOT NULL, withdrawn INTEGER NOT NULL DEFAULT 0) STRICT;
            CREATE TABLE posts (
                slug TEXT PRIMARY KEY, title TEXT NOT NULL, date TEXT NOT NULL, author TEXT NOT NULL,
                tags TEXT NOT NULL DEFAULT '[]', position INTEGER NOT NULL DEFAULT 0,
                draft INTEGER NOT NULL DEFAULT 0, withdrawn INTEGER NOT NULL DEFAULT 0,
                view_count INTEGER, editor_note TEXT
            ) STRICT;
            CREATE TABLE products (sku TEXT PRIMARY KEY, name TEXT NOT NULL, price TEXT NOT NULL, stock INTEGER, note TEXT) STRICT;
            """),
        SQLiteMigration(version: 3, name: "books", sql: """
            CREATE TABLE books (id TEXT PRIMARY KEY, title TEXT NOT NULL, author TEXT NOT NULL, year INTEGER NOT NULL, shelf_note TEXT) STRICT;
            """),
    ]

    /// One statement of a commit, with its values bound in order.
    public struct Change: Sendable {
        let sql: String, values: [SQLiteValue]
        public init(_ sql: String, _ values: [SQLiteValue] = []) { self.sql = sql; self.values = values }
    }

    /// Opens or creates a database in WAL mode, where readers and the writer do not block each other.
    public static func open(path: String) async throws(SQLiteError) -> ContentDatabase {
        ContentDatabase(database: try await .open(SQLiteConfiguration(path: path), migrations: migrations))
    }

    /// Commits a revision that changes files, records or both.
    public func commit(revision: String, files: [String: [UInt8]] = [:], published: Bool = true, removing: [String] = [],
                       changes: [Change] = []) async throws(SQLiteError) {
        try await database.write { (tx) throws(SQLiteError) in
            for path in removing { try tx.execute("DELETE FROM resources WHERE path = ?", [.text(path)]) }
            for (path, bytes) in files {
                try tx.execute("INSERT OR REPLACE INTO resources VALUES (?, ?, ?)", [.text(path), .blob(bytes), .integer(published ? 1 : 0)])
            }
            for change in changes { try tx.execute(change.sql, change.values) }
            try tx.execute("INSERT OR REPLACE INTO meta VALUES ('revision', ?)", [.text(revision)])
        }
    }

    /// Writes a sealed copy with rollback journal, which can be opened as an immutable file.
    public func seal(into path: String) async throws(SQLiteError) { try await database.vacuum(into: path) }

    public func close() async { await database.close() }
}
