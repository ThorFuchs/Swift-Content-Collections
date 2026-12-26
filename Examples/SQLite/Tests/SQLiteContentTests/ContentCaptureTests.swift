import BlogRecords
import ContentCollections
import ContentDatabase
import EditorialFixture
import Foundation
@testable import SQLiteContent
import SQLiteSwift
import Testing

@Suite struct ContentCaptureTests {
    @Test func equalsTheDirectory() async throws {
        let scratch = try Scratch(), blog = try blogBytes()
        let editor = try await ContentDatabase.open(path: scratch.path("c.sqlite"))
        try await editor.commit(revision: "r1", files: blog)
        try await editor.commit(revision: "r1", files: ["posts/hidden.md": Array("not authorized".utf8)], published: false)

        let owned = try await ContentCapture().capture(from: editor.database)
        let live = try await ContentCapture().capture(contentsOf: scratch.path("c.sqlite"), mode: .live)
        await editor.close()
        #expect(owned.revision == "r1" && live.revision == "r1")
        #expect(try allFiles(owned.files) == blog)
        #expect(try allFiles(live.files) == blog)

        let directory = try await ContentStore(root: EditorialFixture.blogDirectory, formats: EditorialFixture.formats).reload()
        let captured = try await ContentStore(files: live.files, formats: EditorialFixture.formats).reload()
        #expect(captured.generation == directory.generation)
        #expect(try captured.records("articles").map(\.data) == directory.records("articles").map(\.data))
    }

    @Test func immutableFile() async throws {
        let scratch = try Scratch(), blog = try blogBytes()
        let editor = try await ContentDatabase.open(path: scratch.path("c.sqlite"))
        try await editor.commit(revision: "sealed", files: blog)
        try await editor.seal(into: scratch.path("sealed.sqlite"))
        await editor.close()
        let before = try Data(contentsOf: URL(fileURLWithPath: scratch.path("sealed.sqlite")))
        let captured = try await ContentCapture().capture(contentsOf: scratch.path("sealed.sqlite"), mode: .immutable)
        #expect(captured.revision == "sealed")
        #expect(try allFiles(captured.files) == blog)
        #expect(try Data(contentsOf: URL(fileURLWithPath: scratch.path("sealed.sqlite"))) == before)
    }

    /// R2 is committed while the read of R1 is open, after its first statement and before the rest.
    @Test func concurrentCommit() async throws {
        let scratch = try Scratch()
        let editor = try await ContentDatabase.open(path: scratch.path("c.sqlite"))
        try await editor.commit(revision: "r1", files: ["a.txt": [1], "old.txt": [1]])
        let capture = ContentCapture()
        let source = try await SQLiteSource.open(capture.configuration(path: scratch.path("c.sqlite"), mode: .live))
        let (started, start) = AsyncStream<Void>.makeStream(), committed = Signal()
        let writer = Task {
            for await _ in started { break }
            try await editor.commit(revision: "r2", files: ["a.txt": [2], "new.txt": [2]], removing: ["old.txt"])
            committed.raise()
        }
        let rows = try await source.read(limits: SQLiteOperationLimits(timeout: .seconds(30), maxInstructions: 1_000_000)) { (tx) throws(SQLiteError) in
            _ = try tx.queryRaw(CaptureLayout.resources.revisionSQL)
            start.yield()
            let didCommit = committed.wait()
            return (didCommit, try capture.read(tx))
        }
        try await writer.value
        #expect(rows.0)
        let first = try capture.content(from: rows.1), second = try await capture.capture(from: source)
        await source.close(); await editor.close()
        #expect(first.revision == "r1")
        #expect(try allFiles(first.files) == ["a.txt": [1], "old.txt": [1]])
        #expect(second.revision == "r2")
        #expect(try allFiles(second.files) == ["a.txt": [2], "new.txt": [2]])
    }

