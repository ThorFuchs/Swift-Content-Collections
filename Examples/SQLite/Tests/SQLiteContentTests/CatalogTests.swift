import BookCatalog
import CatalogRecords
import ContentCollections
import ContentDatabase
import Foundation
import SQLiteContent
import SQLiteSwift
import Testing

@Suite struct CatalogTests {
    static let first: [ContentDatabase.Change] = [
        .author("ann", "Ann Example", email: "PRIVATE"), .author("bo", "Bo Sample"),
        .book("b1", "Tables and Trees", author: "ann", year: 2021, shelfNote: "PRIVATE"),
        .book("b2", "Small Snapshots", author: "bo", year: 2019), .book("b3", "Atomic Updates", author: "ann", year: 2019),
    ]

    /// The same catalog as files and as rows: equal pages, although the sources and generations differ.
    @Test func sameCatalogAsFiles() async throws {
        let scratch = try Scratch(), editor = try await ContentDatabase.open(path: scratch.path("c.sqlite"))
        try await editor.commit(revision: "r1", files: CatalogRecords.files, changes: Self.first)
        let fromRows = try await CatalogHost { try await CatalogRecords.capture.capture(from: editor.database).files }.refresh()
        let fromFiles = try await CatalogHost { try CatalogContent.revision1() }.refresh()
        #expect(try CatalogPage(fromRows) == CatalogPage(fromFiles))
        #expect(try fromRows.records("authors").map(\.data) == fromFiles.records("authors").map(\.data))
        #expect(fromRows.generation != fromFiles.generation)
        for name in ["site", "authors", "books"] {
            let entries = name == "site" ? [try fromRows.document(name)] : Array(try fromRows.records(name))
            #expect(!entries.contains { "\($0.data)".contains("PRIVATE") })
        }
        await editor.close()
    }

    @Test func emptyCollectionsAndStableOrder() async throws {
        let scratch = try Scratch(), editor = try await ContentDatabase.open(path: scratch.path("c.sqlite"))
        let host = try CatalogHost { try await CatalogRecords.capture.capture(from: editor.database).files }
        try await editor.commit(revision: "r0", files: CatalogRecords.files)
        let empty = try await host.refresh()
        #expect(try empty.records("books").isEmpty && empty.records("authors").isEmpty && empty.view("byYear").entries.isEmpty)
        // Rows written in another order, one of them twice, give the same order and generation.
        try await editor.commit(revision: "r1", changes: Self.first)
        let one = try await host.refresh()
        #expect(try one.records("books").map(\.id) == ["b2", "b3", "b1"])
        #expect(try one.view("byYear").entries.map(\.id) == ["b3", "b2", "b1"])
        try await editor.commit(revision: "r2", changes: [.init("DELETE FROM books"), .init("DELETE FROM authors")] + Self.first.reversed() + [Self.first[3]])
        #expect(try await host.refresh().generation == one.generation)
        await editor.close()
    }

    /// The first refresh has captured r1 and is held back while r2 is committed and the second refresh is requested.
    @Test func lateCapture() async throws {
        let scratch = try Scratch(), editor = try await ContentDatabase.open(path: scratch.path("c.sqlite"))
        try await editor.commit(revision: "r1", files: CatalogRecords.files, changes: Self.first)
        let captured = AsyncStream<Void>.makeStream(), release = AsyncStream<Void>.makeStream()
        let host = try CatalogHost {
            let files = try await CatalogRecords.capture.capture(from: editor.database).files
            captured.continuation.yield()
            for await _ in release.stream { break }
            return files
        }
        let older = Task { try await host.refresh() }
        for await _ in captured.stream { break }
        try await editor.commit(revision: "r2", changes: [.init("DELETE FROM books WHERE id = 'b1'")])
        let newer = Task { try await host.refresh() }
        release.continuation.finish()
        let first = try await older.value, second = try await newer.value
        #expect(try first.records("books").count == 3 && second.records("books").count == 2)
        #expect(await host.store.current === second)
        await editor.close()
    }

    @Test func failedLimitAndCancellationKeepTheCatalog() async throws {
        let scratch = try Scratch(), editor = try await ContentDatabase.open(path: scratch.path("c.sqlite"))
        try await editor.commit(revision: "r1", files: CatalogRecords.files, changes: Self.first)
        let store = ContentStore(files: try ContentMemoryFileTree([:]))
        let first = try await store.reload(files: try await CatalogRecords.capture.capture(from: editor.database).files)
        var limited = CatalogRecords.capture
        limited.limits.maxRecords = 4
        let error = await contentError { [limited] in _ = try await store.reload(files: try await limited.capture(from: editor.database).files) }
        #expect(error?.code == .limitExceeded)
        let cancelled = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            return try await store.reload(files: try await CatalogRecords.capture.capture(from: editor.database).files)
        }
        await #expect(throws: CancellationError.self) { _ = try await cancelled.value }
        #expect(await store.current === first)
        await editor.close()
    }
}
