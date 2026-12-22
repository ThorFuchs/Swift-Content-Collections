@testable import ContentCollections
import Foundation
import JSON
import Testing

// SPEC §4.1 and §10, ADR 0025: a reload may bring its own files. The store's files stay its default.

private let manifest = #"""
{ "version": 1,
  "collections": { "items": { "mode": "records", "sources": [{ "directory": "items" }],
                              "schema": "item.schema.json", "id": { "field": "/id" } } },
  "materializations": { "cards": { "from": "items", "transform": "card.jq", "schema": "card.schema.json" } } }
"""#
private func files(_ price: Int, transform: String = "{id: .id, price: .price}", manifest: String = manifest) -> [String: String] {
    ["content.json": manifest, "item.schema.json": objectSchema, "card.schema.json": objectSchema, "card.jq": transform,
     "items/a.json": "{\"id\":\"a\",\"price\":\(price)}"]
}
private func tree(_ price: Int) throws -> ContentMemoryFileTree { try ContentMemoryFileTree(texts: files(price)) }
private func price(_ snapshot: ContentSnapshot, in collection: String = "cards") throws -> JSON? {
    guard case .value(let price)? = try snapshot.entry(collection, id: "a")?.value(at: "/price") else { return nil }
    return price
}

/// Holds reloads before their publication decision until the test releases them.
private actor Gate {
    private var arrived: Set<Int> = [], arrivals: [Int: CheckedContinuation<Void, Never>] = [:], paused: [Int: CheckedContinuation<Void, Never>] = [:]
    func pause(_ ticket: Int) async {
        await withCheckedContinuation { continuation in
            paused[ticket] = continuation
            arrived.insert(ticket)
            arrivals.removeValue(forKey: ticket)?.resume()
        }
    }
    func arrival(of ticket: Int) async { if !arrived.contains(ticket) { await withCheckedContinuation { arrivals[ticket] = $0 } } }
    func release(_ ticket: Int) { paused.removeValue(forKey: ticket)?.resume() }
}

/// Fails the test if the store reads its own files.
private struct Untouchable: ContentFileTree {
    func entries(inDirectory path: [String], maximumEntries: Int) throws -> [ContentFileTreeEntry] {
        Issue.record("listed \(path)"); return []
    }
    func readFile(at path: [String], maximum: Int) throws -> [UInt8] { Issue.record("read \(path)"); return [] }
}

@Suite("Reload from supplied files")
struct ReloadFilesTests {
    @Test("the supplied tree provides manifest, schemas, sources and transforms; the next reload uses the store's own files")
    func suppliesEveryFile() async throws {
        let isolated = ContentStore(files: Untouchable())
        let alone = try await isolated.reload(files: try tree(7))
        #expect(try price(alone) == 7)

        let store = ContentStore(files: try tree(1))
        let own = try await store.reload()
        let other = files(2, transform: "{id: .id, price: (.price * 10)}",
                          manifest: manifest.replacingOccurrences(of: "\"version\": 1,", with: "\"version\": 1, \"views\": { \"all\": { \"from\": \"cards\" } },"))
        let supplied = try await store.reload(files: try ContentMemoryFileTree(texts: other))
        #expect(try price(supplied) == 20)
        #expect(supplied.viewNames == ["all"])
        #expect(await store.current === supplied)
        let again = try await store.reload()
        #expect(again.generation == own.generation)
        #expect(again.viewNames.isEmpty)
        #expect(await store.current === again)
    }

    @Test("a fixed configuration stays fixed and ignores a manifest in the supplied tree")
    func fixedConfiguration() async throws {
        let configuration = ContentConfiguration(collections: [
            .records("items", sources: [.directory("items")], schema: "item.schema.json", id: .field("/id")),
        ])
        let store = ContentStore(files: try tree(1), configuration: configuration)
        var changed = files(2)
        changed["content.json"] = "not a manifest"
        let snapshot = try await store.reload(files: try ContentMemoryFileTree(texts: changed))
        #expect(snapshot.collectionNames == ["items"])
        #expect(try price(snapshot, in: "items") == 2)
    }

    @Test("equal configuration and bytes give an equal generation, whether the files are the store's or supplied")
    func equalGenerations() async throws {
        let directory = try TempContent(files(3))
        let store = ContentStore(root: directory.url)
        let onDisk = try await store.reload()
        let supplied = try await store.reload(files: try tree(3))
        #expect(supplied.generation == onDisk.generation)
        #expect(supplied !== onDisk)
        let changed = try await store.reload(files: try tree(4))
        #expect(changed.generation != onDisk.generation)
        // Back to the first content: an earlier generation, published later.
        let back = try await store.reload(files: try tree(3))
        #expect(back.generation == onDisk.generation)
        #expect(await store.current === back)
    }

    @Test("an older reload that completes late returns its candidate but does not replace the newer one")
    func lateCompletion() async throws {
        let gate = Gate()
        let store = ContentStore(files: try tree(1)) { ticket in if ticket == 2 { await gate.pause(ticket) } }
        try await store.reload()
        var published = await store.snapshots().makeAsyncIterator()
        _ = await published.next()
        let older = Task { try await store.reload(files: try tree(2)) }
        await gate.arrival(of: 2)
        let newer = try await store.reload(files: try tree(3))
        await gate.release(2)
        let superseded = try await older.value
        #expect(try price(superseded) == 2)
        #expect(await store.current === newer)
        // The stream saw the newer snapshot; the superseded candidate was never published.
        #expect(await published.next() === newer)
        let last = try await store.reload()
        #expect(await published.next() === last)
    }

    @Test("supplied files and the store's own files share one order")
    func mixedOrder() async throws {
        let gate = Gate()
        let store = ContentStore(files: try tree(1)) { ticket in if ticket == 1 { await gate.pause(ticket) } }
        let own = Task { try await store.reload() }
        await gate.arrival(of: 1)
        let supplied = try await store.reload(files: try tree(2))
        await gate.release(1)
        _ = try await own.value
        #expect(await store.current === supplied)
    }

    @Test("a failed or cancelled supplied reload publishes nothing and does not stop an older one")
    func failureAndCancellation() async throws {
        let gate = Gate()
        let store = ContentStore(files: try tree(1)) { ticket in if ticket == 2 || ticket == 4 { await gate.pause(ticket) } }
        let first = try await store.reload()
        let older = Task { try await store.reload(files: try tree(2)) }
        await gate.arrival(of: 2)
        let broken = try ContentMemoryFileTree(texts: files(3, transform: "["))
        let failure = await #expect(throws: ContentLoadFailure.self) { try await store.reload(files: broken) }
        #expect(failure?.errors.first?.location?.file == "card.jq")
        #expect(await store.current === first)
        await gate.release(2)
        let second = try await older.value
        #expect(await store.current === second)

        let cancelled = Task { try await store.reload(files: try tree(4)) }
        await gate.arrival(of: 4)
        cancelled.cancel()
        await gate.release(4)
        await #expect(throws: CancellationError.self) { try await cancelled.value }
        #expect(await store.current === second)
        #expect(try price(first) == 1)
    }

    @Test("a supplied tree without the manifest fails; the store does not fall back to its own")
    func noFallback() async throws {
        let store = ContentStore(files: try tree(1))
        let first = try await store.reload()
        for missing in ["content.json", "item.schema.json", "card.schema.json", "card.jq", "items/a.json"] {
            let incomplete = try ContentMemoryFileTree(texts: files(2).filter { $0.key != missing })
            await #expect(throws: ContentLoadFailure.self) { try await store.reload(files: incomplete) }
        }
        #expect(await store.current === first)
    }
}
