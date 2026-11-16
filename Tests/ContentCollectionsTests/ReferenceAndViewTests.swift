import ContentCollections
import Foundation
import JSON
import Testing

let postSchema = #"""
{
  "$schema": "https://json-schema.org/draft/2020-12/schema",
  "type": "object",
  "required": ["title", "author", "draft"],
  "properties": {
    "title": { "type": "string" },
    "author": { "type": "string" },
    "date": { "type": "string" },
    "rating": { "type": "number" },
    "draft": { "type": "boolean" },
    "tags": { "type": "array", "items": { "type": "string" } },
    "editor": { "type": ["string", "null"] }
  }
}
"""#

let tagSchema = #"{"$schema":"https://json-schema.org/draft/2020-12/schema","type":"object","required":["slug"]}"#

/// A small blog: posts reference authors (required) and tags (array); an optional nullable editor.
func blogContent(extraPosts: [String: String] = [:]) throws -> TempContent {
    var files: [String: String] = [
        "schemas/post.schema.json": postSchema,
        "schemas/author.schema.json": authorSchema,
        "schemas/tag.schema.json": tagSchema,
        "authors/ada.json": #"{"slug":"ada","name":"Ada"}"#,
        "authors/grace.json": #"{"slug":"grace","name":"Grace"}"#,
        "tags/swift.json": #"{"slug":"swift"}"#,
        "tags/content.json": #"{"slug":"content"}"#,
        "posts/a.json": #"{"title":"Alpha","author":"ada","date":"2026-01-05","rating":9.5,"tags":["swift","content"]}"#,
        "posts/b.json": #"{"title":"Beta","author":"grace","date":"2026-03-01","rating":10,"tags":["swift"],"editor":null}"#,
        "posts/c.json": #"{"title":"Gamma","author":"ada","date":"2026-02-10","rating":9.50,"draft":true}"#,
        "posts/d.json": #"{"title":"Delta","author":"grace","rating":2,"tags":[],"editor":"ada"}"#,
    ]
    for (path, text) in extraPosts { files[path] = text }
    return try TempContent(files)
}

func blogConfiguration(views: [ContentViewDefinition] = [], references: ContentReferences? = nil) -> ContentConfiguration {
    ContentConfiguration(collections: [
        .records("posts", sources: [.directory("posts", matching: "*.json")], schema: "schemas/post.schema.json",
                 id: .fileStem, defaults: object(["draft": false]),
                 references: references ?? [ContentReference("/author", to: "authors"),
                                            ContentReference("/tags/*", to: "tags"),
                                            ContentReference("/editor", to: "authors", nullable: true)]),
        .records("authors", sources: [.directory("authors", matching: "*.json")], schema: "schemas/author.schema.json", id: .field("/slug")),
        .records("tags", sources: [.directory("tags", matching: "*.json")], schema: "schemas/tag.schema.json", id: .field("/slug")),
    ], views: views)
}

@Suite("Defaults and references")
struct ReferenceTests {
    @Test("defaults fill missing keys before validation and never overwrite present ones")
    func defaults() async throws {
        let snapshot = try await blogContent().load(blogConfiguration())
        let posts = try snapshot.records("posts")
        // "draft" is required by the schema; a.json omits it, so validation passes only because the default applied.
        #expect(try posts[id: "a"]?.value(at: "/draft") == .value(false))
        #expect(try posts[id: "c"]?.value(at: "/draft") == .value(true))
        // Defaults are appended after the author's keys.
        guard case .object(let a)? = posts[id: "a"]?.data else { Issue.record("expected object"); return }
        #expect(a.members.last?.key == "draft")
    }

    @Test("a null value is present, so defaults do not replace it")
    func defaultsKeepNull() async throws {
        let content = try TempContent(["schema.json": anySchema, "items/a.json": #"{"x":null}"#])
        let entry = try await content.load(ContentConfiguration(collections: [
            .records("items", sources: [.directory("items")], schema: "schema.json", defaults: object(["x": 1, "y": 2])),
        ])).records("items")[0]
        #expect(try entry.value(at: "/x") == .null)
        #expect(try entry.value(at: "/y") == .value(2))
    }

    @Test("resolve and resolveAll follow declared references")
    func resolve() async throws {
        let snapshot = try await blogContent().load(blogConfiguration())
        let a = try #require(try snapshot.entry("posts", id: "a"))
        #expect(try snapshot.resolve(a, at: "/author")?.id == "ada")
        #expect(try snapshot.resolve(a, at: "/tags/1")?.id == "content")
        #expect(try snapshot.resolveAll(a, at: "/tags/*").map(\.id) == ["swift", "content"])
        #expect(try snapshot.resolve(a, at: "/editor") == nil)                        // missing
        let b = try #require(try snapshot.entry("posts", id: "b"))
        #expect(try snapshot.resolve(b, at: "/editor") == nil)                        // null, declared nullable
        let d = try #require(try snapshot.entry("posts", id: "d"))
        #expect(try snapshot.resolve(d, at: "/editor")?.id == "ada")
        #expect(try snapshot.resolveAll(d, at: "/tags/*").isEmpty)

        let undeclared = try #require(throws: ContentError.self) { try snapshot.resolve(a, at: "/title") }
        #expect(undeclared.code == .invalidPointer)
        #expect(throws: ContentError.self) { try snapshot.resolveAll(a, at: "/tags") }
    }

    @Test("danglingReference names the entry, pointer and missing ID")
    func dangling() async throws {
        let content = try blogContent(extraPosts: [
            "posts/e.json": #"{"title":"E","author":"linus","tags":["swift","rust"]}"#,
        ])
        let failure = try #require(await content.failure(blogConfiguration()))
        #expect(failure.codes == [.danglingReference, .danglingReference])
        #expect(failure.errors[0].pointer == "/author")
        #expect(failure.errors[0].location?.file == "posts/e.json")
        #expect(failure.errors[0].message.contains("'linus'"))
        #expect(failure.errors[1].pointer == "/tags/1")
    }

    @Test("references of valid entries are checked even when another entry of the collection failed; errors sort by file")
    func referencesNextToOtherErrors() async throws {
        let content = try blogContent(extraPosts: [
            "posts/0-broken.json": #"{"title":"No author"}"#,                         // schema violation
            "posts/z.json": #"{"title":"Z","author":"linus","date":"2026-01-01"}"#,   // dangling reference
        ])
        let failure = try #require(await content.failure(blogConfiguration()))
        #expect(failure.errors.map { "\($0.code.rawValue) \($0.location?.file ?? "")" } == [
            "schemaViolation posts/0-broken.json",
            "danglingReference posts/z.json",
        ])
    }

    @Test("invalidReference: null where not nullable, wrong value kind, wrong container kind")
    func invalid() async throws {
        let content = try TempContent([
            "schema.json": objectSchema,
            "people/p.json": #"{"id":"p"}"#,
            "items/1.json": #"{"owner":null}"#,
            "items/2.json": #"{"owner":true}"#,
            "items/3.json": #"{"owners":"p"}"#,
            "items/4.json": #"{"owner":7,"owners":["p",null]}"#,
        ])
        let failure = try #require(await content.failure(ContentConfiguration(collections: [
            .records("items", sources: [.directory("items")], schema: "schema.json",
                     references: ["/owner": "people", "/owners/*": "people"]),
            .records("people", sources: [.directory("people")], schema: "schema.json", id: .field("/id")),
        ])))
        #expect(failure.errors.map { "\($0.code.rawValue) \($0.location?.file ?? "") \($0.pointer ?? "")" } == [
            "invalidReference items/1.json /owner",
            "invalidReference items/2.json /owner",
            "invalidReference items/3.json /owners",
            "danglingReference items/4.json /owner",
            "invalidReference items/4.json /owners/1",
        ])
    }

    @Test("configuration: references to unknown, document or ID-less collections, and document defaults")
    func configuration() async throws {
        let content = try TempContent(["schema.json": anySchema, "doc.json": "{}", "items/a.json": "{}"])
        let failure = try #require(await content.failure(ContentConfiguration(collections: [
            .records("items", sources: [.directory("items")], schema: "schema.json",
                     references: ["/a": "nope", "/b": "doc", "/c": "items"]),
            .init(name: "doc", mode: .document, sources: [.file("doc.json")], format: .json, schema: "schema.json",
                  id: .none, defaults: object(["x": 1])),
        ])))
        #expect(failure.codes == [.configuration, .configuration, .configuration, .configuration])
        let nonObject = try #require(await content.failure(ContentConfiguration(collections: [
            .records("items", sources: [.directory("items")], schema: "schema.json", defaults: [1]),
        ])))
        #expect(nonObject.codes == [.configuration])
    }
}

@Suite("Views")
struct ViewTests {
    @Test("filter, sort, limit: recent published posts")
    func recentPosts() async throws {
        let snapshot = try await blogContent().load(blogConfiguration(views: [
            .init("recent", from: "posts", filter: .equals("/draft", false, ifMissing: .exclude),
                  sort: [.descending("/date")], limit: 2),
            .init("all", from: "posts"),
        ]))
        let recent = try snapshot.view("recent")
        // d has no date: missing sorts last; c is a draft.
        #expect(recent.entries.map(\.id) == ["b", "a"])
        #expect(recent.groups == nil)
        #expect(try snapshot.view("all").entries.map(\.id) == ["a", "b", "c", "d"])
        #expect(snapshot.viewNames == ["recent", "all"])
        let unknown = try #require(throws: ContentError.self) { try snapshot.view("nope") }
        #expect(unknown.code == .unknownView)
    }

    @Test("numbers sort exactly; ties keep collection order; missing placement is explicit")
    func numericSort() async throws {
        let snapshot = try await blogContent().load(blogConfiguration(views: [
            .init("byRating", from: "posts", sort: [.descending("/rating")]),
            .init("byEditor", from: "posts", filter: .not(.equals("/editor", nil, ifMissing: .exclude)),
                  sort: [.ascending("/editor", missing: .first)]),
            .init("paged", from: "posts", sort: [.ascending("/rating")], offset: 1, limit: 2),
        ]))
        // 10 > 9.5 == 9.50 > 2; a and c tie and keep collection order.
        #expect(try snapshot.view("byRating").entries.map(\.id) == ["b", "a", "c", "d"])
        #expect(try snapshot.view("byEditor").entries.map(\.id) == ["a", "c", "d"])
        #expect(try snapshot.view("paged").entries.map(\.id) == ["a", "c"])
    }

    @Test("exact decimal ordering across signs, exponents and spellings")
    func exactDecimals() async throws {
        let values = ["-2", "1e2", "0.000001", "99.9999999999999999999", "0", "-0.5", "100.0000000000000000001", "1E-7"]
        var files = ["schema.json": anySchema]
        for (index, value) in values.enumerated() { files["items/\(index).json"] = #"{"v":\#(value)}"# }
        let snapshot = try await TempContent(files).load(ContentConfiguration(collections: [
            .records("items", sources: [.directory("items")], schema: "schema.json", id: .fileStem),
        ], views: [.init("sorted", from: "items", sort: [.ascending("/v")])]))
        let order = try snapshot.view("sorted").entries.compactMap(\.id).compactMap { Int($0) }.map { values[$0] }
        #expect(order == ["-2", "-0.5", "0", "1E-7", "0.000001", "99.9999999999999999999", "1e2", "100.0000000000000000001"])
    }

    @Test("groupBy array elements, by first appearance and by key")
    func grouping() async throws {
        let snapshot = try await blogContent().load(blogConfiguration(views: [
            .init("byTag", from: "posts", groupBy: "/tags/*"),
            .init("byAuthor", from: "posts", sort: [.descending("/rating")], groupBy: "/author", groupOrder: .key),
        ]))
        let byTag = try #require(try snapshot.view("byTag").groups)
        #expect(byTag.map(\.key) == ["swift", "content"])
        #expect(byTag.map { $0.entries.map(\.id) } == [["a", "b"], ["a"]])
        let byAuthor = try #require(try snapshot.view("byAuthor").groups)
        #expect(byAuthor.map(\.key) == ["ada", "grace"])
        #expect(byAuthor.map { $0.entries.map(\.id) } == [["a", "c"], ["b", "d"]])
    }

    @Test("viewEvaluation: mixed kinds, null and non-scalar sort values, null group keys")
    func evaluationErrors() async throws {
        let content = try TempContent([
            "schema.json": anySchema,
            "items/1.json": #"{"k":1,"n":null,"o":{},"g":[null]}"#,
            "items/2.json": #"{"k":"x","n":1,"o":{},"g":["a"]}"#,
        ])
        func failureFor(_ view: ContentViewDefinition) async throws -> ContentError {
            let failure = try #require(await content.failure(ContentConfiguration(collections: [
                .records("items", sources: [.directory("items")], schema: "schema.json"),
            ], views: [view])))
            #expect(failure.codes == [.viewEvaluation])
            return failure.errors[0]
        }
        #expect(try await failureFor(.init("v", from: "items", sort: [.ascending("/k")])).message.contains("mixes"))
        #expect(try await failureFor(.init("v", from: "items", sort: [.ascending("/n")])).message.contains("null"))
        #expect(try await failureFor(.init("v", from: "items", sort: [.ascending("/o")])).message.contains("object"))
        #expect(try await failureFor(.init("v", from: "items", groupBy: "/g/*")).pointer == "/g/0")
        #expect(try await failureFor(.init("v", from: "items", filter: .equals("/k/x", 1, ifMissing: .exclude))).code == .viewEvaluation)
    }

    @Test("configuration: unknown or document source, duplicate names, negative limits, bad pointers")
    func configuration() async throws {
        let content = try TempContent(["schema.json": anySchema, "doc.json": "{}"])
        let failure = try #require(await content.failure(ContentConfiguration(collections: [
            .document("doc", sources: [.file("doc.json")], schema: "schema.json"),
        ], views: [
            .init("a", from: "nope"),
            .init("b", from: "doc"),
            .init("b", from: "doc", offset: -1, limit: -1),
            .init("c", from: "doc", sort: [.ascending("x")]),
        ])))
        #expect(failure.codes.filter { $0 == .configuration }.count == 7)
        #expect(failure.codes.contains(.invalidPointer))
    }
}
