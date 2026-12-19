import ContentCollections
import Foundation
import JSON
import Synchronization
import Testing

// SPEC §4.1 and §10: a ContentStore publishes whole generations atomically, but it cannot know whether the
// files one load read belong to one upstream revision. That is the host's guarantee.

private let manifest = #"""
{
  "version": 1,
  "collections": {
    "items": { "mode": "records", "sources": [{ "directory": "items", "matching": "*.json" }],
               "schema": "schemas/item.schema.json", "id": { "field": "/id" } }
  },
  "materializations": {
    "cards": { "from": "items", "transform": "transforms/card.jq", "schema": "schemas/card.schema.json" }
  },
  "views": { "cheapest": { "from": "cards", "sort": [{ "pointer": "/price" }] } }
}
"""#

/// Revision A: two items and a card transform that copies the price.
private let revisionA: [String: String] = [
    "content.json": manifest,
    "schemas/item.schema.json": #"{"$schema":"https://json-schema.org/draft/2020-12/schema","type":"object","required":["id","price"],"properties":{"id":{"type":"string"},"price":{"type":"number"}}}"#,
    "schemas/card.schema.json": #"{"$schema":"https://json-schema.org/draft/2020-12/schema","type":"object","required":["id","price"]}"#,
    "transforms/card.jq": #"{id: .id, price: .price}"#,
    "items/a.json": #"{"id":"a","price":10}"#,
    "items/b.json": #"{"id":"b","price":20}"#,
]

/// Revision B: new prices, and the transform now adds a currency the new prices are quoted in.
private let revisionB: [String: String] = revisionA.merging([
    "schemas/card.schema.json": #"{"$schema":"https://json-schema.org/draft/2020-12/schema","type":"object","required":["id","price","currency"]}"#,
    "transforms/card.jq": #"{id: .id, price: .price, currency: "EUR"}"#,
    "items/a.json": #"{"id":"a","price":1200}"#,
    "items/b.json": #"{"id":"b","price":900}"#,
]) { $1 }

/// Test double for a mutable source, such as a directory being updated in place: it answers from `before`
/// until `switchAfter` has been read, then from `after`. Every read is recorded in order.
private final class DriftingTree: ContentFileTree {
    let before: ContentMemoryFileTree, after: ContentMemoryFileTree, switchAfter: [String]
    private let state = Mutex<(switched: Bool, reads: [String])>((false, []))
    init(_ before: [String: String], _ after: [String: String], switchAfter: String) throws {
        self.before = try ContentMemoryFileTree(texts: before); self.after = try ContentMemoryFileTree(texts: after)
        self.switchAfter = switchAfter.split(separator: "/").map(String.init)
    }
    var reads: [String] { state.withLock { $0.reads } }
    private var tree: ContentMemoryFileTree { state.withLock { $0.switched } ? after : before }
    func entries(inDirectory path: [String], maximumEntries: Int) throws -> [ContentFileTreeEntry] {
        try tree.entries(inDirectory: path, maximumEntries: maximumEntries)
    }
    func readFile(at path: [String], maximum: Int) throws -> [UInt8] {
        let bytes = try tree.readFile(at: path, maximum: maximum)
        state.withLock { $0.reads.append(path.joined(separator: "/")); if path == switchAfter { $0.switched = true } }
        return bytes
    }
}

/// A host's view of a live, mutable source. `capture()` copies the current files into an immutable tree:
/// the host-side freeze that gives one load one revision.
private final class LiveSource: Sendable {
    private let files: Mutex<[String: String]>
    init(_ files: [String: String]) { self.files = Mutex(files) }
    func apply(_ change: [String: String]) { files.withLock { $0.merge(change) { $1 } } }
    func capture() throws -> ContentMemoryFileTree { try ContentMemoryFileTree(texts: files.withLock { $0 }) }
}

/// Reads through a captured tree, and lets the live source change while the load is running.
private struct CapturedDuringChange: ContentFileTree {
    let captured: ContentMemoryFileTree, live: LiveSource, change: [String: String], when: [String]
    func entries(inDirectory path: [String], maximumEntries: Int) throws -> [ContentFileTreeEntry] {
        try captured.entries(inDirectory: path, maximumEntries: maximumEntries)
    }
    func readFile(at path: [String], maximum: Int) throws -> [UInt8] {
        if path == when { live.apply(change) }
        return try captured.readFile(at: path, maximum: maximum)
    }
}

/// A tree the host replaces as a whole between reloads of one ContentStore.
private final class SwappableTree: ContentFileTree {
    private let current: Mutex<any ContentFileTree>
    init(_ tree: any ContentFileTree) { current = Mutex(tree) }
    func swap(to tree: any ContentFileTree) { current.withLock { $0 = tree } }
    func entries(inDirectory path: [String], maximumEntries: Int) throws -> [ContentFileTreeEntry] {
        try current.withLock { $0 }.entries(inDirectory: path, maximumEntries: maximumEntries)
    }
    func readFile(at path: [String], maximum: Int) throws -> [UInt8] {
        try current.withLock { $0 }.readFile(at: path, maximum: maximum)
    }
}

/// Fails to read one path, like a provider that loses a connection or a file.
private struct FailingTree: ContentFileTree {
    let base: ContentMemoryFileTree, failing: [String]
    func entries(inDirectory path: [String], maximumEntries: Int) throws -> [ContentFileTreeEntry] {
        try base.entries(inDirectory: path, maximumEntries: maximumEntries)
    }
    func readFile(at path: [String], maximum: Int) throws -> [UInt8] {
        if path == failing { throw ContentError(.readFailed, "the provider could not read this file") }
        return try base.readFile(at: path, maximum: maximum)
    }
}

private func load(_ tree: some ContentFileTree) async throws -> ContentSnapshot {
    try await ContentStore(files: tree).reload()
}

@Suite("Source revisions")
struct SourceRevisionTests {
    @Test("a provider that changes during one load yields a valid, published snapshot that matches neither revision")
    func mixedRevision() async throws {
        let a = try await load(try ContentMemoryFileTree(texts: revisionA))
        let b = try await load(try ContentMemoryFileTree(texts: revisionB))

        // The source is updated in place while the load runs: after items/a.json, everything is revision B.
        let drifting = try DriftingTree(revisionA, revisionB, switchAfter: "items/a.json")
        let store = ContentStore(files: drifting)
        let mixed = try await store.reload()
        #expect(drifting.reads == ["content.json", "schemas/item.schema.json", "items/a.json", "items/b.json",
                                   "transforms/card.jq", "schemas/card.schema.json"])
        #expect(await store.current === mixed)            // atomic publication does not detect the mix

        // Item a keeps its revision A price, but revision B's transform labels it EUR.
        #expect(try mixed.entry("cards", id: "a")?.data == json(#"{"id":"a","price":10,"currency":"EUR"}"#))
        #expect(try mixed.records("cards").map(\.data) != a.records("cards").map(\.data))
        #expect(try mixed.records("cards").map(\.data) != b.records("cards").map(\.data))
        #expect(try mixed.view("cheapest").entries.map(\.id) == ["a", "b"])
        #expect(try b.view("cheapest").entries.map(\.id) == ["b", "a"])
        #expect(mixed.generation != a.generation)
        #expect(mixed.generation != b.generation)
        // The generation is still an exact hash of the bytes that were read: a fixed copy of the mix reproduces it.
        let mixedFiles = revisionA.merging(revisionB.filter { $0.key != "items/a.json" && $0.key != "content.json" && $0.key != "schemas/item.schema.json" }) { $1 }
        #expect(try await load(try ContentMemoryFileTree(texts: mixedFiles)).generation == mixed.generation)
    }

    @Test("a host that captures an immutable tree per load gets exactly one revision while the source changes")
    func capturedRevision() async throws {
        let expectedA = try await load(try ContentMemoryFileTree(texts: revisionA)).generation
        let expectedB = try await load(try ContentMemoryFileTree(texts: revisionB)).generation
        let live = LiveSource(revisionA)

        // The live source moves to revision B during the load; the captured tree does not.
        let first = try await load(CapturedDuringChange(captured: try live.capture(), live: live,
                                                        change: revisionB, when: ["items", "a.json"]))
        #expect(first.generation == expectedA)
        #expect(try first.entry("cards", id: "a")?.data == json(#"{"id":"a","price":10}"#))

        let second = try await load(try live.capture())
        #expect(second.generation == expectedB)
        #expect(try second.view("cheapest").entries.map(\.id) == ["b", "a"])
    }

    @Test("equal files give the same generation through a memory tree, a captured copy, a directory and a stable custom tree")
    func equivalentProviders() async throws {
        let memory = try await load(try ContentMemoryFileTree(texts: revisionA))
        let captured = try await load(try LiveSource(revisionA).capture())
        let custom = try await load(try DriftingTree(revisionA, revisionB, switchAfter: "not/read"))
        let directory = try TempContent(revisionA)
        let onDisk = try await ContentStore(root: directory.url).reload()
        #expect(Set([memory, captured, custom, onDisk].map(\.generation)).count == 1)
    }

    @Test("a provider failure fails the reload with a relative location and keeps the previous generation")
    func providerFailure() async throws {
        let tree = SwappableTree(try ContentMemoryFileTree(texts: revisionA))
        let store = ContentStore(files: tree)
        let first = try await store.reload()

        tree.swap(to: FailingTree(base: try ContentMemoryFileTree(texts: revisionB), failing: ["transforms", "card.jq"]))
        let failure = await #expect(throws: ContentLoadFailure.self) { try await store.reload() }
        #expect(failure?.errors.map(\.code) == [.readFailed])
        #expect(failure?.errors.first?.location?.file == "transforms/card.jq")
        #expect(failure?.errors.first?.collection == "cards")
        #expect(await store.current === first)
    }

    @Test("a generation names content, not a revision number or time: publication follows reload order")
    func publicationOrder() async throws {
        let tree = SwappableTree(try ContentMemoryFileTree(texts: revisionA))
        let store = ContentStore(files: tree)
        let a1 = try await store.reload()
        tree.swap(to: try ContentMemoryFileTree(texts: revisionB))
        let b = try await store.reload()
        tree.swap(to: try ContentMemoryFileTree(texts: revisionA))
        let a2 = try await store.reload()

        #expect(await store.current === a2)            // the latest reload is current, even though it is "older" content
        #expect(a2 !== a1)                              // a new snapshot object ...
        #expect(a2.generation == a1.generation)         // ... with the same generation, because the bytes are the same
        #expect(b.generation != a1.generation)
    }
}
