@testable import ContentCollections
import Foundation
#if canImport(Darwin)
import Darwin
#elseif canImport(Glibc)
import Glibc
#elseif canImport(Musl)
import Musl
#elseif canImport(Android)
import Android
#endif
import JSON
import JSONTransform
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
        #expect(ContentTransformSource.inline("\u{00E9}") != .inline("e\u{0301}"))
        #expect(ContentTransformSource.file("\u{00E9}") != .file("e\u{0301}"))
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
        #expect(file.generation != inline.generation)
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
            #"{"version":1,"collections":{},"materializationLimits":{"maxWorkUnits":18446744073709551615}}"#,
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
        let mixed: [ContentMaterializationDefinition] = [definitions[0],
            .init("b", from:"posts", transform:declarativeQuery, schema:"schema.json", bindings:[.reference("author", at:"/author")], executionLimits:.init())]
        let mixedLimit = ContentConfiguration(collections:manifest.collections, materializations:mixed,
            limits:.init(maxFiles:4), materializationLimits:.init(maxSourceBytes:UInt64(declarativeQuery.utf8.count * 2 - 1)))
        #expect(try #require(await root.failure(mixedLimit)).codes.contains(.limitExceeded))
    }
#if !os(WASI)  // needs POSIX features WASI lacks
    @Test("symlink escapes, FIFOs and byte-distinct sibling prefixes are rejected")
    func confinement() async throws {
        #expect(!ContentRoot.contains(["/", "tmp", "e\u{301}", "file"], root: ["/", "tmp", "\u{00E9}"], allowEqual: false))
        #expect(ContentRoot.contains(["/", "tmp", "\u{00E9}", "file"], root: ["/", "tmp", "\u{00E9}"], allowEqual: false))
        let root = try TempContent(declarativeFiles)
        let outside = try TempContent(["outside.jq": declarativeQuery])
        try FileManager.default.createSymbolicLink(at: root.url.appendingPathComponent("transforms/escape.jq"),
                                                   withDestinationURL: outside.url.appendingPathComponent("outside.jq"))
        let manifest = try ContentConfiguration.manifest(root: root.url)
        func config(_ path: String) -> ContentConfiguration {
            .init(collections: manifest.collections, materializations: [.init("articles", from: "posts", transform: .file(path), schema: "schema.json",
                bindings: [.reference("author", at: "/author")], executionLimits: .init())])
        }
        let escaped = try #require(await root.failure(config("transforms/escape.jq")))
        #expect(escaped.codes.contains(.pathOutsideRoot))
        let fifo = root.url.appendingPathComponent("transforms/pipe.jq").path
        #expect(mkfifo(fifo, 0o600) == 0)
        let failure = try #require(await root.failure(config("transforms/pipe.jq")))
        #expect(failure.codes.contains(.readFailed))
    }
