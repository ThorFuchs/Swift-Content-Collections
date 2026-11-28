import ContentCollections
import Foundation
import JSON
import Testing

private let declarativeSchema = #"{"$schema":"https://json-schema.org/draft/2020-12/schema","type":"object"}"#
private let declarativeQuery = #"{title:.title,author:$author.name}"#
private let declarativeManifest = #"""
{"version":1,"collections":{
  "authors":{"mode":"records","sources":[{"file":"author.json"}],"schema":"schema.json","id":{"field":"/slug"}},
  "posts":{"mode":"records","sources":[{"file":"post.json"}],"schema":"schema.json","id":"fileStem","references":{"/author":"authors"}}
},"materializations":{"articles":{"from":"posts","transform":"transforms/article.jq","schema":"schema.json","bindings":{"author":{"reference":"/author"}}}},
"views":{"publishedArticles":{"from":"articles"}}}
"""#
private let declarativeFiles = ["content.json":declarativeManifest,"schema.json":declarativeSchema,
    "author.json":#"{"slug":"a","name":"Ada"}"#,"post.json":#"{"title":"Hello","author":"a"}"#,
    "transforms/article.jq":declarativeQuery]

@Suite("Declarative materialization")
struct DeclarativeMaterializationTests {
    @Test("manifest decoding is ordered and does not read transform files")
    func manifestDecoding() throws {
        let configuration = try ContentConfiguration(manifest: Array(declarativeManifest.utf8))
        #expect(configuration.materializations.map(\.name) == ["articles"])
        #expect(configuration.materializations[0].transform == .file("transforms/article.jq"))
        #expect(configuration.materializations[0].bindings.map(\.name) == ["author"])
        #expect(configuration.views.map(\.name) == ["publishedArticles"])
    }

    @Test("file and inline source execute equivalent native bindings")
    func swiftAndManifest() async throws {
        let root = try TempContent(declarativeFiles)
        let manifest = try ContentConfiguration.manifest(root: root.url)
        let file = try await root.load(manifest)
        let swift = ContentConfiguration(collections: manifest.collections, materializations: [
            .init("articles", from: "posts", transform: declarativeQuery, schema: "schema.json",
                  bindings: [.reference("author", at: "/author")], executionLimits: .init())
        ], views: manifest.views)
        let inline = try await root.load(swift)
        #expect(try file.records("articles")[0].data == inline.records("articles")[0].data)
        #expect(try file.records("articles")[0].value(at: "/author") == .value("Ada"))
        #expect(try file.view("publishedArticles").entries.count == 1)
    }

    @Test("manifest rejects unknown, missing, mistyped, duplicate and invalid binding policy fields")
    func invalidManifest() throws {
        for text in [
            #"{"version":1,"collections":{},"materializations":{"a":{"from":"x","schema":"s","extra":1}}}"#,
            #"{"version":1,"collections":{},"materializations":{"a":{"from":"x","schema":"s","transform":7}}}"#,
            #"{"version":1,"collections":{},"materializations":{"a":{"from":"x","schema":"s","transform":"a","bindings":{"x":{"reference":"/a","ifMissing":"skip"}}}}}"#,
            #"{"version":1,"collections":{},"materializationLimits":{"maxSourceBytes":-1}}"#,
            #"{"version":1,"collections":{},"materializations":{"a":{},"a":{}}}"#,
        ] { #expect(throws: ContentLoadFailure.self) { try ContentConfiguration(manifest: Array(text.utf8)) } }
    }

    @Test("transform changes alter generation and failed reload retains the prior snapshot")
    func reload() async throws {
        let root = try TempContent(declarativeFiles)
        let store = ContentStore(root: root.url)
        let first = try await store.reload()
        try root.write("transforms/article.jq", #"{title:.title,author:$author.name,extra:true}"#)
        let second = try await store.reload()
        #expect(first.generation != second.generation)
        #expect(try first.records("articles")[0].value(at: "/extra") == .absent)
        try root.remove("transforms/article.jq")
        await #expect(throws: ContentLoadFailure.self) { try await store.reload() }
        #expect(await store.current === second)
        try root.write("transforms/article.jq", "[")
        await #expect(throws: ContentLoadFailure.self) { try await store.reload() }
        #expect(await store.current === second)
        try root.write("transforms/article.jq", declarativeQuery)
        let repaired = try await store.reload()
        #expect(repaired.generation == first.generation)
    }

    @Test("invalid file paths, non-UTF8 and directories fail closed")
    func fileAdmission() async throws {
        let root = try TempContent(declarativeFiles)
        let manifest = try ContentConfiguration.manifest(root: root.url)
        for path in ["../outside.jq", "/tmp/outside.jq", "transforms/\u{0}bad", "transforms"] {
            let definition = ContentMaterializationDefinition("articles", from:"posts", transform: .file(path), schema:"schema.json",
                bindings:[.reference("author", at:"/author")], executionLimits:.init())
            let config = ContentConfiguration(collections:manifest.collections, materializations:[definition])
            #expect(await root.failure(config) != nil)
        }
        try Data([0xff, 0xfe]).write(to: root.url.appendingPathComponent("transforms/article.jq"))
        #expect(await root.failure(manifest) != nil)
    }

    @Test("physical shared-file reads are cached but source usage is charged per definition")
    func sharedFileBudgets() async throws {
        let root = try TempContent(declarativeFiles)
        let manifest = try ContentConfiguration.manifest(root: root.url)
        let definitions: [ContentMaterializationDefinition] = [
            .init("a", from:"posts", transform:.file("transforms/article.jq"), schema:"schema.json", bindings:[.reference("author", at:"/author")], executionLimits:.init()),
            .init("b", from:"posts", transform:.file("transforms/article.jq"), schema:"schema.json", bindings:[.reference("author", at:"/author")], executionLimits:.init())
        ]
        let config = ContentConfiguration(collections:manifest.collections, materializations:definitions,
            limits:.init(maxFiles:4), materializationLimits:.init(maxSourceBytes:UInt64(declarativeQuery.utf8.count * 2)))
        #expect(try await root.load(config).records("b").count == 1)
        let tooSmall = ContentConfiguration(collections:manifest.collections, materializations:definitions,
            limits:.init(maxFiles:4), materializationLimits:.init(maxSourceBytes:UInt64(declarativeQuery.utf8.count * 2 - 1)))
        #expect(try #require(await root.failure(tooSmall)).codes.contains(.limitExceeded))
    }
}
