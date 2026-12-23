import BlogRecords
import BuiltBlogRecords
import ContentCollections
import ContentDatabase
import Foundation
import SQLiteContent
import SQLiteSwift
import SQLSQLiteAdapter
import Testing

/// SQL written by hand for this comparison. It shares nothing with the builder's output but the meaning.
private enum Reference {
    static let authors = "select slug, name, website, email, withdrawn from authors order by slug"
    static let posts = """
        select slug, title, date, author, tags, draft, withdrawn, view_count as "viewCount", editor_note as "editorNote"
        from posts where date >= ? and date <= ? order by position, slug
        """
    static func postsQuery(_ first: String, _ last: String) -> RecordQuery {
        RecordQuery("posts", file: "records/posts.json", sql: posts, bindings: [bytes(first), bytes(last)],
                    columns: BlogRecords.postColumns, tables: ["posts"])
    }
}

private func bytes(_ text: String) -> SQLiteRawValue { .text(Array(text.utf8)) }

/// An empty blog database that is removed after the test.
private func withEditor(_ changes: [ContentDatabase.Change], _ body: (ContentDatabase) async throws -> Void) async throws {
    let url = FileManager.default.temporaryDirectory.appendingPathComponent("built-records-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: url) }
    let editor = try await ContentDatabase.open(path: url.appendingPathComponent("blog.sqlite").path)
    try await editor.commit(revision: "r1", files: BlogRecords.files, changes: changes)
    do { try await body(editor) } catch { await editor.close(); throw error }
    await editor.close()
}

private func load(_ queries: [RecordQuery], _ editor: ContentDatabase) async throws -> ContentSnapshot {
    let files = try await ContentCapture(queries: queries).capture(from: editor.database).files
    return try await ContentLoader(files: files, configuration: .manifest(files: files, formats: .standard)).load()
}

@Suite struct BuiltBlogRecordsTests {
    /// Three posts share a position, so only the slug orders them. "e\u{301}" and "\u{E9}" are different bytes.
    static let changes: [ContentDatabase.Change] = [
        .author("ada", "Ada Lovelace", website: "https://example.org/ada"), .author("grace", "Gra\u{308}ce \u{1F600}", email: "g@example.org"),
        .tag("swift", "Swift"),
        .post("b", "Second", date: "2026-11-02", author: "ada", tags: #"["swift"]"#, position: 1, viewCount: 9_007_199_254_740_993),
        .post("a", "First", date: "2026-11-02", author: "ada", position: 1, viewCount: .max),
        .post("0c", "Gr\u{FC}\u{DF}e \u{6771}\u{4EAC} 'quoted'", date: "2026-11-03", author: "grace", position: 1, draft: true, editorNote: ""),
        .post("cafe\u{301}", "decomposed", date: "2026-11-04", author: "grace", position: 0),
        .post("caf\u{E9}", "composed", date: "2026-11-04", author: "grace", position: 0),
        .post("old", "Outside the range", date: "2025-01-01", author: "ada", position: -1),
    ]

    @Test func sameRawRows() async throws {
        try await withEditor(Self.changes) { editor in
            let builtPosts = try BuiltBlogRecords.postsStatement(from: "2026-01-01", until: "2026-12-31")
            let builtAuthors = try BuiltBlogRecords.authors()
            #expect(builtPosts.bindings == [bytes("2026-01-01"), bytes("2026-12-31")])
            #expect(builtAuthors.bindings.isEmpty)
            let (posts, authors, postsReference, authorsReference) = try await editor.database.read { (tx) throws(SQLiteError) in
                (try builtPosts.query(in: tx), try tx.queryRaw(builtAuthors.sql),
                 try tx.queryRaw(Reference.posts, [bytes("2026-01-01"), bytes("2026-12-31")]), try tx.queryRaw(Reference.authors))
            }
            // `SQLiteRawRow` compares labels, storage classes and exact bytes.
            #expect(posts == postsReference && authors == authorsReference)
            #expect(posts.map { $0.values[0] } == ["cafe\u{301}", "caf\u{E9}", "0c", "a", "b"].map(bytes))
            #expect(posts.map { $0.values[7] } == [.null, .null, .null, .integer(.max), .integer(9_007_199_254_740_993)])
            #expect(authors.count == 2)
        }
    }

    @Test func sameProjectionAndSnapshot() async throws {
        // Without the two canonically equivalent slugs, which a content collection refuses as one ID.
        let changes = Self.changes.enumerated().filter { $0.offset != 6 }.map(\.element)
        try await withEditor(changes) { editor in
            let built = [try BuiltBlogRecords.authors(), BlogRecords.tags, try BuiltBlogRecords.posts(from: "2026-01-01", until: "2026-12-31")]
            let reference = [
                RecordQuery("authors", file: "records/authors.json", sql: Reference.authors, columns: BlogRecords.authors.columns, tables: ["authors"]),
                BlogRecords.tags, Reference.postsQuery("2026-01-01", "2026-12-31"),
            ]
            let first = ContentCapture(queries: built), second = ContentCapture(queries: reference)
            let (a, b) = try await editor.database.read { (tx) throws(SQLiteError) in (try first.read(tx), try second.read(tx)) }
            for (query, (x, y)) in zip(built, zip(a.records, b.records)) {
                #expect(try query.project(x) == query.project(y), "\(query.name)")
            }
            let one = try await load(built, editor), other = try await load(reference, editor)
            #expect(one.generation == other.generation)
            #expect(try one.records("articles").map(\.data) == other.records("articles").map(\.data))
            #expect(try one.records("posts").count == 4)
        }
    }

    @Test func noMatchIsEmptyAndAnErrorIsNot() async throws {
        try await withEditor(Self.changes) { editor in
            let none = try BuiltBlogRecords.posts(from: "2030-01-01", until: "2030-12-31")
            #expect(try await load([try BuiltBlogRecords.authors(), BlogRecords.tags, none], editor).records("posts").isEmpty)
            try await editor.database.write { (tx) throws(SQLiteError) in try tx.execute("ALTER TABLE posts RENAME COLUMN view_count TO views") }
            for query in [none, Reference.postsQuery("2030-01-01", "2030-12-31")] {
                do {
                    _ = try await ContentCapture(queries: [query]).capture(from: editor.database)
                    Issue.record("a query that cannot run must not look empty")
                } catch let error as ContentError { #expect(error.code == .readFailed && error.message.contains("'posts'")) }
            }
        }
    }

    @Test func missingAuthor() async throws {
        try await withEditor(Self.changes + [.post("engines", "Engines", date: "2026-11-05", author: "charles")]) { editor in
            for posts in [try BuiltBlogRecords.posts(from: "2026-11-05", until: "2026-11-05"), Reference.postsQuery("2026-11-05", "2026-11-05")] {
                do {
                    _ = try await load([try BuiltBlogRecords.authors(), BlogRecords.tags, posts], editor)
                    Issue.record("the author does not exist")
                } catch let failure as ContentLoadFailure { #expect(failure.errors.map(\.code) == [.danglingReference]) }
            }
        }
    }

    @Test func limitsAndCancellation() async throws {
        try await withEditor(Self.changes) { editor in
            let posts = try BuiltBlogRecords.posts(from: "2026-01-01", until: "2026-12-31")
            do {
                _ = try await ContentCapture(limits: CaptureLimits(maxRecords: 4), queries: [posts]).capture(from: editor.database)
                Issue.record("5 rows exceed the limit of 4")
            } catch let error as ContentError { #expect(error.code == .limitExceeded) }

            // Cancelled inside the caller's transaction, before the adapter runs the query.
            // The body runs on SQLite's own thread, where `Task.isCancelled` is always false.
            let (started, start) = AsyncStream<Void>.makeStream(), isCancelled = DispatchSemaphore(value: 0)
            let query = try BuiltBlogRecords.postsStatement(from: "2026-01-01", until: "2026-12-31")
            let running = Task {
                try await editor.database.read { (tx) throws(SQLiteError) in
                    start.yield()
                    _ = isCancelled.wait(timeout: .now() + 20)
                    return try query.query(in: tx).count
                }
            }
            for await _ in started { break }
            running.cancel()
            isCancelled.signal()
            do { _ = try await running.value; Issue.record("the read was cancelled") }
            catch let error as SQLiteError { #expect(error.code == .interrupted) }
        }
    }
}
