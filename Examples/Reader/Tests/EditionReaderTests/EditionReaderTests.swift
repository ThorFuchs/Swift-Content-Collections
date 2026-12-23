import ContentCollections
import DirectoryCapture
import EditionFixture
import EditionReader
import EditionRecords
import Foundation
import SQLiteContent
import Testing

let package = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
let project = package.appendingPathComponent("project")

/// The hand-written result, decoded with Foundation.
struct Expected: Decodable, Equatable {
    let id: String, text: String, source: String, personName: String?, personSource: String?

    static func all() throws -> [String: [Expected]] {
        try JSONDecoder().decode([String: [Expected]].self, from: Data(contentsOf: package.appendingPathComponent("expected-reading.json")))
    }
}

extension Expected {
    init(_ passage: Passage) {
        self.init(id: passage.id, text: passage.text, source: passage.source,
                  personName: passage.person?.name, personSource: passage.person?.source)
    }
}

/// A database in a directory that is removed when the test ends.
final class Library: Sendable {
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent("edition-reader-\(UUID().uuidString)")
    let producer: EditionDatabase
    let store: ContentStore
    let capture: ContentCapture
    var path: String { directory.appendingPathComponent("editions.sqlite").path }

    init(limits: CaptureLimits = CaptureLimits(timeout: .seconds(300))) async throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        producer = try await EditionDatabase.open(path: directory.appendingPathComponent("editions.sqlite").path)
        store = ContentStore(files: try ContentMemoryFileTree([:]))
        capture = try EditionRecords.capture(project: try ContentMemoryFileTree.capture(project), limits: limits)
        try await producer.commit(release: "R1", try EditionDatabase.rows(of: project))
    }

    deinit { try? FileManager.default.removeItem(at: directory) }

    func files() async throws -> ContentMemoryFileTree { try await capture.capture(contentsOf: path, mode: .live).files }
    func refresh() async throws -> EditionReader { try EditionReader(try await store.reload(files: try await files())) }

    /// Commits a release that must be refused as a whole, and returns why.
    func rejected(_ changes: [EditionDatabase.Change]) async throws -> [ContentError] {
        let before = await store.current
        try await producer.commit(release: "bad", changes)
        var errors: [ContentError] = []
        do { _ = try await refresh(); Issue.record("the release was accepted") }
        catch let failure as ContentLoadFailure { errors = failure.errors }
        #expect(await store.current === before)
        return errors
    }
}

func reading(_ reader: EditionReader) throws -> [String: [Expected]] {
    try Dictionary(uniqueKeysWithValues: reader.editions.map { ($0, try reader.passages(in: $0).map(Expected.init)) })
}

let base = "https://example.org/harrow-quay"

