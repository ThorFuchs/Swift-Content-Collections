import BookCatalog
import ContentCollections
import Foundation
import Synchronization
import Testing

@Suite("Native book catalog")
struct BookCatalogTests {
    @Test("one snapshot answers the document, records, an ID lookup, a reference and an ordered view")
    func firstGeneration() async throws {
        let snapshot = try await ContentStore(files: try CatalogContent.revision1()).reload()
        let page = try CatalogPage(snapshot)
        #expect(page.title == "Example Library")
        #expect(page.authors.map(\.slug) == ["ann", "bo"])
        #expect(page.booksByYear == [
            "2019 Atomic Updates (Ann Example)",
            "2019 Small Snapshots (Bo Sample)",
            "2021 Tables and Trees (Ann Example)",
        ])
        #expect(page.lookup == "b2: Small Snapshots by Bo Sample")
    }

    @Test("a dangling reference fails the reload and keeps the last generation; the fix publishes a new one")
    func failedReloadAndRecovery() async throws {
        let store = ContentStore(files: try CatalogContent.revision1())
        let first = try await store.reload()

        let failure = await #expect(throws: ContentLoadFailure.self) { try await store.reload(files: try CatalogContent.revision2()) }
        #expect(failure?.errors.map(\.code) == [.danglingReference])
        #expect(failure?.errors.first?.collection == "books")
        #expect(failure?.errors.first?.location == ContentLocation(file: "books.json", line: 3, index: 3))
        #expect(failure?.errors.first?.pointer == "/author")
        #expect(await store.current === first)

        let third = try await store.reload(files: try CatalogContent.revision3())
        #expect(await store.current === third)
        #expect(third.generation != first.generation)
        #expect(try CatalogPage(third).booksByYear.contains("2020 Recovering Gracefully (Cy Placeholder)"))

        // The first snapshot is immutable and still answers exactly as before.
        #expect(try CatalogPage(first) == CatalogPage(await ContentStore(files: try CatalogContent.revision1()).reload()))
        #expect(try first.entry("books", id: "b4") == nil)
    }

    @Test("the same revision loads to the same generation")
    func deterministicGeneration() async throws {
        let a = try await ContentStore(files: try CatalogContent.revision3()).reload()
        let b = try await ContentStore(files: try CatalogContent.revision3()).reload()
        #expect(a.generation == b.generation)
    }

    @Test("a subscriber starts with the current generation and next receives the recovered one")
    func snapshotsStream() async throws {
        let store = ContentStore(files: try CatalogContent.revision1())
        let first = try await store.reload()
        var iterator = await store.snapshots().makeAsyncIterator()
        #expect(await iterator.next() === first)

        await #expect(throws: ContentLoadFailure.self) { try await store.reload(files: try CatalogContent.revision2()) }
        // A late subscriber also starts with the generation that was current before the failure.
        var late = await store.snapshots().makeAsyncIterator()
        #expect(await late.next() === first)

        let third = try await store.reload(files: try CatalogContent.revision3())
        // The stream buffers only the newest snapshot, so this awaits no timing: it is already there.
        #expect(await iterator.next() === third)
        #expect(await late.next() === third)
    }

    @Test("overlapping refreshes capture and publish one after the other, so an older capture cannot arrive late")
    func serializedCaptures() async throws {
        let gate = Gate(), log = Mutex<[String]>([]), captures = Mutex(0)
        let trees = [try CatalogContent.revision1(), try CatalogContent.revision3()]
        let host = try CatalogHost {
            let number = captures.withLock { $0 += 1; return $0 }
            log.withLock { $0.append("capture \(number) starts") }
            if number == 1 { await gate.pause() }
            log.withLock { $0.append("capture \(number) ends") }
            return trees[number - 1]
        }
        let older = Task { try await host.refresh() }
        await gate.arrival()                       // the older capture is under way and suspended
        let newer = Task { try await host.refresh() }
        await gate.release()
        let first = try await older.value, second = try await newer.value
        #expect(log.withLock { $0 } == ["capture 1 starts", "capture 1 ends", "capture 2 starts", "capture 2 ends"])
        #expect(await host.store.current === second)
        #expect(try second.entry("books", id: "b4") != nil)
        #expect(try first.entry("books", id: "b4") == nil)
    }

    @Test("without that order the store publishes an older capture that arrives late; it cannot know its age")
    func lateCaptureWithoutHostOrder() async throws {
        let gate = Gate()
        let store = ContentStore(files: try ContentMemoryFileTree([:]))
        let older = Task {
            let captured = try CatalogContent.revision1()
            await gate.pause()                     // the copy exists, but its owner is slow to hand it over
            return try await store.reload(files: captured)
        }
        await gate.arrival()
        let newer = try await store.reload(files: try CatalogContent.revision3())
        #expect(await store.current === newer)
        await gate.release()
        let late = try await older.value
        #expect(await store.current === late)      // the older content is current again
    }

    @Test("exact prices and large integers reach the typed model; a price as text is refused and the prices stay")
    func exactPrices() async throws {
        struct Product: Decodable, Equatable { let sku: String, price: Decimal, stock: Int64 }
        func tree(_ price: String) throws -> ContentMemoryFileTree {
            try ContentMemoryFileTree(texts: [
                "content.json": #"""
                    {"version":1,"collections":{"products":{"mode":"records","sources":[{"file":"products.json"}],
                     "format":{"json":{"layout":"array"}},"schema":"product.json","id":{"field":"/sku"}}}}
                    """#,
                "product.json": #"""
                    {"$schema":"https://json-schema.org/draft/2020-12/schema","type":"object","required":["sku","price","stock"],
                     "properties":{"sku":{"type":"string"},"price":{"type":"number"},"stock":{"type":"integer"}}}
                    """#,
                "products.json": #"[{"sku":"A-1","price":\#(price),"stock":9007199254740993}]"#,
            ])
        }
        // The stock and the last price are values that a detour through Double would change.
        let trees = Mutex([try tree("19.90"), try tree(#""19.90""#), try tree("12345678901234567.89")])
        let host = try CatalogHost { trees.withLock { $0.removeFirst() } }
        func product(_ snapshot: ContentSnapshot) throws -> Product? { try snapshot.entry("products", id: "A-1")?.decode(Product.self) }

        let first = try await host.refresh()
        #expect(try product(first) == Product(sku: "A-1", price: Decimal(string: "19.90")!, stock: 9_007_199_254_740_993))
        let failure = await #expect(throws: ContentLoadFailure.self) { try await host.refresh() }
        #expect(failure?.errors.map(\.code) == [.schemaViolation])
        #expect(failure?.errors.first?.pointer == "/price")
        #expect(await host.store.current === first)
        let third = try await host.refresh()
        #expect(try product(third)?.price == Decimal(string: "12345678901234567.89")!)
    }

    @Test("a cancelled or failed refresh keeps the current snapshot and lets the next one run")
    func cancellationAndFailure() async throws {
        struct Unavailable: Error {}
        let gate = Gate(), captures = Mutex(0)
        let trees = [try CatalogContent.revision1(), try CatalogContent.revision3()]
        let host = try CatalogHost {
            switch captures.withLock({ $0 += 1; return $0 }) {
            case 1: return trees[0]
            case 2: await gate.pause(); return trees[1]
            case 3: throw Unavailable()
            default: return trees[1]
            }
        }
        let first = try await host.refresh()
        let cancelled = Task { try await host.refresh() }
        await gate.arrival()
        cancelled.cancel()
        await gate.release()
        await #expect(throws: CancellationError.self) { try await cancelled.value }
        await #expect(throws: Unavailable.self) { try await host.refresh() }
        #expect(await host.store.current === first)
        let last = try await host.refresh()
        #expect(await host.store.current === last)
    }
}

/// Holds one task at a known point until the test releases it; no sleeps.
private actor Gate {
    private var hasArrived = false, isReleased = false
    private var arrivalWaiter: CheckedContinuation<Void, Never>?, paused: CheckedContinuation<Void, Never>?
    func pause() async {
        hasArrived = true
        arrivalWaiter?.resume(); arrivalWaiter = nil
        if !isReleased { await withCheckedContinuation { paused = $0 } }
    }
    func arrival() async { if !hasArrived { await withCheckedContinuation { arrivalWaiter = $0 } } }
    func release() { isReleased = true; paused?.resume(); paused = nil }
}