    /// Settings (a file), authors and posts (rows) change together in R2 while the read of R1 is open.
    @Test func concurrentCommitOfFilesAndRows() async throws {
        let scratch = try Scratch(), editor = try await ContentDatabase.open(path: scratch.path("c.sqlite"))
        func files(_ title: String) throws -> [String: [UInt8]] {
            var files = BlogRecords.files
            let manifest = String(decoding: try #require(files["content.json"]), as: UTF8.self)
            files["content.json"] = Array(manifest.replacingOccurrences(of: #""collections":{"#, with: #"""
                "collections":{"site":{"mode":"document","sources":[{"file":"site.json"}],"schema":"schemas/site.schema.json"},
                """#).utf8)
            files["schemas/site.schema.json"] = Array(#"{"type":"object","required":["title"]}"#.utf8)
            files["site.json"] = Array(#"{"title":"\#(title)"}"#.utf8)
            return files
        }
        try await editor.commit(revision: "r1", files: try files("One"), changes: [
            .author("ann", "Ann One"), .post("p1", "Post One", date: "2026-01-01", author: "ann")])
        let capture = BlogRecords.capture()
        let source = try await SQLiteSource.open(capture.configuration(path: scratch.path("c.sqlite"), mode: .live))
        let (started, start) = AsyncStream<Void>.makeStream(), committed = Signal(), second = try files("Two")
        let writer = Task {
            for await _ in started { break }
            try await editor.commit(revision: "r2", files: second, changes: [
                .author("ann", "Ann Two"), .author("bo", "Bo Two"), .post("p1", "Post Two", date: "2026-01-01", author: "bo"),
                .post("p2", "Second Post", date: "2026-01-02", author: "ann")])
            committed.raise()
        }
        let rows = try await source.read(limits: SQLiteOperationLimits(timeout: .seconds(30), maxInstructions: 1_000_000)) { (tx) throws(SQLiteError) in
            _ = try tx.queryRaw(CaptureLayout.resources.revisionSQL)
            start.yield()
            let didCommit = committed.wait()
            return (didCommit, try capture.read(tx))
        }
        try await writer.value
        #expect(rows.0)
        let trees = [try capture.content(from: rows.1).files, try await capture.capture(from: source).files]
        await source.close(); await editor.close()

        var found: [[String]] = []
        for tree in trees {
            let snapshot = try await ContentStore(files: tree).reload()
            found.append(["\(try snapshot.document("site").data)"] + (try snapshot.records("articles").map { "\($0.data)" }))
        }
        #expect(found == [
            [#"{"title":"One"}"#, #"{"headline":"Post One","date":"2026-01-01","authorName":"Ann One","tagLabels":[]}"#],
            [#"{"title":"Two"}"#, #"{"headline":"Post Two","date":"2026-01-01","authorName":"Bo Two","tagLabels":[]}"#,
             #"{"headline":"Second Post","date":"2026-01-02","authorName":"Ann Two","tagLabels":[]}"#],
        ])
    }

    @Test func failedCaptureKeepsTheActiveGeneration() async throws {
        let scratch = try Scratch()
        let editor = try await ContentDatabase.open(path: scratch.path("c.sqlite"))
        try await editor.commit(revision: "r1", files: try blogBytes())
        let store = ContentStore(files: try ContentMemoryFileTree([:]), formats: EditorialFixture.formats)
        let first = try await store.reload(files: try await ContentCapture().capture(from: editor.database).files)
        // A broken tree fails in the capture, a broken post in the loader. Both keep R1.
        try await editor.commit(revision: "r2", files: ["posts": [1]])
        let capture = await contentError { _ = try await store.reload(files: try await ContentCapture().capture(from: editor.database).files) }
        #expect(capture?.code == .configuration)
        #expect(await store.current?.generation == first.generation)
        try await editor.commit(revision: "r3", files: ["posts/bad.md": Array("---\ntitle: 1\n---\n".utf8)], removing: ["posts"])
        await #expect(throws: (any Error).self) { try await store.reload(files: try await ContentCapture().capture(from: editor.database).files) }
        #expect(await store.current?.generation == first.generation)
        try await editor.commit(revision: "r4", removing: ["posts/bad.md", "posts/release.md"])
        let fourth = try await store.reload(files: try await ContentCapture().capture(from: editor.database).files)
        #expect(fourth.generation != first.generation)
        #expect(await store.current?.generation == fourth.generation)
        await editor.close()
    }

    // MARK: Paths

    static let onePost = RecordQuery("posts", file: "records/posts.json", sql: "SELECT 'p' AS id", columns: [.init("id", .text)], tables: [])

    static let badPaths: [(name: String, rows: [SQLiteRawValue], code: ContentError.Code)] = [
        ("invalid UTF-8", [.text([0x61, 0xFF])], .configuration),
        ("NUL", [.text([0x61, 0x00, 0x62])], .configuration),
        ("BLOB path", [.blob([0x61])], .readFailed),
        ("NULL path", [.null], .readFailed),
        ("integer path", [.integer(7)], .readFailed),
        ("empty", [text("")], .pathOutsideRoot),
        ("absolute", [text("/etc/passwd")], .pathOutsideRoot),
        ("home", [text("~/x")], .pathOutsideRoot),
        ("parent", [text("a/../b")], .configuration),
        ("dot", [text("a/./b")], .configuration),
        ("empty segment", [text("a//b")], .configuration),
        ("trailing slash", [text("a/")], .configuration),
        ("combining segment", [text("a/\u{301}b")], .configuration),
        ("duplicate", [text("a.txt"), text("a.txt")], .configuration),
        ("equivalent files", [text("caf\u{E9}.txt"), text("cafe\u{301}.txt")], .configuration),
        ("equivalent directories", [text("caf\u{E9}/a.txt"), text("cafe\u{301}/b.txt")], .configuration),
        ("file and directory", [text("a"), text("a/b")], .configuration),
        ("directory and file", [text("a/b"), text("a")], .configuration),
        ("reserved", [text("records/posts.json")], .configuration),
        ("above reserved", [text("records")], .configuration),
        ("below reserved", [text("records/posts.json/x")], .configuration),
    ]

    @Test(arguments: badPaths.indices) func rejectsBadPaths(_ index: Int) async throws {
        let sample = Self.badPaths[index], scratch = try Scratch()
        let database = try await looseDatabase(scratch, rows: [(text("good.txt"), .blob([1]))] + sample.rows.map { ($0, .blob([2])) })
        let error = await contentError { _ = try await ContentCapture(queries: [Self.onePost]).capture(from: database) }
        #expect(error?.code == sample.code, "\(sample.name)")
        await database.close()
    }

    @Test func unusualButValidPaths() async throws {
        let scratch = try Scratch()
        let paths = ["a b.txt", "caf\u{E9}/x", "caf\u{E9}/y", "A.txt", "a.txt", ".well-known/x", "records/other.json"]
        let database = try await looseDatabase(scratch, rows: paths.map { (text($0), .blob(Array($0.utf8))) })
        let files = try await ContentCapture(queries: [Self.onePost]).capture(from: database).files
        var expected = Dictionary(uniqueKeysWithValues: paths.map { ($0, Array($0.utf8)) })
        expected["records/posts.json"] = Array("[\n{\"id\":\"p\"}\n]\n".utf8)
        #expect(try allFiles(files) == expected)
        await database.close()
    }

    @Test(arguments: [SQLiteRawValue.null, .text([0x61]), .integer(1)]) func rejectsBytesThatAreNoBlob(_ value: SQLiteRawValue) async throws {
        let scratch = try Scratch()
        let database = try await looseDatabase(scratch, rows: [(text("a.txt"), value)])
        let error = await contentError { _ = try await ContentCapture().capture(from: database) }
        #expect(error?.code == .readFailed && error?.location?.file == "a.txt")
        await database.close()
    }

    @Test(arguments: [[], [SQLiteRawValue.null], [.integer(1)], [.text([])], [.text([0xFF])], [.text([0x61]), .text([0x62])]])
    func rejectsUnclearRevisions(_ revisions: [SQLiteRawValue]) async throws {
        let scratch = try Scratch()
        let database = try await looseDatabase(scratch, revisions: revisions, rows: [(text("a.txt"), .blob([1]))])
        let error = await contentError { _ = try await ContentCapture().capture(from: database) }
        #expect(error?.code == .readFailed)
        await database.close()
    }

    // MARK: Another schema

    @Test("a layout reads other tables, and host files share the path checks and limits")
    func layoutAndHostFiles() async throws {
        let scratch = try Scratch()
        let database = try await SQLiteDatabase.open(SQLiteConfiguration(path: scratch.path("other.sqlite")), migrations: [
            SQLiteMigration(version: 1, name: "other", sql: """
                CREATE TABLE edition (label TEXT NOT NULL) STRICT;
                CREATE TABLE asset (name TEXT NOT NULL, content BLOB NOT NULL) STRICT;
                INSERT INTO edition VALUES ('spring');
                INSERT INTO asset VALUES ('a.txt', x'0102');
                """)])
        await database.close()
        let revision = "SELECT label FROM edition"
        let stored = CaptureLayout(
            revisionSQL: revision,
            storedFiles: .init(largestSQL: "SELECT max(length(content)) FROM asset", filesSQL: "SELECT name, content FROM asset ORDER BY name"),
            tables: ["edition", "asset"], functions: ["length", "max"])
        func capture(_ layout: CaptureLayout, _ files: [String: [UInt8]], limits: CaptureLimits = CaptureLimits()) async throws -> CapturedContent {
            try await ContentCapture(limits: limits, layout: layout, files: files).capture(contentsOf: scratch.path("other.sqlite"), mode: .live)
        }
        let both = try await capture(stored, ["host.txt": [3]])
        #expect(both.revision == "spring")
        #expect(try allFiles(both.files) == ["a.txt": [1, 2], "host.txt": [3]])
        // Without stored files, only the revision's table may be read.
        let recordsOnly = CaptureLayout(revisionSQL: revision, tables: ["edition"])
        #expect(try await allFiles(capture(recordsOnly, ["host.txt": [3]]).files) == ["host.txt": [3]])

        // 2 files, 7 + 9 bytes with their paths.
        #expect(try await allFiles(capture(stored, ["host.txt": [3]], limits: CaptureLimits(maxFiles: 2, maxFileBytes: 2, maxTotalBytes: 16)).files).count == 2)
        for limits in [CaptureLimits(maxFiles: 1), CaptureLimits(maxFileBytes: 0), CaptureLimits(maxTotalBytes: 15)] {
            #expect(await contentError { _ = try await capture(stored, ["host.txt": [3]], limits: limits) }?.code == .limitExceeded)
        }
        let largeHostFile = await contentError { _ = try await capture(recordsOnly, ["host.txt": [3, 4]], limits: CaptureLimits(maxFileBytes: 1)) }
        #expect(largeHostFile?.code == .limitExceeded && largeHostFile?.location?.file == "host.txt")
        for path in ["a.txt", "a.txt/b", "/host.txt", "../host.txt"] {
            let error = await contentError { _ = try await capture(stored, [path: [3]]) }
            #expect(error?.code == (path.hasPrefix("/") ? .pathOutsideRoot : .configuration), "\(path)")
        }
    }

    // MARK: Limits, cancellation, authority

    @Test func limits() async throws {
        let scratch = try Scratch()
        let editor = try await ContentDatabase.open(path: scratch.path("c.sqlite"))
        // 3 files of 100 bytes with 5-byte paths: 315 bytes.
        let files = Dictionary(uniqueKeysWithValues: (1...3).map { ("\($0).txt", [UInt8](repeating: 1, count: 100)) })
        try await editor.commit(revision: "r1", files: files)
        let exact = CaptureLimits(maxFiles: 3, maxFileBytes: 100, maxTotalBytes: 315)
        #expect(try await allFiles(ContentCapture(limits: exact).capture(contentsOf: scratch.path("c.sqlite"), mode: .live).files) == files)

        var tooSmall: [CaptureLimits] = []
        var limits = exact; limits.maxFiles = 2; tooSmall.append(limits)
        limits = exact; limits.maxFileBytes = 99; tooSmall.append(limits)
        limits = exact; limits.maxTotalBytes = 314; tooSmall.append(limits)
        limits = exact; limits.timeout = .nanoseconds(1); tooSmall.append(limits)
        for limits in tooSmall {
            let live = await contentError { _ = try await ContentCapture(limits: limits).capture(contentsOf: scratch.path("c.sqlite"), mode: .live) }
            let owned = await contentError { _ = try await ContentCapture(limits: limits).capture(from: editor.database) }
            #expect(live?.code == .limitExceeded && owned?.code == .limitExceeded, "\(limits)")
        }
        // The work limit needs a scan that is longer than SQLite's check interval.
        try await editor.commit(revision: "r2", files: Dictionary(uniqueKeysWithValues: (0..<2000).map { ("f/\($0)", [1]) }))
        limits = CaptureLimits(maxInstructions: 1000)
        let work = await contentError { [limits] in _ = try await ContentCapture(limits: limits).capture(from: editor.database) }
        #expect(work?.code == .limitExceeded && work?.message.contains("instructionLimitExceeded") == true)
        await editor.close()
    }

    @Test func cancellation() async throws {
        let scratch = try Scratch()
        let editor = try await ContentDatabase.open(path: scratch.path("c.sqlite"))
        try await editor.commit(revision: "r1", files: try blogBytes())
        let (started, start) = AsyncStream<Void>.makeStream(), cancelled = Signal()
        let capture = ContentCapture()
        // Cancelled while the read transaction is open.
        let running = Task {
            try await ContentCapture.mappingErrors { () async throws(SQLiteError) in
                try await editor.database.read { (tx) throws(SQLiteError) in
                    start.yield()
                    _ = cancelled.wait()
                    return try capture.read(tx)
                }
            }
        }
        for await _ in started { break }
        running.cancel()
        cancelled.raise()
        await #expect(throws: CancellationError.self) { _ = try await running.value }
        // Cancelled after the read, before the rows are checked.
        let rows = try await editor.database.read { (tx) throws(SQLiteError) in try capture.read(tx) }
        let checking = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            return try capture.content(from: rows)
        }
        await #expect(throws: CancellationError.self) { _ = try await checking.value }
        await editor.close()
    }

    @Test func sourceReadsOnlyDeclaredTables() async throws {
        let scratch = try Scratch()
        let editor = try await ContentDatabase.open(path: scratch.path("c.sqlite"))
        try await editor.database.write { (tx) throws(SQLiteError) in try tx.execute("CREATE TABLE drafts (body TEXT)") }
        let source = try await SQLiteSource.open(ContentCapture().configuration(path: scratch.path("c.sqlite"), mode: .live))
        for sql in ["SELECT body FROM drafts", "SELECT upper(path) FROM resources", "DELETE FROM resources", "SELECT name FROM sqlite_schema"] {
            do throws(SQLiteError) {
                _ = try await source.read { (tx) throws(SQLiteError) in try tx.queryRaw(sql) }
                Issue.record("permitted: \(sql)")
            } catch { #expect(error.code == .notAuthorized, "\(sql)") }
        }
        await source.close(); await editor.close()
    }

    @Test func errorsNameNoLocalPathAndNoStatement() async throws {
        let scratch = try Scratch()
        let missing = await contentError { _ = try await ContentCapture().capture(contentsOf: scratch.path("missing.sqlite"), mode: .live) }
        try Data("not a database, but long enough to be read as one".utf8).write(to: URL(fileURLWithPath: scratch.path("broken.sqlite")))
        let broken = await contentError { _ = try await ContentCapture().capture(contentsOf: scratch.path("broken.sqlite"), mode: .immutable) }
        let empty = try await SQLiteDatabase.open(SQLiteConfiguration(path: scratch.path("empty.sqlite")), migrations: [])
        let noTables = await contentError { _ = try await ContentCapture().capture(from: empty) }
        await empty.close()
        for error in [missing, broken, noTables] {
            #expect(error?.code == .readFailed)
            #expect(error?.description.contains(scratch.url.path) == false)
            #expect(error?.description.contains("SELECT") == false)
        }
    }
}
