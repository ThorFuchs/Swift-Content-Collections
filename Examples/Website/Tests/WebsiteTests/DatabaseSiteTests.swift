@testable import Website
import BlogImport
import ContentCollections
import ContentDatabase
import EditorialFixture
import Foundation
import Testing

/// The Blog project with authors and tags in tables and all other files as resources of the same database.
@Suite("Site from a content database")
struct DatabaseSiteTests {
    private static let expected = EditorialFixture.blogDirectory.appendingPathComponent("../expected-materialized.html").standardizedFileURL

    private func withDatabase(_ files: [String: String], _ body: (String, ContentDatabase) async throws -> Void) async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("website-db-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let path = directory.appendingPathComponent("blog.sqlite").path
        let editor = try await ContentDatabase.open(path: path)
        try await BlogImport.commit(files, revision: "r1", to: editor, formats: contentFormats)
        do { try await body(path, editor) } catch { await editor.close(); throw error }
        await editor.close()
    }

    @Test("prepared data and HTML equal the file-based site, also after the database is gone")
    func sameOutputAsFiles() async throws {
        try await withDatabase(try EditorialFixture.blogFiles()) { path, editor in
            let site = Site(database: path), files = Site(root: EditorialFixture.blogDirectory)
            await site.refresh(); await files.refresh()
            #expect(await site.failure == nil)
            let fromRows = try #require(await site.current), fromFiles = try #require(await files.current)
            await editor.close()
            for suffix in ["", "-wal", "-shm"] { try? FileManager.default.removeItem(atPath: path + suffix) }
            #expect(!FileManager.default.fileExists(atPath: path))
            let html = try await fromRows.renderArticles()
            #expect(html == (try String(contentsOf: Self.expected, encoding: .utf8)))
            #expect(html.utf8.count == 781)
            for name in ["posts", "authors", "articles"] {
                #expect(try fromRows.snapshot.records(name).map(\.data) == fromFiles.snapshot.records(name).map(\.data))
            }
        }
    }

    @Test("private rows and columns stay out of every page")
    func noPrivateValue() async throws {
        try await withDatabase(try EditorialFixture.files()) { path, _ in
            let site = Site(database: path, templates: try loadTemplates())
            await site.refresh()
            let generation = try #require(await site.current)
            #expect(try await !generation.render("index").contains(EditorialFixture.marker))
            #expect(try await !generation.renderArticles().contains(EditorialFixture.marker))
            #expect(generation.liquid.entry("posts", id: "release") == nil && generation.liquid.entry("authors", id: "eve") == nil)
        }
    }

    @Test("a withdrawal takes effect with the next refresh; a failed refresh keeps only what is still allowed")
    func withdrawalAndFailure() async throws {
        try await withDatabase(try EditorialFixture.blogFiles()) { path, editor in
            let site = Site(database: path)
            await site.refresh()
            let first = try #require(await site.current)
            let schema = Array(try EditorialFixture.blogFiles()["schemas/post.schema.json"]!.utf8)

            // A broken schema does not change who may be shown.
            try await editor.commit(revision: "r2", files: ["schemas/post.schema.json": Array("{".utf8)])
            await site.refresh()
            #expect(await site.failure != nil)
            #expect(await site.current?.snapshot.generation == first.snapshot.generation)

            // The same broken schema and a withdrawn tag: the old output shows the tag, so it has to go.
            try await editor.commit(revision: "r3", changes: [.tag("content", "Content", withdrawn: true)])
            await site.refresh()
            #expect(await site.current == nil)

            // Repaired: the tag is gone from the posts that used it.
            try await editor.commit(revision: "r4", files: ["schemas/post.schema.json": schema])
            await site.refresh()
            let repaired = try #require(await site.current)
            #expect(repaired.liquid.entry("tags", id: "content") == nil)
            #expect(try await !repaired.renderArticles().contains("Content;"))

            // Without its required author a post cannot be shown.
            try await editor.commit(revision: "r5", changes: [.author("grace", "Grace Hopper", withdrawn: true)])
            await site.refresh()
            #expect(await site.current == nil)
        }
    }

    @Test("an unreadable database leaves the permissions unknown, so nothing is served")
    func missingDatabase() async throws {
        try await withDatabase(try EditorialFixture.blogFiles()) { path, editor in
            let site = Site(database: path)
            await site.refresh()
            #expect(await site.current != nil)
            await editor.close()
            for suffix in ["", "-wal", "-shm"] { try? FileManager.default.removeItem(atPath: path + suffix) }
            await site.refresh()
            #expect(await site.current == nil)
            #expect(await site.failure?.contains(path) == false)
        }
    }

    @Test("a capture from before a withdrawal that arrives late does not bring the record back")
    func lateCapture() async throws {
        try await withDatabase(try EditorialFixture.blogFiles()) { _, editor in
            let captured = AsyncStream<Void>.makeStream(), release = AsyncStream<Void>.makeStream(), calls = Counter()
            let site = Site(capture: {
                let files = try await BlogImport.capture.capture(from: editor.database).files
                if await calls.next() == 1 {
                    captured.continuation.yield()
                    for await _ in release.stream { break }
                }
                return files
            })
            let older = Task { await site.refresh() }
            for await _ in captured.stream { break }
            try await editor.commit(revision: "r2", changes: [.tag("swift", "Swift", withdrawn: true)])
            await site.refresh()
            let newer = try #require(await site.current)
            release.continuation.finish()
            await older.value
            #expect(await site.current?.snapshot.generation == newer.snapshot.generation)
            #expect(await site.current?.liquid.entry("tags", id: "swift") == nil)
        }
    }
}

private actor Counter {
    private var value = 0
    func next() -> Int { value += 1; return value }
}
