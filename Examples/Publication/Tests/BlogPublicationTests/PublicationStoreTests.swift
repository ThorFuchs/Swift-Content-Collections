import BlogPublication
import ContentCollections
import EditorialFixture
import PublicationControl
import Synchronization
import Testing

/// Blocks each named point until the test releases it; no sleeps.
private actor Gate {
    private var arrived: Set<String> = [], released: Set<String> = []
    private var arrivals: [String: CheckedContinuation<Void, Never>] = [:], waiting: [String: CheckedContinuation<Void, Never>] = [:]
    func pause(_ name: String) async {
        arrived.insert(name)
        arrivals.removeValue(forKey: name)?.resume()
        if !released.contains(name) { await withCheckedContinuation { waiting[name] = $0 } }
    }
    func arrival(of name: String) async {
        if !arrived.contains(name) { await withCheckedContinuation { arrivals[name] = $0 } }
    }
    func release(_ name: String) { released.insert(name); waiting.removeValue(forKey: name)?.resume() }
}

private final class Live: Sendable {
    private let files: Mutex<[String: String]>
    init() throws { files = Mutex(try EditorialFixture.files()) }
    func edit(_ change: @Sendable (inout [String: String]) -> Void) { files.withLock { change(&$0) } }
    func capture() throws -> ContentMemoryFileTree { try ContentMemoryFileTree(texts: files.withLock { $0 }) }
}

private let withdrawnArchive = EditorialFixture.post("From the archive", "2026-01-15", extra: "withdrawn: true\n")

@Suite("Publication after a failed refresh")
struct PublicationStoreTests {
    private func store(_ live: Live) -> PublicationStore<PublicBlog> {
        PublicationStore(formats: EditorialFixture.formats) { try live.capture() }
    }

    @Test("a failure that leaves the authorization unchanged keeps the last valid output", arguments: [
        "schemas/post.schema.json", "transforms/article.jq", "site.toml",
    ])
    func retained(broken path: String) async throws {
        let live = try Live(), store = store(live)
        await store.refresh()
        let first = try #require(await store.current)
        live.edit { $0[path] = "{" }
        await store.refresh()
        #expect(await store.current?.snapshot === first.snapshot)
        #expect(await store.failure != nil)
        // A newly permitted post revokes nothing, so the output stays as well.
        live.edit { $0["posts/new.md"] = EditorialFixture.post("New", "2026-12-01") }
        await store.refresh()
        #expect(await store.current?.snapshot === first.snapshot)
    }

    @Test("a withdrawal suppresses the old output even if the refresh fails; the repair publishes without the record")
    func withdrawal() async throws {
        let live = try Live(), store = store(live)
        await store.refresh()
        #expect(await store.current != nil)
        live.edit { $0["schemas/post.schema.json"] = "{"; $0["posts/archive.md"] = withdrawnArchive }
        await store.refresh()
        #expect(await store.current == nil)
        // The complete output of before is still there for operators, but nothing serves it.
        #expect(try await store.lastPrepared?.snapshot.entry("posts", id: "archive") != nil)
        let repaired = try EditorialFixture.files()["schemas/post.schema.json"]
        live.edit { $0["schemas/post.schema.json"] = repaired }
        await store.refresh()
        let output = try #require(await store.current)
        #expect(try output.snapshot.entry("posts", id: "archive") == nil)
        #expect(await store.failure == nil)
    }

    @Test("a withdrawn author fails the refresh and suppresses the output that names them")
    func withdrawnAuthor() async throws {
        let live = try Live(), store = store(live)
        await store.refresh()
        live.edit { $0["authors/ada.yaml"]! += "withdrawn: true\n" }
        await store.refresh()
        #expect(await store.current == nil)
        #expect(await store.failure?.contains("danglingReference") == true)
    }

    @Test("an authorization that cannot be established suppresses the output", arguments: ["posts/hello.md", "content.json", "authors/ada.yaml"])
    func unknownAuthorization(broken path: String) async throws {
        let live = try Live(), store = store(live)
        await store.refresh()
        live.edit { $0[path] = "---\n: [" }
        await store.refresh()
        #expect(await store.current == nil)
    }

    @Test("a source that cannot be captured suppresses the output; a cancelled refresh does not")
    func captureFailureAndCancellation() async throws {
        struct Unavailable: Error {}
        let live = try Live(), failure = Mutex<(any Error)?>(nil)
        let store = PublicationStore<PublicBlog>(formats: EditorialFixture.formats) {
            if let error = failure.withLock({ $0 }) { throw error }
            return try live.capture()
        }
        await store.refresh()
        failure.withLock { $0 = CancellationError() }
        await store.refresh()
        #expect(await store.current != nil)
        failure.withLock { $0 = Unavailable() }
        await store.refresh()
        #expect(await store.current == nil)
    }

    @Test("an older refresh that finishes late neither replaces a newer output nor revives a withdrawn record")
    func lateOlderRefresh() async throws {
        let live = try Live(), gate = Gate(), captures = Mutex(0)
        let store = PublicationStore<PublicBlog>(formats: EditorialFixture.formats) {
            let number = captures.withLock { $0 += 1; return $0 }
            let files = try live.capture()
            await gate.pause("capture \(number)")
            return files
        }
        // Refresh 1 captured the post before it was withdrawn and is still on its way.
        let older = Task { await store.refresh() }
        await gate.arrival(of: "capture 1")
        // Refresh 2 sees the withdrawal and a broken schema: it fails, and nothing is served.
        live.edit { $0["schemas/post.schema.json"] = "{"; $0["posts/archive.md"] = withdrawnArchive }
        await gate.release("capture 2")
        await store.refresh()
        #expect(await store.current == nil)
        await gate.release("capture 1")
        await older.value
        #expect(await store.current == nil)

        // Refresh 3 is slow, refresh 4 publishes first: 3 must not replace it.
        let repaired = try EditorialFixture.files()["schemas/post.schema.json"]
        live.edit { $0["schemas/post.schema.json"] = repaired }
        let slow = Task { await store.refresh() }
        await gate.arrival(of: "capture 3")
        live.edit { $0["posts/new.md"] = EditorialFixture.post("New", "2026-12-01") }
        await gate.release("capture 4")
        await store.refresh()
        let newest = try #require(await store.current)
        #expect(try newest.snapshot.entry("posts", id: "new") != nil)
        await gate.release("capture 3")
        await slow.value
        #expect(await store.current?.snapshot === newest.snapshot)
    }
}
