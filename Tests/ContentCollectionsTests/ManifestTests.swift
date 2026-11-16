import ContentCollections
import Foundation
import JSON
import Testing

let blogManifest = #"""
{
  "version": 1,
  "collections": {
    "posts": {
      "mode": "records",
      "sources": [{ "directory": "posts", "matching": "*.json" }],
      "format": "json",
      "schema": "schemas/post.schema.json",
      "id": "fileStem",
      "defaults": { "draft": false },
      "references": {
        "/author": "authors",
        "/tags/*": "tags",
        "/editor": { "collection": "authors", "nullable": true }
      }
    },
    "authors": {
      "mode": "records",
      "sources": [{ "directory": "authors", "matching": "*.json" }],
      "schema": "schemas/author.schema.json",
      "id": { "field": "/slug" }
    },
    "tags": {
      "mode": "records",
      "sources": [{ "directory": "tags", "matching": "*.json" }],
      "format": { "json": { "layout": "perFile" } },
      "schema": "schemas/tag.schema.json",
      "id": { "field": "/slug" }
    }
  },
  "views": {
    "recent": {
      "from": "posts",
      "filter": { "equals": { "pointer": "/draft", "value": false, "ifMissing": "exclude" } },
      "sort": [{ "pointer": "/date", "order": "descending" }],
      "limit": 2
    },
    "byTag": { "from": "posts", "groupBy": "/tags/*" }
  },
  "limits": { "maxFileBytes": 1048576 }
}
"""#

@Suite("Manifest")
struct ManifestTests {
    @Test("a manifest decodes to the same configuration as the Swift API")
    func equivalence() async throws {
        let content = try blogContent()
        try content.write("content.json", blogManifest)
        let fromManifest = try ContentConfiguration.manifest(root: content.url)
        #expect(fromManifest.collections.map(\.name) == ["posts", "authors", "tags"])
        #expect(fromManifest.limits.maxFileBytes == 1_048_576)

        var swift = blogConfiguration(views: [
            .init("recent", from: "posts", filter: .equals("/draft", false, ifMissing: .exclude), sort: [.descending("/date")], limit: 2),
            .init("byTag", from: "posts", groupBy: "/tags/*"),
        ])
        swift.limits.maxFileBytes = 1_048_576
        let a = try await content.load(fromManifest), b = try await content.load(swift)
        #expect(a.generation == b.generation)
        #expect(try a.view("recent").entries.map(\.id) == ["b", "a"])
    }

    @Test("errors are collected with pointer and line: unknown keys, wrong types, missing ifMissing, unknown format")
    func strictness() throws {
        let manifest = """
        {
          "version": 1,
          "colections": {},
          "collections": {
            "posts": {
              "mode": "list",
              "sources": [{ "file": "a.json", "matching": "*" }],
              "format": "yaml",
              "schema": 5
            }
          },
          "views": {
            "v": { "from": "posts", "filter": { "equals": { "pointer": "/x", "value": 1 } }, "limit": "2" }
          }
        }
        """
        let failure = try #require(throws: ContentLoadFailure.self) { try ContentConfiguration(manifest: Array(manifest.utf8)) }
        let summary = failure.errors.map { "\($0.pointer ?? "") @\($0.location?.line ?? 0)" }
        #expect(summary == [
            "/colections @3",
            "/collections/posts/mode @6",
            "/collections/posts/schema @9",
            "/collections/posts/sources/0/matching @7",
            "/collections/posts/format @8",
            "/views/v/filter/equals/ifMissing @13",
            "/views/v/limit @13",
        ])
        #expect(failure.errors.allSatisfy { $0.code == .configuration && $0.location?.file == "content.json" })
        #expect(failure.errors.first { $0.pointer == "/collections/posts/format" }?.message.contains("unknown format 'yaml'") == true)
    }

    @Test("version, duplicate keys and missing sections")
    func basics() throws {
        func errors(_ text: String) throws -> [ContentError] {
            try #require(throws: ContentLoadFailure.self) { try ContentConfiguration(manifest: Array(text.utf8)) }.errors
        }
        #expect(try errors(#"{"version":2,"collections":{}}"#).map(\.message) == ["unsupported manifest version 2; expected 1"])
        #expect(try errors(#"{"collections":{}}"#).map(\.pointer) == ["/version"])
        #expect(try errors(#"{"version":1}"#).map(\.pointer) == ["/collections"])
        #expect(try errors(#"{"version":1,"version":1,"collections":{}}"#).first?.message.contains("duplicate") == true)
        #expect(try errors("[]").first?.message == "expected an object")
    }

    @Test("a manifest-backed store re-reads the manifest on reload; a broken manifest keeps the old snapshot")
    func store() async throws {
        let content = try blogContent()
        try content.write("content.json", blogManifest)
        let store = ContentStore(root: content.url)
        let first = try await store.reload()
        #expect(try first.view("recent").entries.count == 2)

        try content.write("content.json", blogManifest.replacingOccurrences(of: #""limit": 2"#, with: #""limit": 1"#))
        let second = try await store.reload()
        #expect(try second.view("recent").entries.map(\.id) == ["b"])
        #expect(second.generation != first.generation)

        try content.write("content.json", "{")
        await #expect(throws: ContentLoadFailure.self) { try await store.reload() }
        #expect(await store.current === second)
    }
}
