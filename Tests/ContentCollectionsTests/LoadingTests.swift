import ContentCollections
import Foundation
import JSON
import Testing

@Suite("Loading")
struct LoadingTests {
    func authorsAndSite() -> ContentConfiguration {
        ContentConfiguration(collections: [
            .records("authors", sources: [.directory("authors", matching: "*.json")],
                     schema: "schemas/author.schema.json", id: .field("/slug")),
            .document("site", sources: [.file("site.json")], schema: "schemas/any.schema.json"),
        ])
    }

    func authorsContent() throws -> TempContent {
        try TempContent([
            "schemas/author.schema.json": authorSchema,
            "schemas/any.schema.json": anySchema,
            "authors/grace.json": #"{"slug":"grace","name":"Grace Hopper","born":1906}"#,
            "authors/ada.json": #"{"slug":"ada","name":"Ada Lovelace","born":1815}"#,
            "site.json": #"{"title":"Example","ratio":12345678901234567890.10,"tagline":null}"#,
        ])
    }

    @Test("records and document load in deterministic order with exact values")
    func loadsRecordsAndDocument() async throws {
        let content = try authorsContent()
        let snapshot = try await content.load(authorsAndSite())

        #expect(snapshot.collectionNames == ["authors", "site"])
        let authors = try snapshot.records("authors")
        #expect(authors.map(\.id) == ["ada", "grace"])          // UTF-8 path order, not file creation order
        #expect(authors[id: "grace"]?.data == (try json(#"{"slug":"grace","name":"Grace Hopper","born":1906}"#)))
        #expect(authors[0].location == ContentLocation(file: "authors/ada.json", line: 1))

        let site = try snapshot.document("site")
        #expect(site.id == nil)
        guard case .value(.number(let ratio)) = try site.value(at: "/ratio") else {
            Issue.record("ratio should be a number"); return
        }
        #expect(ratio.originalLexeme == "12345678901234567890.10")
        #expect(try snapshot.entry("authors", id: "ada")?.location.file == "authors/ada.json")
        #expect(try snapshot.entry("authors", id: "nobody") == nil)
    }

    @Test("missing, null and present are distinct; traversing a scalar is wrongKind")
    func presence() async throws {
        let content = try authorsContent()
        let site = try await content.load(authorsAndSite()).document("site")
        #expect(try site.value(at: "/subtitle") == .absent)
        #expect(try site.value(at: "/tagline") == .null)
        #expect(try site.value(at: "/title") == .value(.string("Example")))
        #expect(try site.value(at: "") == .value(site.data))

        let error = try #require(throws: ContentError.self) { try site.value(at: "/title/x") }
        #expect(error.code == .wrongKind)
        let nullError = try #require(throws: ContentError.self) { try site.value(at: "/tagline/x") }
        #expect(nullError.code == .wrongKind)
        let pointerError = try #require(throws: ContentError.self) { try site.value(at: "title") }
        #expect(pointerError.code == .invalidPointer)
    }

    @Test("array indices in pointers must be canonical")
    func arrayPointers() async throws {
        let content = try TempContent([
            "schema.json": anySchema,
            "list.json": #"{"tags":["a","b"]}"#,
        ])
        let entry = try await content.load(ContentConfiguration(collections: [
            .document("list", sources: [.file("list.json")], schema: "schema.json"),
        ])).document("list")
        #expect(try entry.value(at: "/tags/1") == .value(.string("b")))
        #expect(try entry.value(at: "/tags/2") == .absent)
        #expect(throws: ContentError.self) { try entry.value(at: "/tags/01") }
        #expect(throws: ContentError.self) { try entry.value(at: "/tags/-") }
    }

    @Test("identical inputs give identical generations, independent of the root location")
    func generationIsStable() async throws {
        let a = try authorsContent(), b = try authorsContent()
        let first = try await a.load(authorsAndSite())
        let second = try await b.load(authorsAndSite())
        #expect(first.generation == second.generation)
        #expect(first.generation.hex.count == 64)

        try b.write("authors/ada.json", #"{"slug":"ada","name":"Ada King","born":1815}"#)
        let changed = try await b.load(authorsAndSite())
        #expect(changed.generation != first.generation)
    }

    @Test("ID strategies: file stem, relative path, field with integer")
    func idStrategies() async throws {
        let content = try TempContent([
            "schema.json": objectSchema,
            "posts/2026/hello.world.json": #"{"n":1}"#,
            "posts/2025/intro.json": #"{"n":2}"#,
            "items.json": #"[{"sku":7},{"sku":"x-1"}]"#,
        ])
        let snapshot = try await content.load(ContentConfiguration(collections: [
            .records("stems", sources: [.directory("posts", matching: "**/*.json")], schema: "schema.json", id: .fileStem),
            .records("paths", sources: [.directory("posts", matching: "**/*.json")], schema: "schema.json", id: .relativePathWithoutExtension),
            .records("items", sources: [.file("items.json")], format: .json(layout: .array), schema: "schema.json", id: .field("/sku")),
        ]))
        #expect(try snapshot.records("stems").map(\.id) == ["intro", "hello.world"])
        #expect(try snapshot.records("paths").map(\.id) == ["2025/intro", "2026/hello.world"])
        let items = try snapshot.records("items")
        #expect(items.map(\.id) == ["7", "x-1"])
        #expect(items[1].location == ContentLocation(file: "items.json", line: 1, index: 1))
    }

    @Test("globs: ** recurses, hidden files are skipped unless named, order is UTF-8 byte order")
    func globs() async throws {
        let content = try TempContent([
            "schema.json": objectSchema,
            "d/b.json": "{}", "d/C.json": "{}", "d/a/x.json": "{}", "d/.hidden.json": "{}",
            "d/.git/y.json": "{}", "d/notes.txt": "x",
        ])
        let snapshot = try await content.load(ContentConfiguration(collections: [
            .records("flat", sources: [.directory("d", matching: "*.json")], schema: "schema.json", id: .relativePathWithoutExtension),
            .records("deep", sources: [.directory("d", matching: "**/*.json")], schema: "schema.json", id: .relativePathWithoutExtension),
            .records("hidden", sources: [.directory("d", matching: ".*.json")], schema: "schema.json", id: .relativePathWithoutExtension),
        ]))
        #expect(try snapshot.records("flat").map(\.id) == ["C", "b"])
        #expect(try snapshot.records("deep").map(\.id) == ["C", "a/x", "b"])
        #expect(try snapshot.records("hidden").map(\.id) == [".hidden"])
    }

    @Test("inline sources and optional sources")
    func inlineAndOptional() async throws {
        let content = try TempContent(["schema.json": objectSchema])
        let snapshot = try await content.load(ContentConfiguration(collections: [
            .records("notes", sources: [
                .inline(name: "first.json", bytes: Array(#"{"text":"hi"}"#.utf8)),
                .file("missing.json", optional: true),
                .directory("nothing-here", matching: "*.json", optional: true),
            ], schema: "schema.json", id: .fileStem),
        ]))
        let notes = try snapshot.records("notes")
        #expect(notes.map(\.id) == ["first"])
        #expect(notes[0].location.file == "first.json")
    }

    @Test("a cancelled load throws CancellationError and produces nothing")
    func cancellation() async throws {
        let content = try authorsContent()
        let configuration = authorsAndSite()
        let root = content.url
        let task = Task {
            while !Task.isCancelled { await Task.yield() }
            return try await ContentLoader(root: root, configuration: configuration).load()
        }
        task.cancel()
        await #expect(throws: CancellationError.self) { try await task.value }
    }
}
