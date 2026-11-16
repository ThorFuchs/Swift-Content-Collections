import ContentCollections
import ContentCollectionsMarkdown
import ContentCollectionsYAML
import Foundation
import JSON
import Testing

final class Content {
    let url = FileManager.default.temporaryDirectory.appendingPathComponent("scc-yaml-\(UUID().uuidString)")
    init(_ files: [String: String]) throws {
        for (path, text) in files {
            let file = url.appendingPathComponent(path)
            try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data(text.utf8).write(to: file)
        }
    }
    deinit { try? FileManager.default.removeItem(at: url) }
    func load(_ configuration: ContentConfiguration) async throws -> ContentSnapshot {
        try await ContentLoader(root: url, configuration: configuration).load()
    }
    func failure(_ configuration: ContentConfiguration) async throws -> ContentLoadFailure {
        do { _ = try await load(configuration) } catch let failure as ContentLoadFailure { return failure }
        Issue.record("expected the load to fail")
        throw CancellationError()
    }
}

let objectSchema = #"{"$schema":"https://json-schema.org/draft/2020-12/schema","type":"object"}"#
let anySchema = #"{"$schema":"https://json-schema.org/draft/2020-12/schema"}"#
let authorSchema = #"""
{"$schema":"https://json-schema.org/draft/2020-12/schema","type":"object","required":["slug","name"],
 "properties":{"slug":{"type":"string"},"name":{"type":"string"},"born":{"type":"integer"}}}
