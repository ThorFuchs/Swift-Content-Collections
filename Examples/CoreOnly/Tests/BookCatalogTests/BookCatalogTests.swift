import BookCatalog
import ContentCollections
import Testing

@Suite("Native book catalog")
struct BookCatalogTests {
    @Test("one snapshot answers the document, records, an ID lookup, a reference and an ordered view")
    func firstGeneration() async throws {
        let snapshot = try await ContentStore(files: RevisionedSource(try CatalogContent.revision1())).reload()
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
        let source = RevisionedSource(try CatalogContent.revision1())
        let store = ContentStore(files: source)
        let first = try await store.reload()

        source.publish(try CatalogContent.revision2())
        let failure = await #expect(throws: ContentLoadFailure.self) { try await store.reload() }
        #expect(failure?.errors.map(\.code) == [.danglingReference])
        #expect(failure?.errors.first?.collection == "books")
        #expect(failure?.errors.first?.location == ContentLocation(file: "books.json", line: 3, index: 3))
        #expect(failure?.errors.first?.pointer == "/author")
        #expect(await store.current === first)

        source.publish(try CatalogContent.revision3())
        let third = try await store.reload()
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
        let source = RevisionedSource(try CatalogContent.revision1())
        let store = ContentStore(files: source)
        let first = try await store.reload()
        var iterator = await store.snapshots().makeAsyncIterator()
        #expect(await iterator.next() === first)

        source.publish(try CatalogContent.revision2())
        await #expect(throws: ContentLoadFailure.self) { try await store.reload() }
        // A late subscriber also starts with the generation that was current before the failure.
        var late = await store.snapshots().makeAsyncIterator()
        #expect(await late.next() === first)

        source.publish(try CatalogContent.revision3())
        let third = try await store.reload()
        // The stream buffers only the newest snapshot, so this awaits no timing: it is already there.
        #expect(await iterator.next() === third)
        #expect(await late.next() === third)
    }
}
