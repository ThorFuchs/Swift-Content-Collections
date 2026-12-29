import ContentCollections
import DirectoryCapture
import EditionFixture
import EditionReader
import Foundation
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

/// The project as files in memory. Each reload gets a complete changed copy.
final class Library: Sendable {
    let files: [String: [UInt8]]
    let store: ContentStore

    init() throws {
        files = try Publisher.files(of: project, title: "The Lamp at Harrow Quay")
        store = ContentStore(files: try ContentMemoryFileTree(files))
    }

    func refresh(_ changes: [String: [UInt8]] = [:]) async throws -> EditionReader {
        try EditionReader(try await store.reload(files: try ContentMemoryFileTree(files.merging(changes) { $1 })))
    }

    /// Loads a revision that must be refused as a whole, and returns why.
    func rejected(_ changes: [String: [UInt8]]) async throws -> [ContentError] {
        let before = await store.current
        var errors: [ContentError] = []
        do { _ = try await refresh(changes); Issue.record("the revision was accepted") }
        catch let failure as ContentLoadFailure { errors = failure.errors }
        #expect(await store.current === before)
        return errors
    }
}

/// A changed record file of one edition.
func edition(_ name: String, _ change: (inout [Publisher.Passage]) -> Void) throws -> [String: [UInt8]] {
    ["editions/\(name).json": try Publisher.passages(in: name, of: project, change)]
}

func people(_ tomas: String?) -> [String: [UInt8]] {
    let ilse = #"{"id":"ilse","name":"Ilse Varn","source":"\#(base)/people/#ilse"}"#
    let other = tomas.map { #",{"id":"tomas","name":"\#($0)","source":"\#(base)/people/#tomas"}"# } ?? ""
    return ["people.json": Array("[\(ilse)\(other)]".utf8)]
}

func reading(_ reader: EditionReader) throws -> [String: [Expected]] {
    try Dictionary(uniqueKeysWithValues: reader.editions.map { ($0, try reader.passages(in: $0).map(Expected.init)) })
}

let base = "https://example.org/harrow-quay"

@Suite struct EditionReaderTests {
    @Test("a directory, its captured copy and the files in memory give the hand-written reading")
    func handWrittenReading() async throws {
        let expected = try Expected.all()
        let directory = try EditionReader(try await ContentStore(root: project).reload())
        let copy = try EditionReader(try await ContentStore(files: try ContentMemoryFileTree.capture(project)).reload())
        let memory = try await Library().refresh()
        for reader in [directory, copy, memory] {
            #expect(try reading(reader) == expected)
            for (edition, passages) in expected {
                for passage in passages { #expect(try reader.passage(passage.id, in: edition).map(Expected.init) == passage) }
            }
        }
        // Equal bytes have an equal generation. The files in memory are formatted differently, so theirs is another one.
        #expect(directory.snapshot.generation == copy.snapshot.generation)
        #expect(directory.snapshot.generation != memory.snapshot.generation)
    }

    @Test("one logical passage has another text, address and position in each edition")
    func onePassageTwoEditions() async throws {
        let reader = try await Library().refresh()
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
        let library = try Library(), before = try await library.refresh()
        let after = try await library.refresh(try edition("en") { $0[3].position = 5 })
        #expect(try before.passages(in: "en").map(\.id) == ["tide", "lamp", "door", "answer"])
        #expect(try after.passages(in: "en").map(\.id) == ["answer", "tide", "lamp", "door"])
        #expect(try after.passages(in: "de") == before.passages(in: "de"))
        #expect(try after.passage("answer", in: "en")?.text == before.passage("answer", in: "en")?.text)
    }

    @Test("a missing person rejects R2, R3 recovers, and R1 stays readable")
    func rejectAndRecover() async throws {
        let library = try Library(), first = try await library.refresh(), reading1 = try reading(first)
        let errors = try await library.rejected(people(nil))
        #expect(errors.map(\.code) == [.danglingReference, .danglingReference])
        #expect(errors.map { $0.location?.file } == ["editions/en.json", "editions/de.json"])
        #expect(errors.allSatisfy { $0.pointer == "/person" && $0.location?.index == 3 && $0.message.contains("tomas") })
        let third = try await library.refresh(people("Tomás R."))
        #expect(try third.passage("answer", in: "de")?.person?.name == "Tomás R.")
        #expect(try reading(first) == reading1)
        #expect(try reading1 == Expected.all())
    }

    @Test("the same ID twice in one edition is refused with both places")
    func duplicateID() async throws {
        let library = try Library()
        _ = try await library.refresh()
        let errors = try await library.rejected(try edition("en") {
            $0.append(.init(id: "lamp", edition: "en", position: 50, text: "Another lamp.", source: base + "/en/#lamp"))
        })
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
        let library = try Library(), current = try await library.refresh()
        // The record says English, but its address belongs to the German edition.
        let address = try await library.rejected(try edition("en") { $0[2].source = base + "/de/#door" })
        #expect(address.map(\.code) == [.schemaViolation])
        #expect(address.first?.pointer == "/source" && address.first?.location?.file == "editions/en.json")

        // The whole German file lies at the path of the English one: every record says so.
        let swapped = try await library.rejected(["editions/en.json": try #require(library.files["editions/de.json"])])
        #expect(swapped.contains { $0.pointer == "/edition" && $0.code == .schemaViolation && $0.collection == "passages-en" })
        #expect(await library.store.current === current.snapshot)
    }
}
