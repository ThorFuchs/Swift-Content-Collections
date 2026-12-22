import BlogPublication
import BlogRecords
import ContentCollections
import ContentCollectionsCSV
import ContentDatabase
import EditorialFixture
import Foundation
import JSON
@testable import SQLiteContent
import SQLiteSwift
import Testing

private func openEditor(_ scratch: Scratch) async throws -> ContentDatabase { try await .open(path: scratch.path("blog.sqlite")) }

private func load(_ capture: ContentCapture, _ editor: ContentDatabase) async throws -> ContentSnapshot {
    let files = try await capture.capture(from: editor.database).files
    return try await ContentLoader(files: files, configuration: .manifest(files: files, formats: .standard)).load()
}

private func row(_ values: [(String, SQLiteRawValue)]) -> SQLiteRawRow { SQLiteRawRow(columnNames: values.map(\.0), values: values.map(\.1)) }

@Suite struct ProjectionTests {
    static let query = RecordQuery("sample", file: "records/sample.json", sql: "", columns: [
        .init("id", .text), .init("count", .integer), .init("flag", .boolean), .init("extra", .json), .init("note", .text, ifNull: .omit),
    ], tables: [])
    static let good: [(String, SQLiteRawValue)] = [("id", text("007")), ("count", .integer(9_007_199_254_740_993)), ("flag", .integer(1)),
                                                   ("extra", text(#"{"price":12.00,"big":1e400}"#)), ("note", .null)]

    private func project(_ changes: [String: SQLiteRawValue]) throws -> String {
        String(decoding: try Self.query.project([row(Self.good.map { ($0.0, changes[$0.0] ?? $0.1) })]), as: UTF8.self)
    }

    @Test func exactValues() throws {
        #expect(try project([:]) == "[\n" + #"{"id":"007","count":9007199254740993,"flag":true,"extra":{"price":12.00,"big":1e400}}"# + "\n]\n")
        #expect(try project(["count": .integer(.min), "note": text("caf\u{E9} \u{1F600} \"q\"\n")]).contains(#""count":-9223372036854775808"#))
        #expect(try project(["count": .integer(.max)]).contains(#""count":9223372036854775807"#))
        // TEXT that looks like JSON stays text unless the column is declared as JSON.
        #expect(try project(["note": text("[1]")]).contains(#""note":"[1]""#))
    }

    @Test func nullAndAbsent() throws {
        // `count` keeps SQL NULL as null; `note` was declared to be left out. A JSON null in the text is a value.
        let output = try project(["count": .null, "extra": text("null")])
        #expect(output.contains(#""count":null"#) && output.contains(#""extra":null"#) && !output.contains("note"))
        #expect(try Self.query.project([]) == Array("[]\n".utf8))
    }

    static let refused: [(column: String, value: SQLiteRawValue)] = [
        ("id", .integer(7)), ("id", .blob([0x61])), ("id", .text([0xFF])), ("id", .text([0xED, 0xA0, 0x80])),
        ("count", text("7")), ("count", .real(7)), ("flag", .integer(2)), ("flag", text("true")),
        ("extra", .real(1.5)), ("extra", .integer(1)), ("extra", .blob(Array("{}".utf8))), ("extra", text("")), ("extra", text("{")),
        ("extra", text("1,50")), ("extra", text(#"{"a":1,"a":2}"#)), ("extra", text("NaN")), ("extra", .text([0x22, 0xFF, 0x22])),
        ("note", .blob([1])),
    ]

    @Test(arguments: refused.indices) func refusesOtherKinds(_ index: Int) async throws {
        let (column, value) = Self.refused[index]
        let good = row(Self.good), bad = row(Self.good.map { ($0.0, $0.0 == column ? value : $0.1) })
        let error = await contentError { _ = try Self.query.project([good, bad]) }
        #expect(error?.code == .decode)
        #expect(error?.location == ContentLocation(file: "records/sample.json", index: 1))
        #expect(error?.pointer == "/\(column)")
        #expect(error?.message.contains("'sample'") == true)
    }

    @Test func columnsMustMatchTheDeclaration() async throws {
        let wrong: [[(String, SQLiteRawValue)]] = [
            Array(Self.good.dropLast()), Self.good + [("more", .null)], [Self.good[1], Self.good[0]] + Self.good[2...],
            [("ID", text("007"))] + Self.good.dropFirst(),
        ]
        for values in wrong {
            #expect(await contentError { _ = try Self.query.project([row(values)]) }?.code == .configuration)
        }
        // Two columns with one name are refused even without rows.
        let twice = RecordQuery("twice", file: "x.json", sql: "", columns: [.init("a", .text), .init("a", .integer)], tables: [])
        #expect(await contentError { _ = try twice.project([]) }?.code == .configuration)
    }

    @Test func errorsContainNoValues() async throws {
        let secret = "secret-value"
        for (column, value) in [("count", text(secret)), ("extra", text(secret)), ("extra", text("{\"\(secret)\":1,\"\(secret)\":2}"))] {
            let bad = row(Self.good.map { ($0.0, $0.0 == column ? value : $0.1) })
            #expect(await contentError { _ = try Self.query.project([bad]) }?.description.contains(secret) == false)
        }
    }
}

@Suite struct RecordCaptureTests {
    static let base: [ContentDatabase.Change] = [
        .author("ada", "Ada Lovelace", website: "https://example.org/ada"), .tag("swift", "Swift"),
        .post("007", "Bond", date: "2026-11-02", author: "ada", tags: #"["swift"]"#, viewCount: 9_007_199_254_740_993),
        .post("7", "Seven", date: "2026-11-01", author: "ada"),
    ]

    /// Every declared shape against a filled table, through a source that may read only the declared tables.
    @Test func declaredShapesAndConfinement() async throws {
        let scratch = try Scratch(), editor = try await openEditor(scratch)
        try await editor.commit(revision: "r1", files: BlogRecords.files, changes: Self.base + [.product("A-1", "Pen", price: "1.10", stock: 1, note: "n")])
        let capture = ContentCapture(queries: BlogRecords.capture().queries + [BlogRecords.products])
        let captured = try await capture.capture(contentsOf: scratch.path("blog.sqlite"), mode: .live)
        for query in capture.queries {
            let bytes = try captured.files.readFile(at: query.file.split(separator: "/").map(String.init), maximum: .max)
            #expect(bytes.count > 10, "\(query.name)")
        }
        let undeclared = RecordQuery("undeclared", file: "x.json", sql: "SELECT slug FROM posts ORDER BY slug", columns: [.init("slug", .text)], tables: [])
        let error = await contentError { _ = try await ContentCapture(queries: [undeclared]).capture(contentsOf: scratch.path("blog.sqlite"), mode: .live) }
        #expect(error?.code == .readFailed && error?.message.contains("'undeclared'") == true && error?.message.contains("notAuthorized") == true)
        await editor.close()
    }

    @Test func recordsThroughTheRealLoader() async throws {
        let scratch = try Scratch(), editor = try await openEditor(scratch)
        try await editor.commit(revision: "r1", files: BlogRecords.files, changes: Self.base)
        let snapshot = try await load(BlogRecords.capture(), editor)
        #expect(try snapshot.records("posts").map(\.id) == ["007", "7"])
        let post = try #require(try snapshot.entry("posts", id: "007"))
        #expect(try post.value(at: "/viewCount") == .value(.number(JSONNumber(integer: 9_007_199_254_740_993))))
        #expect(try snapshot.resolve(post, at: "/author")?.id == "ada")
        #expect(try snapshot.records("articles").count == 2)
        // Values are bound: a date with a quote is a value that matches nothing it should not.
        #expect(try await load(BlogRecords.capture(until: "2026-11-01"), editor).records("posts").map(\.id) == ["7"])
        #expect(try await load(BlogRecords.capture(until: "' OR 1=1 --"), editor).records("posts").isEmpty)
        await editor.close()
    }

    @Test func emptyTables() async throws {
        let scratch = try Scratch(), editor = try await openEditor(scratch)
        try await editor.commit(revision: "r1", files: BlogRecords.files)
        let captured = try await BlogRecords.capture().capture(from: editor.database)
        #expect(try captured.files.readFile(at: ["records", "posts.json"], maximum: .max) == Array("[]\n".utf8))
        #expect(try await load(BlogRecords.capture(), editor).records("posts").isEmpty)
        // An error is not an empty result.
        try await editor.database.write { (tx) throws(SQLiteError) in try tx.execute("DROP TABLE posts") }
        let error = await contentError { _ = try await BlogRecords.capture().capture(from: editor.database) }
        #expect(error?.code == .readFailed && error?.message.contains("'posts'") == true)
        await editor.close()
    }

    @Test func missingAuthor() async throws {
        let scratch = try Scratch(), editor = try await openEditor(scratch)
        let store = ContentStore(files: try ContentMemoryFileTree([:]))
        func reload() async throws -> ContentSnapshot { try await store.reload(files: try await BlogRecords.capture().capture(from: editor.database).files) }
        try await editor.commit(revision: "r1", files: BlogRecords.files, changes: Self.base)
        let first = try await reload()

        try await editor.commit(revision: "r2", changes: [.post("engines", "Engines", date: "2026-11-20", author: "charles")])
        let joined = RecordQuery("joined", file: "x.json", sql: "SELECT p.slug FROM posts p JOIN authors a ON a.slug = p.author ORDER BY p.slug",
                                 columns: [.init("slug", .text)], tables: ["posts", "authors"])
        let rows = try await editor.database.read { (tx) throws(SQLiteError) in try ContentCapture(queries: [joined]).read(tx).records[0] }
        #expect(rows.map(\.values) == [[text("007")], [text("7")]], "the join drops the post without a word")
        do { _ = try await reload(); Issue.record("r2 must be rejected") } catch let failure as ContentLoadFailure {
            #expect(failure.errors.map(\.code) == [.danglingReference])
            #expect(failure.errors.first?.pointer == "/author" && failure.errors.first?.location?.file == "records/posts.json")
        }
        #expect(await store.current === first)

        try await editor.commit(revision: "r3", changes: [.author("charles", "Charles Babbage")])
        #expect(try await reload().records("posts").count == 3)
        await editor.close()
    }

    @Test func duplicateIDsAfterMapping() async throws {
        let scratch = try Scratch(), editor = try await openEditor(scratch)
        try await editor.commit(revision: "r1", files: BlogRecords.files, changes: Self.base)
        let twice = RecordQuery("posts", file: "records/posts.json", sql: """
            SELECT slug, title, date, author, tags, draft, withdrawn, view_count AS viewCount, editor_note AS editorNote
            FROM posts UNION ALL
            SELECT slug, 'copy', date, author, tags, draft, withdrawn, NULL, NULL FROM posts WHERE slug = '7' ORDER BY slug, title
            """, columns: BlogRecords.postColumns, tables: ["posts"])
        do {
            _ = try await load(ContentCapture(queries: [BlogRecords.authors, BlogRecords.tags, twice]), editor)
            Issue.record("a duplicate ID must be rejected")
        } catch let failure as ContentLoadFailure { #expect(failure.errors.contains { $0.code == .duplicateID }) }
        await editor.close()
    }

    /// Absent, null and wrong kinds stay three different things on the way to the schema.
    @Test func schemaSeesNulls() async throws {
        let scratch = try Scratch(), editor = try await openEditor(scratch)
        try await editor.commit(revision: "r1", files: BlogRecords.files, changes: [.author("grace", "Grace Hopper")])
        let omitted = try await load(BlogRecords.capture(), editor)
        #expect(try omitted.entry("authors", id: "grace")?.value(at: "/website") == .absent)
        var columns = BlogRecords.authors.columns
        columns[2] = .init("website", .text)
        let explicit = RecordQuery("authors", file: BlogRecords.authors.file, sql: BlogRecords.authors.sql, columns: columns, tables: ["authors"])
        do {
            _ = try await load(ContentCapture(queries: [explicit, BlogRecords.tags, BlogRecords.posts(until: "9999")]), editor)
            Issue.record("the schema does not allow null")
        } catch let failure as ContentLoadFailure {
            #expect(failure.errors.first?.code == .schemaViolation && failure.errors.first?.pointer == "/website")
        }
        await editor.close()
    }

    /// The same editorial content, once as files and once as rows, gives readers the same data.
    @Test func samePublicSelectionAsFiles() async throws {
        let tree = try ContentMemoryFileTree(texts: try EditorialFixture.files()), formats = EditorialFixture.formats
        let editorial = try await ContentLoader(files: tree, configuration: .manifest(files: tree, formats: formats)).load()
        func string(_ entry: ContentEntry, _ pointer: String) throws -> String? {
            if case .value(.string(let value)) = try entry.value(at: pointer) { value } else { nil }
        }
        func isTrue(_ entry: ContentEntry, _ pointer: String) throws -> Bool { try entry.value(at: pointer) == .value(.boolean(true)) }
        var changes: [ContentDatabase.Change] = []
        for author in try editorial.records("authors") {
            changes.append(.author(author.id!, try string(author, "/name")!, website: try string(author, "/website"),
                                   email: try string(author, "/email"), withdrawn: try isTrue(author, "/withdrawn")))
        }
        for tag in try editorial.records("tags") {
            changes.append(.tag(tag.id!, try string(tag, "/label")!, withdrawn: try isTrue(tag, "/withdrawn")))
        }
        for post in try editorial.records("posts") {
            guard case .value(let tags) = try post.value(at: "/tags") else { continue }
            changes.append(.post(post.id!, try string(post, "/title")!, date: try string(post, "/date")!, author: try string(post, "/author")!,
                                 tags: try JSONWriter().writeString(tags), draft: try isTrue(post, "/draft"),
                                 withdrawn: try isTrue(post, "/withdrawn"), editorNote: try string(post, "/editorNote")))
        }
        let scratch = try Scratch(), editor = try await openEditor(scratch)
        try await editor.commit(revision: "r1", files: BlogRecords.files, changes: changes)
        let captured = try await BlogRecords.capture().capture(from: editor.database).files
        await editor.close()

        let fromFiles = try await PublicBlog.load(tree, authorization: .read(tree, formats: formats), formats: formats)
        let fromRows = try await PublicBlog.load(captured, authorization: .read(captured, formats: .standard), formats: .standard)
        #expect(fromRows.served == fromFiles.served)
        #expect(!fromRows.served.posts.contains("release"))
        for name in ["posts", "authors", "articles"] {
            #expect(try fromRows.snapshot.records(name).map(\.data) == fromFiles.snapshot.records(name).map(\.data), "\(name)")
        }
        for name in ["recentPosts", "publishedArticles"] {
            #expect(try fromRows.snapshot.view(name).entries.map(\.id) == fromFiles.snapshot.view(name).entries.map(\.id), "\(name)")
        }
        #expect(try !fromRows.export().contains(EditorialFixture.marker))
    }

    /// A product catalog as TSV and as rows. Both use the schema of `Examples/Basics/catalog`.
    @Test func sameProductsAsCSV() async throws {
        let catalog = EditorialFixture.blogDirectory.appendingPathComponent("../../Basics/catalog").standardizedFileURL
        let fromCSV = try await ContentStore(root: catalog, formats: .standard.registeringCSV()).reload()
        let scratch = try Scratch(), editor = try await openEditor(scratch)
        let manifest = """
            {"version":1,"collections":{"products":{"mode":"records","sources":[{"file":"records/products.json"}],
             "format":{"json":{"layout":"array"}},"schema":"product.schema.json","id":{"field":"/sku"}}}}
            """
        let schema = try Data(contentsOf: catalog.appendingPathComponent("schemas/product.schema.json"))
        try await editor.commit(revision: "r1", files: ["content.json": Array(manifest.utf8), "product.schema.json": Array(schema)], changes: [
            .product("A-0017", "Notebook, A5", price: "4.90", stock: 120),
            .product("B-0002", "Pens\tassorted", price: "12.00", note: "Box of \"12\""),
            .product("C-0003", "Gr\u{FC}\u{DF}e card", price: "9007199254740993", stock: 3, note: "Made in \u{6771}\u{4EAC}"),
        ])
        let fromRows = try await load(ContentCapture(queries: [BlogRecords.products]), editor)
        #expect(try fromRows.records("products").map(\.id) == fromCSV.records("products").map(\.id))
        #expect(try fromRows.records("products").map(\.data) == fromCSV.records("products").map(\.data))
        // A price in a local format is no number in either input.
        try await editor.commit(revision: "r2", changes: [.product("D-0004", "Locale price", price: "1,50")])
        let error = await contentError { _ = try await load(ContentCapture(queries: [BlogRecords.products]), editor) }
        #expect(error?.code == .decode && error?.pointer == "/price" && error?.location?.index == 3)
        await editor.close()
    }

    @Test func sharedLimits() async throws {
        let scratch = try Scratch(), editor = try await openEditor(scratch)
        // Two queries with 3 rows of 10 bytes each: 6 rows, 60 bytes read, and 2 * (1 + 3 * 18 + 2 + 3) bytes written.
        try await editor.commit(revision: "r1", changes: (0..<3).map { .tag("slug-0000\($0)", "x") })
        func query(_ name: String) -> RecordQuery {
            RecordQuery(name, file: "\(name).json", sql: "SELECT slug AS id FROM tags ORDER BY slug", columns: [.init("id", .text)], tables: ["tags"])
        }
        let queries = [query("one"), query("two")]
        let written = 2 * (try await allFiles(ContentCapture(queries: queries).capture(from: editor.database).files)["one.json"]?.count ?? 0)
        func attempt(_ limits: CaptureLimits) async -> ContentError? {
            await contentError { _ = try await ContentCapture(limits: limits, queries: queries).capture(from: editor.database) }
        }
        _ = try await ContentCapture(limits: CaptureLimits(maxRecords: 6, maxTotalBytes: written), queries: queries).capture(from: editor.database)
        let rows = await attempt(CaptureLimits(maxRecords: 5))
        #expect(rows?.code == .limitExceeded && rows?.message.contains("'two'") == true)
        #expect(await attempt(CaptureLimits(maxRecords: 3))?.code == .limitExceeded)
        #expect(await attempt(CaptureLimits(maxTotalBytes: 59))?.code == .limitExceeded)
        #expect(await attempt(CaptureLimits(maxTotalBytes: 30))?.code == .limitExceeded)
        #expect(await attempt(CaptureLimits(maxTotalBytes: written - 1))?.message.contains("maxTotalBytes") == true)
        await editor.close()
    }

    @Test func cancellationInsideAQuery() async throws {
        let scratch = try Scratch(), editor = try await openEditor(scratch)
        try await editor.commit(revision: "r1")
        // Counts for a long time, so the cancellation arrives while SQLite is running.
        let endless = RecordQuery("endless", file: "x.json", sql: """
            WITH RECURSIVE n(i) AS (SELECT 1 UNION ALL SELECT i + 1 FROM n WHERE i < 100000000) SELECT count(*) AS n FROM n
            """, columns: [.init("n", .integer)], tables: [], functions: ["count"])
        let limits = CaptureLimits(timeout: .seconds(60), maxInstructions: 10_000_000_000)
        let running = Task { try await ContentCapture(limits: limits, queries: [endless]).capture(from: editor.database) }
        try await Task.sleep(for: .milliseconds(200))
        running.cancel()
        await #expect(throws: CancellationError.self) { _ = try await running.value }
        let work = await contentError { _ = try await ContentCapture(limits: CaptureLimits(maxInstructions: 100_000), queries: [endless]).capture(from: editor.database) }
        #expect(work?.code == .limitExceeded)
        await editor.close()
    }
}
