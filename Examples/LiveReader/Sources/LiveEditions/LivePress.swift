import EditionFixture
import EditionPublication
import Foundation
import PublicationControl
import SQLiteContent
import SQLiteSwift
import SQLiteSwiftModels

/// Publishes the synthetic project of ../Reader under several names: the same IDs, with other texts and another title.
/// The example and the tests share it.
public struct LivePress: Sendable {
    public let root: URL
    public let database: LiveDatabase
    public let publisher: Publisher
    public let source: PublicationSource
    let project: URL

    /// `timeout` bounds each read of the database, by the wall clock.
    public init(project: URL, root: URL, timeout: Duration = .seconds(5)) async throws {
        self.root = root; self.project = project
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let path = root.appendingPathComponent("editions.sqlite").path
        database = try await LiveDatabase.open(path: path, timeout: timeout)
        publisher = Publisher(root: root)
        source = .directory(root, database: path, limits: CaptureLimits(timeout: timeout))
        try publisher.permit(["en", "de"])

        struct Person: Decodable { let id: String, name: String, source: String }
        struct Passage: Decodable { let id: String, edition: String, position: Int64, text: String, person: String?, source: String }
        func read<T: Decodable>(_ path: String, _: T.Type) throws -> T {
            try JSONDecoder().decode(T.self, from: Data(contentsOf: project.appendingPathComponent(path)))
        }
        let people = try read("people.json", [Person].self).map { SQLiteRecordWrite.insert(PersonRecord(id: $0.id, name: $0.name, source: $0.source)) }
        let passages = try ["en", "de"].flatMap { try read("editions/\($0).json", [Passage].self) }.map {
            SQLiteRecordWrite.insert(PassageRecord(edition: $0.edition, passage: $0.id, position: $0.position, text: $0.text, person: $0.person, source: $0.source))
        }
        try await database.commit(release: "none", people + passages)
    }

    /// Writes the export and announces it. The rows may follow or be there already.
    public func announce(_ name: String) throws {
        let files = try Publisher.files(of: project, title: "Title \(name)")
        try publisher.export("files-\(name)", files)
        try publisher.announce(PublicationDescriptor(publication: name, export: "files-\(name)", databaseRevision: "rows-\(name)", contents: files))
    }

    /// Commits the rows of a publication. With `broken`, one passage names a person who does not exist.
    public func commitRows(_ name: String, broken: Bool = false) async throws {
        try await database.commit(release: "rows-\(name)") {
            $0.text = "\($0.edition) \(name) \($0.passage)"
            if $0.id == "en/lamp" { $0.person = broken ? "nobody" : nil }
        }
    }

    /// Announces first and commits second, so the last step is the one that readers are notified of.
    public func publish(_ name: String, broken: Bool = false) async throws {
        try announce(name)
        try await commitRows(name, broken: broken)
    }

    /// Writes rows and label with raw SQL. The model store does not see this, as with a write by another process.
    public func writeOutsideTheStore(_ name: String) async throws {
        try await database.store.database.write { (tx) throws(SQLiteError) in
            try tx.execute("UPDATE passage SET body = edition_code || ' \(name) ' || passage_id")
            try tx.execute("UPDATE release SET label = 'rows-\(name)'")
        }
    }
}
