// Compiled only with the `Liquid` package trait (on by default); see ADR 0021.
#if Liquid
import ContentCollections
import ContentCollectionsLiquid
import Foundation
import JSON
import Liquid
import Testing

/// Writes a content tree to a fresh temporary directory and loads it.
func load(_ files: [String: String], _ configuration: ContentConfiguration) async throws -> ContentSnapshot {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent("scc-liquid-\(UUID().uuidString)")
    defer { try? FileManager.default.removeItem(at: root) }
    for (path, text) in files {
        let file = root.appendingPathComponent(path)
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(text.utf8).write(to: file)
    }
    return try await ContentLoader(root: root, configuration: configuration).load()
}

let anySchema = #"{"$schema":"https://json-schema.org/draft/2020-12/schema"}"#

let blogFiles = [
    "schema.json": anySchema,
    "authors/ada.json": #"{"slug":"ada","name":"Ada"}"#,
    "authors/grace.json": #"{"slug":"grace","name":"Grace"}"#,
    "tags.json": #"[{"slug":"swift","label":"Swift"},{"slug":"web","label":"Web"}]"#,
    "posts/a.json": #"{"title":"Alpha","author":"ada","date":"2026-01-05","tags":["swift","web"],"rating":9.5,"editor":null}"#,
    "posts/b.json": #"{"title":"Beta","author":"grace","date":"2026-03-01","tags":["web"],"rating":10}"#,
    "site.json": #"{"title":"My <Site>","visits":12}"#,
]

let blogConfiguration = ContentConfiguration(collections: [
    .records("posts", sources: [.directory("posts")], schema: "schema.json", id: .fileStem,
             references: ["/author": "authors", "/tags/*": "tags"]),
    .records("authors", sources: [.directory("authors")], schema: "schema.json", id: .field("/slug")),
    .records("tags", sources: [.file("tags.json")], format: .json(layout: .array), schema: "schema.json", id: .field("/slug")),
    .document("site", sources: [.file("site.json")], schema: "schema.json"),
], views: [
    .init("recent", from: "posts", sort: [.descending("/date")], limit: 1),
    .init("byTag", from: "posts", groupBy: "/tags/*"),
])

func render(_ template: String, _ liquid: ContentLiquid) async throws -> String {
    try await liquid.engine().render(template: template, context: liquid.context)
}