@Suite struct EditionReaderTests {
    @Test("files and rows both give the hand-written reading")
    func filesAndRows() async throws {
        let library = try await Library(), expected = try Expected.all()
        let files = try EditionReader(try await ContentStore(files: try ContentMemoryFileTree.capture(project)).reload())
        let rows = try await library.refresh()
        await library.producer.close()
        // From here on, no connection is open.
        for reader in [files, rows] {
            #expect(try reading(reader) == expected)
            for (edition, passages) in expected {
                for passage in passages { #expect(try reader.passage(passage.id, in: edition).map(Expected.init) == passage) }
            }
        }
        // The files are formatted differently, so their generation is another one although the content is equal.
        #expect(files.snapshot.generation != rows.snapshot.generation)
    }

    @Test("the same bytes on disk have the same generation as the captured rows")
    func sameInputsSameGeneration() async throws {
        let library = try await Library(), files = try await library.files()
        let copy = library.directory.appendingPathComponent("copy")
        for path in EditionRecords.hostFiles + ["people.json", "editions/en.json", "editions/de.json"] {
            let url = copy.appendingPathComponent(path)
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data(try files.readFile(at: path.split(separator: "/").map(String.init), maximum: .max)).write(to: url)
        }
        let rows = try await library.refresh()
        #expect(try await ContentStore(root: copy).reload().generation == rows.snapshot.generation)
        await library.producer.close()
    }

    @Test("one logical passage has another text, address and position in each edition")
    func onePassageTwoEditions() async throws {
        let library = try await Library(), reader = try await library.refresh()
        await library.producer.close()
        let en = try #require(try reader.passage("lamp", in: "en")), de = try #require(try reader.passage("lamp", in: "de"))
        #expect(en.id == de.id && en.text != de.text && en.person == de.person)
        #expect(en.source == base + "/en/#lamp" && de.source == base + "/de/#lamp")
        #expect(en.position == 20 && de.position == 1)
        #expect(throws: ReaderError.ambiguousPassage(id: "lamp", editions: ["en", "de"])) { try reader.passage("lamp") }
        #expect(throws: ReaderError.unknownEdition("fr")) { try reader.passage("lamp", in: "fr") }
        #expect(try reader.passage("missing", in: "en") == nil && reader.passage("missing") == nil)
    }

    @Test("moving a passage changes the order and not its identity")
    func orderIsNotIdentity() async throws {
        let library = try await Library(), before = try await library.refresh()
        try await library.producer.commit(release: "R2", [
            .init("UPDATE passage SET ordinal = 5 WHERE edition_code = 'en' AND passage_id = 'answer'")])
        let after = try await library.refresh()
        await library.producer.close()
        #expect(try before.passages(in: "en").map(\.id) == ["tide", "lamp", "door", "answer"])
        #expect(try after.passages(in: "en").map(\.id) == ["answer", "tide", "lamp", "door"])
        #expect(try after.passages(in: "de") == before.passages(in: "de"))
        #expect(try after.passage("answer", in: "en")?.text == before.passage("answer", in: "en")?.text)
    }

    @Test("a missing person rejects R2, R3 recovers, and R1 stays readable")
    func rejectAndRecover() async throws {
        let library = try await Library(), first = try await library.refresh(), reading1 = try reading(first)
        let errors = try await library.rejected([.init("DELETE FROM person WHERE person_id = 'tomas'")])
        #expect(errors.map(\.code) == [.danglingReference, .danglingReference])
        #expect(errors.map { $0.location?.file } == ["editions/en.json", "editions/de.json"])
        #expect(errors.allSatisfy { $0.pointer == "/person" && $0.location?.index == 3 && $0.message.contains("tomas") })
        try await library.producer.commit(release: "R3", [.person("tomas", "Tomás R.", source: base + "/people/#tomas")])
        let third = try await library.refresh()
        await library.producer.close()
        #expect(try third.passage("answer", in: "de")?.person?.name == "Tomás R.")
        #expect(try reading(first) == reading1)
        #expect(try reading1 == Expected.all())
    }

    @Test("the same ID twice in one edition is refused with both places")
    func duplicateID() async throws {
        let library = try await Library()
        _ = try await library.refresh()
        let errors = try await library.rejected([.passage("en", "lamp", at: 50, "Another lamp.", source: base + "/en/#lamp")])
        await library.producer.close()
        let error = try #require(errors.first)
        #expect(errors.count == 1 && error.code == .duplicateID && error.collection == "passages-en")
        #expect(error.location?.file == "editions/en.json" && error.location?.index == 4 && error.message.contains("lamp"))
    }

    /// Without the edition, the ID of a passage does not identify a text. One collection for both editions is refused.
    @Test("editions merged into one collection have ambiguous IDs")
    func mergedEditions() async throws {
        let configuration = ContentConfiguration(collections: [
            .records("people", sources: [.file("people.json")], format: .json(layout: .array),
                     schema: "schemas/person.schema.json", id: .field("/id")),
            .records("passages", sources: [.file("editions/en.json"), .file("editions/de.json")], format: .json(layout: .array),
                     schema: "any.schema.json", id: .field("/id")),
        ])
        let any = #"{"$schema":"https://json-schema.org/draft/2020-12/schema","type":"object"}"#
        var files = ["any.schema.json": Array(any.utf8)]
        for path in ["people.json", "schemas/person.schema.json", "editions/en.json", "editions/de.json"] {
            files[path] = Array(try Data(contentsOf: project.appendingPathComponent(path)))
        }
        do {
            _ = try await ContentLoader(files: try ContentMemoryFileTree(files), configuration: configuration).load()
            Issue.record("merged editions were accepted")
        } catch let failure as ContentLoadFailure {
            #expect(failure.errors.map(\.code) == Array(repeating: .duplicateID, count: 4))
        }
    }

    @Test("a passage of the wrong edition is refused, by its edition and by its address")
    func wrongEdition() async throws {
        let library = try await Library()
        _ = try await library.refresh()
        // The row says English, but its address belongs to the German edition.
        let address = try await library.rejected([
            .init("UPDATE passage SET canonical_url = '\(base)/de/#door' WHERE edition_code = 'en' AND passage_id = 'door'")])
        #expect(address.map(\.code) == [.schemaViolation])
        #expect(address.first?.pointer == "/source" && address.first?.location?.file == "editions/en.json")
        try await library.producer.commit(release: "R3", [
            .init("UPDATE passage SET canonical_url = '\(base)/en/#door' WHERE edition_code = 'en' AND passage_id = 'door'")])
        let current = try await library.refresh()

        // The host reads the wrong edition into a file: every row says so.
        var wrong = library.capture
        let german = EditionRecords.passages(in: "de")
        wrong.queries[1] = RecordQuery("passages-en", file: "editions/en.json", sql: german.sql, bindings: german.bindings,
                                       columns: german.columns, tables: german.tables)
        let files = try await wrong.capture(contentsOf: library.path, mode: .live).files
        do {
            _ = try await library.store.reload(files: files)
            Issue.record("the wrong edition was accepted")
        } catch let failure as ContentLoadFailure {
            #expect(failure.errors.contains { $0.pointer == "/edition" && $0.code == .schemaViolation && $0.collection == "passages-en" })
        }
        #expect(await library.store.current === current.snapshot)
        await library.producer.close()
    }

    @Test("the capture is bounded and reads only the declared tables")
    func bounds() async throws {
        let library = try await Library(limits: CaptureLimits(maxRecords: 9, timeout: .seconds(300)))
        #expect(library.capture.tables == ["release", "person", "passage"])
        await #expect { _ = try await library.files() } throws: { ($0 as? ContentError)?.code == .limitExceeded }
        await library.producer.close()
    }
}