#endif

    @Test("file byte limits and compiler offsets are reported against the transform path")
    func fileLimitsAndDiagnostics() async throws {
        let root = try TempContent(declarativeFiles)
        let manifest = try ContentConfiguration.manifest(root: root.url)
        try root.write("transforms/article.jq", String(repeating: " ", count: 200) + ".")
        let tooLarge = ContentConfiguration(collections: manifest.collections, materializations: manifest.materializations,
                                            limits: .init(maxFileBytes: 128))
        let sizeFailure = try #require(await root.failure(tooLarge))
        #expect(sizeFailure.codes.contains(.limitExceeded))
        #expect(sizeFailure.errors.contains { $0.location?.file == "transforms/article.jq" })
        var native = JSONTransformLimits(); native[.sourceBytes] = 1
        let nativeDefinition = ContentMaterializationDefinition("articles", from:"posts", transform:.file("transforms/article.jq"), schema:"schema.json",
            bindings:[.reference("author", at:"/author")], compilationLimits:native, executionLimits:.init())
        let nativeConfig = ContentConfiguration(collections:manifest.collections, materializations:[nativeDefinition])
        let nativeFailure = try #require(await root.failure(nativeConfig))
        #expect(nativeFailure.codes.contains(.limitExceeded))
        #expect(nativeFailure.errors.contains { $0.location?.file == "transforms/article.jq" })
        try root.write("transforms/article.jq", "[")
        let compilation = try #require(await root.failure(manifest))
        #expect(compilation.codes.contains(.configuration))
        #expect(compilation.errors.contains { $0.location?.file == "transforms/article.jq" && $0.message.contains("byte") })
    }

    @Test("computed numbers keep their value and use Swift-JSON 2 spellings; source numbers keep theirs")
    func computedNumberSpelling() async throws {
        let root = try TempContent(declarativeFiles)
        try root.write("post.json", #"{"title":"Hello","author":"a","v":100,"r":2.50}"#)
        try root.write("transforms/article.jq", #"{v:.v,r:.r,n:(.v*10),h:(.r/10),big:(.v*100000000000000000000)}"#)
        let snapshot = try await root.load(try ContentConfiguration.manifest(root: root.url))
        let data = try snapshot.records("articles")[0].data
        // Copied values keep their source spelling. Computed values are written as Swift-JSON 2
        // spells constructed numbers (Swift-JSON 1.x used exponent spellings such as 1e3); values are unchanged.
        #expect(try JSONWriter(options: .init(numberStyle: .preserved)).writeString(data)
                == #"{"v":100,"r":2.50,"n":1000,"h":0.25,"big":1e+22}"#)
    }

    @Test("the exact file path participates in generation identity")
    func pathIdentity() async throws {
        let root = try TempContent(declarativeFiles)
        try root.write("transforms/other.jq", declarativeQuery)
        let manifest = try ContentConfiguration.manifest(root: root.url)
        let first = try await root.load(manifest)
        let changed = ContentConfiguration(collections: manifest.collections, materializations: [
            .init("articles", from: "posts", transform: .file("transforms/other.jq"), schema: "schema.json",
                  bindings: [.reference("author", at: "/author")], executionLimits: .init())], views: manifest.views)
        let second = try await root.load(changed)
        #expect(first.generation != second.generation)
        #expect(try first.records("articles")[0].data == second.records("articles")[0].data)
    }

    @Test("UTF-8 BOM and whitespace are passed exactly to the native compiler and generation")
    func exactTransformBytes() async throws {
        let root = try TempContent(declarativeFiles)
        let manifest = try ContentConfiguration.manifest(root: root.url)
        let original = try await root.load(manifest)
        try root.write("transforms/article.jq", declarativeQuery + " \n")
        let spaced = try await root.load(manifest)
        #expect(original.generation != spaced.generation)
        #expect(try original.records("articles")[0].data == spaced.records("articles")[0].data)
        // A UTF-8 BOM is a real source scalar; Foundation's decoding convenience strips it.
        let source = "\u{FEFF}" + declarativeQuery
        try Data(source.utf8).write(to: root.url.appendingPathComponent("transforms/article.jq"))
        let inline = ContentConfiguration(collections: manifest.collections, materializations: [
            .init("articles", from:"posts", transform:source, schema:"schema.json",
                  bindings:[.reference("author", at:"/author")], executionLimits:.init())])
        let file = ContentConfiguration(collections: manifest.collections, materializations: manifest.materializations)
        if let _ = try? JSONTransformProgram.compile(source, variables: ["author"]) {
            let a = try await root.load(file)
            let b = try await root.load(inline)
            #expect(try a.records("articles")[0].data == b.records("articles")[0].data)
        } else {
            let fileFailure = try #require(await root.failure(file))
            let inlineFailure = try #require(await root.failure(inline))
            #expect(fileFailure.errors.map(\.code) == inlineFailure.errors.map(\.code))
        }
    }

    @Test("materialization and binding order and strict relationship diagnostics are retained")
    func orderAndPointers() throws {
        let text = #"{"version":1,"collections":{"posts":{"mode":"records","sources":[{"file":"p.json"}],"schema":"s.json","references":{"/a":"authors","/b":"authors"}},"authors":{"mode":"records","sources":[{"file":"a.json"}],"schema":"s.json","id":"fileStem"}},"materializations":{"second":{"from":"posts","schema":"s.json","transform":"b.jq","bindings":{"b":{"reference":"/b","ifMissing":"null"},"a":{"reference":"/a"}}},"first":{"from":"posts","schema":"s.json","transform":"a.jq"}}}"#
        let parsed = try ContentConfiguration(manifest: Array(text.utf8))
        #expect(parsed.materializations.map(\.name) == ["second", "first"])
        #expect(parsed.materializations[0].bindings.map(\.name) == ["b", "a"])
        let limits = #"{"maxDefinitions":3,"maxSourceBytes":101,"maxInputRecords":102,"maxOutputRecords":103,"maxWorkUnits":104,"maxRetainedOutputBytes":105,"maxBindingsPerDefinition":6,"maxBindingDeclarationBytes":107,"maxReferenceItemsPerEntry":108,"maxReferenceItems":109}"#
        let withLimits = text.replacingOccurrences(of: #""version":1,"#, with: #""version":1,"materializationLimits":"# + limits + ",")
        let policy = try ContentConfiguration(manifest: Array(withLimits.utf8)).materializationLimits
        #expect(policy.maxDefinitions == 3 && policy.maxSourceBytes == 101 && policy.maxInputRecords == 102)
        #expect(policy.maxOutputRecords == 103 && policy.maxWorkUnits == 104 && policy.maxRetainedOutputBytes == 105)
        #expect(policy.maxBindingsPerDefinition == 6 && policy.maxBindingDeclarationBytes == 107)
        #expect(policy.maxReferenceItemsPerEntry == 108 && policy.maxReferenceItems == 109)
        let invalid = text.replacingOccurrences(of: "\"reference\":\"/b\"", with: "\"reference\":\"/missing\"")
        let failure = try #require(throws: ContentLoadFailure.self) { try ContentConfiguration(manifest: Array(invalid.utf8)) }
        #expect(failure.errors.contains { $0.location?.file == "content.json" && $0.pointer == "/materializations/second/bindings/b/reference" })
        let badSource = declarativeManifest.replacingOccurrences(of: #""from":"posts""#, with: #""from":"unknown""#)
        let sourceFailure = try #require(throws: ContentLoadFailure.self) { try ContentConfiguration(manifest: Array(badSource.utf8)) }
        #expect(sourceFailure.errors.contains { $0.location?.file == "content.json" && $0.pointer == "/materializations/articles/from" })
        let badView = declarativeManifest.replacingOccurrences(of: #""from":"articles""#, with: #""from":"unknown""#)
        let viewFailure = try #require(throws: ContentLoadFailure.self) { try ContentConfiguration(manifest: Array(badView.utf8)) }
        #expect(viewFailure.errors.contains { $0.location?.file == "content.json" && $0.pointer == "/views/publishedArticles/from" })
    }

    @Test("file and aggregate limits include transform reads")
    func aggregateFileLimits() async throws {
        let root = try TempContent(declarativeFiles)
        let manifest = try ContentConfiguration.manifest(root: root.url)
        let files = ContentConfiguration(collections: manifest.collections, materializations: manifest.materializations,
                                         limits: .init(maxFiles: 3))
        #expect(try #require(await root.failure(files)).codes.contains(.limitExceeded))
        let total = declarativeSchema.utf8.count + declarativeFiles["author.json"]!.utf8.count + declarativeFiles["post.json"]!.utf8.count + declarativeQuery.utf8.count - 1
        let bytes = ContentConfiguration(collections: manifest.collections, materializations: manifest.materializations,
                                         limits: .init(maxTotalBytes: total))
        let failure = try #require(await root.failure(bytes))
        #expect(failure.codes.contains(.limitExceeded))
        #expect(failure.errors.contains { $0.location?.file == "transforms/article.jq" })
    }

    @Test("referenced content and output schema changes alter a file-backed generation")
    func referencedAndSchemaIdentity() async throws {
        let root = try TempContent(declarativeFiles)
        try root.write("output.schema.json", declarativeSchema)
        let manifest = try ContentConfiguration.manifest(root: root.url)
        let config = ContentConfiguration(collections: manifest.collections, materializations: [
            .init("articles", from:"posts", transform:.file("transforms/article.jq"), schema:"output.schema.json",
                  bindings:[.reference("author", at:"/author")], executionLimits:.init())])
        let first = try await root.load(config)
        try root.write("author.json", #"{"slug":"a","name":"Grace"}"#)
        let second = try await root.load(config)
        #expect(first.generation != second.generation)
        #expect(try first.records("articles")[0].value(at:"/author") == .value("Ada"))
        #expect(try second.records("articles")[0].value(at:"/author") == .value("Grace"))
        try root.write("output.schema.json", #"{"$schema":"https://json-schema.org/draft/2020-12/schema","type":"object","title":"Changed"}"#)
        let third = try await root.load(config)
        #expect(second.generation != third.generation)
    }

#if !os(WASI)  // needs POSIX features WASI lacks
    @Test("unreadable transform files are refused when the process lacks read permission")
    func unreadable() async throws {
        let root = try TempContent(declarativeFiles)
        let manifest = try ContentConfiguration.manifest(root: root.url)
        let path = root.url.appendingPathComponent("transforms/article.jq").path
        #expect(chmod(path, 0) == 0)
        defer { _ = chmod(path, 0o600) }
        if geteuid() == 0 {
            // Root can read mode-zero files; verify that this is the privileged case.
            #expect(access(path, R_OK) == 0)
            #expect(try await root.load(manifest).records("articles").count == 1)
        } else {
            let failure = try #require(await root.failure(manifest))
            #expect(failure.codes.contains(.readFailed))
        }
    }
#endif

    #if os(Linux)
#if !os(WASI)  // needs POSIX features WASI lacks
    @Test("a symlink to a canonically equivalent but byte-distinct sibling escapes the root")
    func unicodeSiblingEscape() async throws {
        let parent = FileManager.default.temporaryDirectory.appendingPathComponent("scc-sibling-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: parent) }
        let root = parent.appendingPathComponent("\u{00E9}", isDirectory: true)
        let sibling = parent.appendingPathComponent("e\u{0301}", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: sibling, withIntermediateDirectories: true)
        for (path, text) in declarativeFiles {
            let url = root.appendingPathComponent(path)
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data(text.utf8).write(to: url)
        }
        let outside = sibling.appendingPathComponent("outside.jq")
        try Data(declarativeQuery.utf8).write(to: outside)
        try FileManager.default.createSymbolicLink(at: root.appendingPathComponent("transforms/escape.jq"), withDestinationURL: outside)
        let text = declarativeManifest.replacingOccurrences(of: "transforms/article.jq", with: "transforms/escape.jq")
        let configuration = try ContentConfiguration(manifest: Array(text.utf8))
        do {
            _ = try await ContentLoader(root: root, configuration: configuration).load()
            Issue.record("byte-distinct sibling escaped containment")
        } catch let failure as ContentLoadFailure {
            #expect(failure.codes.contains(.pathOutsideRoot))
        }
    }
#endif
    #endif

    @Test("manifest missing policy and load-wide limits change file-backed generation")
    func bindingAndLimitIdentity() async throws {
        let root = try TempContent(declarativeFiles)
        let normal = try ContentConfiguration(manifest: Array(declarativeManifest.utf8))
        let optionalText = declarativeManifest.replacingOccurrences(of: #"{"reference":"/author"}"#,
            with: #"{"reference":"/author","ifMissing":"null"}"#)
        let optional = try ContentConfiguration(manifest: Array(optionalText.utf8))
        let limitedText = declarativeManifest.replacingOccurrences(of: #""views":{"publishedArticles"#,
            with: #""materializationLimits":{"maxSourceBytes":65536},"views":{"publishedArticles"#)
        let limited = try ContentConfiguration(manifest: Array(limitedText.utf8))
        let first = try await root.load(normal)
        let second = try await root.load(optional)
        let third = try await root.load(limited)
        #expect(first.generation != second.generation)
        #expect(first.generation != third.generation)
        #expect(try first.records("articles")[0].data == second.records("articles")[0].data)
        try root.write("post.json", #"{"title":"Hello"}"#)
        let missing = try await root.load(optional)
        #expect(try missing.records("articles")[0].value(at: "/author") == .null)
    }

}