@Suite("Liquid projection")
struct ContentLiquidTests {
    @Test("collections, documents, views and lookup filters render through plain Liquid")
    func rendering() async throws {
        let liquid = try ContentLiquid(snapshot: try await load(blogFiles, blogConfiguration))
        let posts = try await render("""
        {% for post in collections.posts %}{{ post.id }}:{{ post.title }} by {{ post.author | content_ref: "authors" | map: "name" }} \
        [{% assign tags = post.tags | content_refs: "tags" %}{% for t in tags %}{{ t.label }}{% unless forloop.last %},{% endunless %}{% endfor %}] \
        ({{ post.source }}) {% endfor %}
        """, liquid)
        #expect(posts == "a:Alpha by Ada [Swift,Web] (posts/a.json) b:Beta by Grace [Web] (posts/b.json) ")

        #expect(try await render("{{ collections.site.title | escape }} {{ collections.site.visits | plus: 1 }}", liquid) == "My &lt;Site&gt; 13")
        #expect(try await render("{% for p in views.recent %}{{ p.title }}{% endfor %}", liquid) == "Beta")
        #expect(try await render("{% for g in views.byTag %}{{ g.key }}={{ g.entries | map: 'id' | join: '+' }};{% endfor %}", liquid)
                == "swift=a;web=a+b;")
    }

    @Test("null stays null, missing stays missing, numbers keep their kind")
    func values() async throws {
        let liquid = try ContentLiquid(snapshot: try await load(blogFiles, blogConfiguration))
        let a = try #require(liquid.entry("posts", id: "a"))
        guard case .object(let object) = a else { Issue.record("expected object"); return }
        #expect(object["editor"] == .null)
        #expect(object["subtitle"] == nil)
        #expect(object["rating"] == .number(9.5))
        #expect(liquid.entry("posts", id: "b").flatMap { if case .object(let o) = $0 { o["rating"] } else { nil } } == LiquidValue.integer(10))
        #expect(try await render("{% if collections.posts[0].editor == nil %}none{% endif %}", liquid) == "none")
    }

    @Test("number policy: round-tripping decimals pass, others fail under lossless or become exact text")
    func numbers() async throws {
        let files = ["schema.json": anySchema, "n.json": #"{"tenth":0.1,"big":12345678901234567890.25,"huge":1e400}"#]
        let configuration = ContentConfiguration(collections: [.document("n", sources: [.file("n.json")], schema: "schema.json")])
        let snapshot = try await load(files, configuration)

        let error = try #require(throws: ContentLiquidError.self) { try ContentLiquid(snapshot: snapshot) }
        #expect(error.pointer == "/big")
        #expect(error.location?.file == "n.json")

        let liquid = try ContentLiquid(snapshot: snapshot, options: .init(numbers: .string))
        #expect(try await render("{{ collections.n.tenth }}|{{ collections.n.big }}|{{ collections.n.huge }}", liquid)
                == "0.1|12345678901234567890.25|1e400")
    }

    @Test("reserved field names collide in flat projection; nested projection avoids it")
    func projection() async throws {
        let files = ["schema.json": anySchema, "items/x.json": #"{"id":"own","content":"text"}"#, "doc.json": "[1,2]"]
        let configuration = ContentConfiguration(collections: [
            .records("items", sources: [.directory("items")], schema: "schema.json", id: .fileStem),
            .document("doc", sources: [.file("doc.json")], schema: "schema.json"),
        ])
        let snapshot = try await load(files, configuration)
        let collision = try #require(throws: ContentLiquidError.self) {
            try ContentLiquid(snapshot: snapshot, options: .init(projections: ["doc": .nested]))
        }
        #expect(collision.pointer == "/id")
        let nonObject = try #require(throws: ContentLiquidError.self) {
            try ContentLiquid(snapshot: snapshot, options: .init(projections: ["items": .nested]))
        }
        #expect(nonObject.collection == "doc")

        let liquid = try ContentLiquid(snapshot: snapshot, options: .init(projection: .nested))
        #expect(try await render("{{ collections.items[0].id }}/{{ collections.items[0].data.id }}/{{ collections.doc.data | join: ',' }}", liquid)
                == "x/own/1,2")
    }

    @Test("lookup filters fail loudly on unknown IDs or collections and pass null through")
    func filterFailures() async throws {
        let liquid = try ContentLiquid(snapshot: try await load(blogFiles, blogConfiguration))
        #expect(try await render("[{{ nil | content_ref: 'authors' }}][{{ nil | content_refs: 'tags' | size }}]", liquid) == "[][0]")
        await #expect(throws: (any Error).self) { try await render("{{ 'linus' | content_ref: 'authors' }}", liquid) }
        await #expect(throws: (any Error).self) { try await render("{{ 'ada' | content_ref: 'people' }}", liquid) }
        await #expect(throws: (any Error).self) { try await render("{{ 'ada' | content_ref }}", liquid) }
    }

    @Test("lookup filters declare the looked-up entry as the origin of their result")
    func lookupOrigins() async throws {
        let liquid = try ContentLiquid(snapshot: try await load(blogFiles, blogConfiguration))
        let engine = try liquid.engine()
        let template = try engine.compile("""
        {% for post in collections.posts %}{% assign author = post.author | content_ref: "authors" %}{{ author.name }}|\
        {% assign tags = post.tags | content_refs: "tags" %}{% for t in tags %}{{ t.label }}{% endfor %};{% endfor %}
        """)
        let report = try await engine.renderReport(template, context: liquid.context, options: .init(recordOrigins: LiquidOriginRecording()))
        #expect(report.output == "Ada|SwiftWeb;Grace|Web;")
        let values = try #require(report.origins).segments.compactMap { segment -> String? in
            guard case .value(let path) = segment.inputs else { return nil }
            return path.description
        }
        // Authors are ordered by file name (ada, grace), tags by their place in tags.json (swift, web).
        #expect(values == ["collections.authors[0].name", "collections.tags[0].label", "collections.tags[1].label",
                           "collections.authors[1].name", "collections.tags[1].label"])
    }
}
#endif
