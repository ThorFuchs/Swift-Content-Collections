import SQLiteSwift
import SQLiteSwiftModels

/// The label of the current release. Every batch that changes a person or a passage changes it too.
struct ReleaseRecord: SQLiteRecord {
    var id: Int64 = 1
    var label: String
    static let idColumn = SQLiteColumn("release_id", \Self.id, .integer)
    static let labelColumn = SQLiteColumn("label", \Self.label, .text)
    static let descriptor = SQLiteRecordDescriptor(table: "release", key: idColumn, columns: labelColumn) { row throws(SQLiteError) in
        ReleaseRecord(id: try row.value(idColumn), label: try row.value(labelColumn))
    }
}

public struct PersonRecord: SQLiteRecord {
    public var id: String, name: String, source: String
    public init(id: String, name: String, source: String) { self.id = id; self.name = name; self.source = source }
    static let idColumn = SQLiteColumn("person_id", \Self.id, .text)
    static let nameColumn = SQLiteColumn("display_name", \Self.name, .text)
    static let sourceColumn = SQLiteColumn("canonical_url", \Self.source, .text)
    public static let descriptor = SQLiteRecordDescriptor(table: "person", key: idColumn, columns: nameColumn, sourceColumn) { row throws(SQLiteError) in
        PersonRecord(id: try row.value(idColumn), name: try row.value(nameColumn), source: try row.value(sourceColumn))
    }
}

/// A passage of one edition. The key joins edition and passage; readers get the two columns.
public struct PassageRecord: SQLiteRecord {
    public var id: String { "\(edition)/\(passage)" }
    public var edition: String, passage: String, position: Int64, text: String, person: String?, source: String
    public init(edition: String, passage: String, position: Int64, text: String, person: String?, source: String) {
        self.edition = edition; self.passage = passage; self.position = position; self.text = text
        self.person = person; self.source = source
    }
    static let idColumn = SQLiteColumn("row_key", \Self.id, .text)
    static let editionColumn = SQLiteColumn("edition_code", \Self.edition, .text)
    static let passageColumn = SQLiteColumn("passage_id", \Self.passage, .text)
    static let positionColumn = SQLiteColumn("ordinal", \Self.position, .integer)
    static let textColumn = SQLiteColumn("body", \Self.text, .text)
    static let personColumn = SQLiteColumn("person_id", \Self.person, .optional(.text))
    static let sourceColumn = SQLiteColumn("canonical_url", \Self.source, .text)
    public static let descriptor = SQLiteRecordDescriptor(
        table: "passage", key: idColumn,
        columns: editionColumn, passageColumn, positionColumn, textColumn, personColumn, sourceColumn
    ) { row throws(SQLiteError) in
        PassageRecord(edition: try row.value(editionColumn), passage: try row.value(passageColumn), position: try row.value(positionColumn),
                      text: try row.value(textColumn), person: try row.value(personColumn), source: try row.value(sourceColumn))
    }
}

/// Something the application stores next to the content. No reader depends on it.
public struct VisitRecord: SQLiteRecord {
    public var id: String
    public init(id: String) { self.id = id }
    static let idColumn = SQLiteColumn("visit_id", \Self.id, .text)
    public static let descriptor = SQLiteRecordDescriptor(table: "visit", key: idColumn) { row throws(SQLiteError) in
        VisitRecord(id: try row.value(idColumn))
    }
}

/// The writing application. It has the tables that `EditionRecords` reads, and changes them through a model store.
public struct LiveDatabase: Sendable {
    public let store: SQLiteModelStore
    /// Wall-clock time for each read of the followed value.
    let timeout: Duration

    public static let migrations = [
        SQLiteModelSchema.migration(version: 1),
        SQLiteMigration(version: 2, name: "editions", sql: """
            CREATE TABLE release (
                release_id INTEGER PRIMARY KEY, label TEXT NOT NULL,
                revision INTEGER NOT NULL CHECK (revision >= 1), incarnation BLOB NOT NULL
            ) STRICT;
            CREATE TABLE person (
                person_id TEXT PRIMARY KEY, display_name TEXT NOT NULL, canonical_url TEXT NOT NULL,
                revision INTEGER NOT NULL CHECK (revision >= 1), incarnation BLOB NOT NULL
            ) STRICT;
            CREATE TABLE passage (
                row_key TEXT PRIMARY KEY, edition_code TEXT NOT NULL, passage_id TEXT NOT NULL, ordinal INTEGER NOT NULL,
                body TEXT NOT NULL, person_id TEXT, canonical_url TEXT NOT NULL,
                revision INTEGER NOT NULL CHECK (revision >= 1), incarnation BLOB NOT NULL
            ) STRICT;
            CREATE TABLE visit (
                visit_id TEXT PRIMARY KEY, revision INTEGER NOT NULL CHECK (revision >= 1), incarnation BLOB NOT NULL
            ) STRICT;
            """),
    ]

    public static func open(path: String, timeout: Duration = .seconds(5)) async throws(SQLiteError) -> LiveDatabase {
        LiveDatabase(store: SQLiteModelStore(database: try await .open(SQLiteConfiguration(path: path), migrations: migrations)), timeout: timeout)
    }

    /// Commits content and the label of its release in one transaction.
    @discardableResult
    public func commit(release label: String, _ writes: [SQLiteRecordWrite]) async throws(SQLiteError) -> SQLiteRecordBatchOutcome {
        let current = try await store.database.read { (tx) throws(SQLiteError) in try tx.fetchAll(ReleaseRecord.self).first }
        let release = ReleaseRecord(label: label)
        return try await store.writeRecords(writes + [current.map { .update(release, expecting: $0.version) } ?? .insert(release)])
    }

    /// Edits every passage and commits the result together with the label.
    public func commit(release label: String, editing edit: @Sendable (inout PassageRecord) -> Void) async throws(SQLiteError) {
        let passages = try await store.database.read { (tx) throws(SQLiteError) in try tx.fetchAll(PassageRecord.self) }
        try await commit(release: label, passages.map {
            var passage = $0.value
            edit(&passage)
            return .update(passage, expecting: $0.version)
        })
    }

    /// Commits something that no reader depends on.
    public func recordVisit(_ id: String) async throws(SQLiteError) {
        try await store.writeRecords([.insert(VisitRecord(id: id))])
    }

    /// The label of the current release, first now and then after each batch of this store that changes it.
    ///
    /// This is the one value that readers follow, and `release` the one table it depends on. That is enough because
    /// `commit` writes the label with every change. A batch that leaves the label alone is not reported.
    public func releases(bufferSize: Int = 64, onRead: @escaping @Sendable () -> Void = {}) -> SQLiteLiveProjection<String?> {
        store.projection(reading: ["release"], limits: SQLiteOperationLimits(timeout: timeout), bufferSize: bufferSize) { (tx) throws(SQLiteError) in
            let label = try tx.queryOne("SELECT label FROM release").map { (row) throws(SQLiteError) in try row.text(0) }
            onRead()
            return label
        }
    }

    public func close() async { await store.close() }
}
