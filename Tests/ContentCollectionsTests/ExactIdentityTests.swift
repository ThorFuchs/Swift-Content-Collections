import ContentCollections
import JSON
import Testing

private let composed = "\u{00E9}"
private let decomposed = "e\u{0301}"
private let exactFiles = [
    "schema.json": #"{"$schema":"https://json-schema.org/draft/2020-12/schema","type":"object"}"#,
    "authors/a.json": #"{"slug":"\u00e9","name":"Composed"}"#,
    "authors/b.json": #"{"slug":"e\u0301","name":"Decomposed"}"#,
]
private func exactAuthors() -> ContentCollectionDefinition {
    .records("authors", sources: [.directory("authors")], schema: "schema.json", id: .field("/slug"))
}

@Suite("Exact content identity")
struct ExactIdentityTests {
    @Test("canonically equivalent IDs coexist, remain independently addressable and survive materialization")
    func distinctIDs() async throws {
        let root = try TempContent(exactFiles)
        let configuration = ContentConfiguration(collections: [exactAuthors()], materializations: [
            .init("prepared", from: "authors", transform: ".", schema: "schema.json", executionLimits: .init())
        ])
        let snapshot = try await root.load(configuration)
        for name in ["authors", "prepared"] {
            let records = try snapshot.records(name)
            #expect(records.count == 2)
            #expect(try records[id: composed]?.value(at: "/name") == .value("Composed"))
            #expect(try records[id: decomposed]?.value(at: "/name") == .value("Decomposed"))
            #expect(try snapshot.entry(name, id: composed)?.location.file == "authors/a.json")
            #expect(try snapshot.entry(name, id: decomposed)?.location.file == "authors/b.json")
        }
    }

    @Test("a reference to a byte-distinct canonical equivalent is dangling")
    func danglingEquivalentID() async throws {
        var files = exactFiles
        files.removeValue(forKey: "authors/b.json")
        files["posts/a.json"] = #"{"author":"e\u0301"}"#
        let root = try TempContent(files)
        let configuration = ContentConfiguration(collections: [
            exactAuthors(), .records("posts", sources: [.directory("posts")], schema: "schema.json", references: ["/author": "authors"])
        ])
        let failure = try #require(await root.failure(configuration))
        #expect(failure.codes.contains(.danglingReference))
    }

    @Test("exact duplicate string IDs and integer-to-string collisions remain duplicate errors")
    func duplicates() async throws {
        for pair in [
            [#"{"slug":"same"}"#, #"{"slug":"same"}"#],
            [#"{"slug":42}"#, #"{"slug":"42"}"#],
        ] {
            let root = try TempContent(["schema.json": exactFiles["schema.json"]!, "authors/a.json": pair[0], "authors/b.json": pair[1]])
            let failure = try #require(await root.failure(ContentConfiguration(collections: [exactAuthors()])))
            #expect(failure.codes.contains(.duplicateID))
        }
    }

    @Test("reference value equality preserves exact property-name identity")
    func exactReferenceEquality() {
        let first = ContentReference("/\u{00E9}", to: "authors")
        let second = ContentReference("/e\u{0301}", to: "authors")
        #expect(first != second)
        #expect(Set([first, second]).count == 2)
    }

    @Test("canonically equivalent reference property names remain separate declarations and selections")
    func exactReferencePatterns() async throws {
        let root = try TempContent([
            "schema.json": exactFiles["schema.json"]!,
            "authors/a.json": #"{"slug":"a","name":"A"}"#,
            "authors/b.json": #"{"slug":"b","name":"B"}"#,
            "posts/p.json": #"{"\u00e9":"a","e\u0301":"b"}"#,
        ])
        let refs = ContentReferences([
            ContentReference("/\u{00E9}", to: "authors"),
            ContentReference("/e\u{0301}", to: "authors"),
        ])
        let snapshot = try await root.load(ContentConfiguration(collections: [
            exactAuthors(), .records("posts", sources: [.directory("posts")], schema: "schema.json", id: .fileStem, references: refs)
        ]))
        let post = try #require(try snapshot.entry("posts", id: "p"))
        #expect(try snapshot.resolve(post, at: "/\u{00E9}")?.value(at: "/name") == .value("A"))
        #expect(try snapshot.resolve(post, at: "/e\u{0301}")?.value(at: "/name") == .value("B"))
        #expect(try snapshot.resolveAll(post, at: "/\u{00E9}").map(\.location.file) == ["authors/a.json"])
        #expect(try snapshot.resolveAll(post, at: "/e\u{0301}").map(\.location.file) == ["authors/b.json"])
    }
}