"""#

@Suite("YAML format")
struct YAMLFormatTests {
    @Test("YAML records map to exact JSON: core schema scalars, exact numbers, timestamps as strings, anchors expanded")
    func records() async throws {
        let content = try Content([
            "schema.json": authorSchema,
            "authors/ada.yaml": """
            # comment
            slug: ada
            name: Ada Lovelace
            born: 1815
            ratio: 1.50
            joined: 2026-01-05
            site: ~
            tags: &t [math, engines]
            again: *t
            """,
        ])
        let ada = try await content.load(ContentConfiguration(collections: [
            .records("authors", sources: [.directory("authors", matching: "*.yaml")], format: .yaml, schema: "schema.json", id: .field("/slug")),
        ])).records("authors")[0]
        #expect(ada.id == "ada")
        #expect(try ada.value(at: "/born") == .value(1815))
        guard case .value(.number(let ratio)) = try ada.value(at: "/ratio") else { Issue.record("number"); return }
        #expect(ratio.originalLexeme == "1.50")
        #expect(try ada.value(at: "/joined") == .value("2026-01-05"))
        #expect(try ada.value(at: "/site") == .null)
        #expect(try ada.value(at: "/again") == ada.value(at: "/tags"))
        guard case .object(let object) = ada.data else { Issue.record("object"); return }
        #expect(object.members.map(\.key.string) == ["slug", "name", "born", "ratio", "joined", "site", "tags", "again"])
    }

    @Test("streams give one record per document; array layout and documents work like JSON")
    func layouts() async throws {
        let content = try Content([
            "schema.json": anySchema,
            "people.yaml": "---\nid: a\n---\nid: b\n",
            "list.yaml": "- id: x\n- id: y\n",
            "site.yaml": "title: Site\nnav: [home, blog]\n",
        ])
        let snapshot = try await content.load(ContentConfiguration(collections: [
            .records("stream", sources: [.file("people.yaml")], format: .yaml, schema: "schema.json", id: .field("/id")),
            .records("list", sources: [.file("list.yaml")], format: .yaml(layout: .array), schema: "schema.json", id: .field("/id")),
            .document("site", sources: [.file("site.yaml")], format: .yaml, schema: "schema.json"),
        ]))
        let stream = try snapshot.records("stream")
        #expect(stream.map(\.id) == ["a", "b"])
        #expect(stream[1].location == ContentLocation(file: "people.yaml", index: 1))
        #expect(try snapshot.records("list").map(\.id) == ["x", "y"])
        #expect(try snapshot.document("site").value(at: "/nav/1") == .value("blog"))
    }

    @Test("YAML errors become decode or limitExceeded errors with file and line")
    func errors() async throws {
        let content = try Content([
            "schema.json": anySchema,
            "items/dup.yaml": "a: 1\na: 2\n",
            "items/key.yaml": "1: one\n",
            "items/tag.yaml": "a: !custom x\n",
            "items/inf.yaml": "a: .inf\n",
            "items/deep.yaml": "a: [[[[[1]]]]]\n",
        ])
        let failure = try await content.failure(ContentConfiguration(collections: [
            .records("items", sources: [.directory("items", matching: "*.yaml")], format: .yaml, schema: "schema.json"),
        ], limits: ContentLimits(maxDepth: 4)))
        #expect(failure.errors.map { "\($0.code.rawValue) \($0.location?.file ?? ""):\($0.location?.line ?? 0)" } == [
            "limitExceeded items/deep.yaml:1",
            "decode items/dup.yaml:2",
            "decode items/inf.yaml:1",
            "decode items/key.yaml:1",
            "decode items/tag.yaml:1",
        ])
        #expect(failure.errors.allSatisfy { $0.collection == "items" })

        let document = try await content.failure(ContentConfiguration(collections: [
            .document("doc", sources: [.inline(name: "two.yaml", bytes: Array("a: 1\n---\nb: 2\n".utf8))], format: .yaml, schema: "schema.json"),
        ]))
        #expect(document.errors.map(\.code) == [.decode])
    }

    @Test("Markdown with YAML frontmatter: data, body, and frontmatter errors at the right file line")
    func markdownFrontmatter() async throws {
        let schema = #"{"$schema":"https://json-schema.org/draft/2020-12/schema","type":"object","required":["title","date"]}"#
        let content = try Content([
            "post.schema.json": schema,
            "posts/hello.md": "---\ntitle: Hello\ndate: 2026-11-01\ntags: [swift]\n---\n# Hello\n",
            "posts/broken.md": "---\ntitle: Broken\ntitle: Twice\n---\nBody\n",
        ])
        let configuration = ContentConfiguration(collections: [
            .records("posts", sources: [.directory("posts", matching: "*.md")], format: .markdown(frontmatter: .yaml),
                     schema: "post.schema.json", id: .fileStem),
        ])
        let failure = try await content.failure(configuration)
        #expect(failure.errors.map { "\($0.code.rawValue) \($0.location?.file ?? ""):\($0.location?.line ?? 0)" } == ["decode posts/broken.md:3"])

        try FileManager.default.removeItem(at: content.url.appendingPathComponent("posts/broken.md"))
        let hello = try await content.load(configuration).records("posts")[0]
        #expect(try hello.value(at: "/date") == .value("2026-11-01"))
        #expect(try hello.value(at: "/tags/0") == .value("swift"))
        #expect(hello.body?.html == "<h1>Hello</h1>\n")
    }

    @Test("manifest: yaml format and markdown with a yaml frontmatter decoder")
    func manifest() async throws {
        let registry = ContentFormatRegistry.standard.registeringYAML().registeringMarkdown(frontmatter: ["yaml": .yaml])
        let manifest = #"""
        {"version":1,"collections":{
          "posts":{"mode":"records","sources":[{"directory":"posts","matching":"*.md"}],
                   "format":{"markdown":{"frontmatter":"yaml"}},"schema":"schema.json","id":"fileStem"},
          "people":{"mode":"records","sources":[{"file":"people.yaml"}],
                   "format":{"yaml":{"layout":"array"}},"schema":"schema.json","id":{"field":"/id"}}}}
        """#
        let content = try Content([
            "schema.json": objectSchema,
            "posts/a.md": "---\ntitle: A\n---\nText\n",
            "people.yaml": "- id: p\n",
        ])
        let snapshot = try await content.load(try ContentConfiguration(manifest: Array(manifest.utf8), formats: registry))
        #expect(try snapshot.records("posts")[0].value(at: "/title") == .value("A"))
        #expect(try snapshot.records("people").map(\.id) == ["p"])

        let bad = try #require(throws: ContentLoadFailure.self) {
            try ContentConfiguration(manifest: Array(manifest.replacingOccurrences(of: #""array""#, with: #""lines""#).utf8), formats: registry)
        }
        #expect(bad.errors.map(\.pointer) == ["/collections/people/format"])
    }
}
