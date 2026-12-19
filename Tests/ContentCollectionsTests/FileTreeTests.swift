import ContentCollections
import Foundation
import JSON
import Testing

private let manifest = #"""
{
  "version": 1,
  "collections": {
    "site": { "mode": "document", "sources": [{ "file": "site.json" }], "schema": "any.json" },
    "posts": { "mode": "records", "sources": [{ "directory": "posts", "matching": "**/*.json" }],
               "schema": "object.json", "id": "relativePathWithoutExtension" }
  },
  "views": { "newest": { "from": "posts", "sort": [{ "pointer": "/n", "order": "descending" }] } }
}
"""#

private let files: [String: String] = [
    "content.json": manifest,
    "any.json": anySchema,
    "object.json": objectSchema,
    "site.json": #"{"title":"Site"}"#,
    "posts/b.json": #"{"n":2,"title":"B","tags":["x","y"]}"#,
    "posts/a.json": #"{"n":1,"title":"A","tags":["x"]}"#,
    "posts/2026/c.json": #"{"n":3,"title":"C","tags":[]}"#,
    "posts/.hidden.json": #"{"n":9}"#,
    "posts/notes.txt": "not matched",
]

@Suite("Content file trees")
struct FileTreeTests {
    @Test("a memory tree and a directory with the same files load the same snapshot and generation")
    func memoryMatchesDirectory() async throws {
        let directory = try TempContent(files)
        let fromDisk = try await ContentLoader(root: directory.url,
                                               configuration: .manifest(root: directory.url)).load()
        let tree = try ContentMemoryFileTree(texts: files)
        let fromMemory = try await ContentLoader(files: tree, configuration: .manifest(files: tree)).load()
        #expect(fromMemory.generation == fromDisk.generation)
        #expect(try fromMemory.records("posts").map(\.id) == ["2026/c", "a", "b"])
        #expect(try fromMemory.records("posts").map(\.location.file) ==
                ["posts/2026/c.json", "posts/a.json", "posts/b.json"])
        #expect(try fromMemory.view("newest").entries.map(\.id) == ["2026/c", "b", "a"])
        #expect(ContentLoader(files: tree, configuration: .init(collections: [])).root == nil)
        #expect(ContentLoader(root: directory.url, configuration: .init(collections: [])).root == directory.url)
    }

    @Test("a store reads its manifest and files from a tree; a failed reload keeps the snapshot")
    func storeOverTree() async throws {
        let store = ContentStore(files: try ContentMemoryFileTree(texts: files))
        let first = try await store.reload()
        #expect(try first.document("site").data == json(#"{"title":"Site"}"#))

        var broken = files
        broken["posts/a.json"] = #"{"n":1"#
        let failing = ContentStore(files: try ContentMemoryFileTree(texts: broken))
        let failure = await #expect(throws: ContentLoadFailure.self) { try await failing.reload() }
        #expect(failure?.codes == [.decode])
        #expect(failure?.errors.first?.location?.file == "posts/a.json")
        #expect(await failing.current == nil)
    }

    @Test("memory tree paths are validated and may not be both file and directory")
    func memoryTreePaths() throws {
        let escape = #expect(throws: ContentError.self) { try ContentMemoryFileTree(texts: ["../a.json": "{}"]) }
        #expect(escape?.code == .pathOutsideRoot)
        let empty = #expect(throws: ContentError.self) { try ContentMemoryFileTree(texts: ["a//b.json": "{}"]) }
        #expect(empty?.code == .configuration)
        let both = #expect(throws: ContentError.self) { try ContentMemoryFileTree(texts: ["a": "{}", "a/b.json": "{}"]) }
        #expect(both?.code == .configuration)
        #expect(both?.location?.file == "a")
        let twice = #expect(throws: ContentError.self) { try ContentMemoryFileTree(texts: ["a.json": "{}", "./a.json": "{}"]) }
        #expect(twice?.code == .configuration)
    }

    @Test("missing files and directories in a tree are fileNotFound with locations; optional sources are skipped")
    func missingInTree() async throws {
        let tree = try ContentMemoryFileTree(texts: ["object.json": objectSchema, "posts/a.json": "{}"])
        let configuration = ContentConfiguration(collections: [
            .records("a", sources: [.file("missing.json"), .directory("drafts", optional: true)],
                  schema: "object.json"),
            .records("b", sources: [.directory("nothing")], schema: "object.json"),
            .records("c", sources: [.file("posts")], schema: "object.json"),
        ])
        let failure = await #expect(throws: ContentLoadFailure.self) {
            try await ContentLoader(files: tree, configuration: configuration).load()
        }
        #expect(failure?.codes == [.fileNotFound, .fileNotFound, .fileNotFound])
        #expect(failure?.errors.map { $0.location?.file } == ["missing.json", "nothing", "posts"])
        #expect(failure?.errors.map(\.collection) == ["a", "b", "c"])
    }

    @Test("tree limits: oversized reads and too many entries are limitExceeded, whatever the tree returns")
    func treeLimits() async throws {
        let tree = try ContentMemoryFileTree(texts: [
            "object.json": objectSchema, "big.json": #"{"text":"\#(String(repeating: "x", count: 200))"}"#,
            "many/a.json": "{}", "many/b.json": "{}", "many/c.json": "{}",
        ])
        var limits = ContentLimits.default
        limits.maxFileBytes = 100
        let big = await #expect(throws: ContentLoadFailure.self) {
            try await ContentLoader(files: tree, configuration: .init(collections: [
                .records("big", sources: [.file("big.json")], schema: "object.json"),
            ], limits: limits)).load()
        }
        #expect(big?.codes == [.limitExceeded])
        #expect(big?.errors.first?.location?.file == "big.json")

        limits = .default
        limits.maxVisitedEntries = 2
        let many = await #expect(throws: ContentLoadFailure.self) {
            try await ContentLoader(files: tree, configuration: .init(collections: [
                .records("many", sources: [.directory("many")], schema: "object.json"),
            ], limits: limits)).load()
        }
        #expect(many?.codes == [.limitExceeded])
    }

    @Test("a host tree's names are checked, symbolic-link-like entries are skipped and errors get locations")
    func hostTree() async throws {
        struct Host: ContentFileTree {
            var listing: [ContentFileTreeEntry]
            func entries(inDirectory path: [String], maximumEntries: Int) throws -> [ContentFileTreeEntry] {
                path.isEmpty ? listing : []
            }
            func readFile(at path: [String], maximum: Int) throws -> [UInt8] {
                switch path {
                case ["object.json"]: Array(objectSchema.utf8)
                case ["locked.json"]: throw ContentError(.readFailed, "file could not be read")
                default: Array("{}".utf8)
                }
            }
        }
        func load(_ listing: [ContentFileTreeEntry]) async throws -> ContentSnapshot {
            try await ContentLoader(files: Host(listing: listing), configuration: .init(collections: [
                .records("items", sources: [.directory(".", matching: "*.json")],
                      schema: "object.json", id: .fileStem),
            ])).load()
        }
        let snapshot = try await load([.init(name: "b.json", kind: .file), .init(name: "link.json", kind: .other),
                                       .init(name: "a.json", kind: .file), .init(name: "sub", kind: .directory)])
        #expect(try snapshot.records("items").map(\.id) == ["a", "b"])

        for listing in [[ContentFileTreeEntry(name: "a/b.json", kind: .file)],
                        [.init(name: "a.json", kind: .file), .init(name: "a.json", kind: .file)]] {
            let failure = await #expect(throws: ContentLoadFailure.self) { try await load(listing) }
            #expect(failure?.codes == [.readFailed])
            #expect(failure?.errors.first?.location?.file == ".")
        }
        let locked = await #expect(throws: ContentLoadFailure.self) { try await load([.init(name: "locked.json", kind: .file)]) }
        #expect(locked?.codes == [.readFailed])
        #expect(locked?.errors.first?.location?.file == "locked.json")
        #expect(locked?.errors.first?.collection == "items")
    }
}

@Suite("Entry decoding")
struct EntryDecodeTests {
    struct Post: Decodable, Equatable {
        let n: Int64
        let title: String
        let tags: [String]
    }

    @Test("decode turns validated data into a model with exact integers")
    func decodesModels() async throws {
        let tree = try ContentMemoryFileTree(texts: files)
        let snapshot = try await ContentLoader(files: tree, configuration: .manifest(files: tree)).load()
        let posts = try snapshot.records("posts").map { try $0.decode(Post.self) }
        #expect(posts.map(\.title) == ["C", "A", "B"])
        #expect(try snapshot.entry("posts", id: "b")?.decode(Post.self) == Post(n: 2, title: "B", tags: ["x", "y"]))
    }

    @Test("modelDecoding names the collection, location and pointer of the failing value")
    func modelDecodingErrors() async throws {
        let tree = try ContentMemoryFileTree(texts: [
            "object.json": objectSchema,
            "posts/a.json": #"{"n":1,"title":"A","tags":["x",2]}"#,
            "posts/b.json": #"{"n":1,"tags":[]}"#,
            "posts/c.json": #"{"n":1.5,"title":null,"tags":[]}"#,
        ])
        let snapshot = try await ContentLoader(files: tree, configuration: .init(collections: [
            .records("posts", sources: [.directory("posts")], schema: "object.json", id: .fileStem),
        ])).load()
        let mismatch = #expect(throws: ContentError.self) { try snapshot.entry("posts", id: "a")?.decode(Post.self) }
        #expect(mismatch?.code == .modelDecoding)
        #expect(mismatch?.pointer == "/tags/1")
        #expect(mismatch?.collection == "posts")
        #expect(mismatch?.location?.file == "posts/a.json")
        let missing = #expect(throws: ContentError.self) { try snapshot.entry("posts", id: "b")?.decode(Post.self) }
        #expect(missing?.code == .modelDecoding)
        #expect(missing?.message.contains("missing key 'title'") == true)
        let inexact = #expect(throws: ContentError.self) { try snapshot.entry("posts", id: "c")?.decode(Post.self) }
        #expect(inexact?.code == .modelDecoding)
        #expect(inexact?.pointer == "/n")
    }
}
