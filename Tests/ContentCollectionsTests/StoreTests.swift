import ContentCollections
import Foundation
import Testing

@Suite("Store")
struct StoreTests {
    let configuration = ContentConfiguration(collections: [
        .records("authors", sources: [.directory("authors", matching: "*.json")],
                 schema: "author.schema.json", id: .field("/slug")),
    ])

    @Test("a failed reload keeps the previous snapshot; a later success replaces it")
    func failedReloadKeepsPrevious() async throws {
        let content = try TempContent([
            "author.schema.json": authorSchema,
            "authors/ada.json": #"{"slug":"ada","name":"Ada"}"#,
        ])
        let store = ContentStore(root: content.url, configuration: configuration)
        #expect(await store.current == nil)

        let first = try await store.reload()
        #expect(await store.current === first)

        try content.write("authors/bad.json", #"{"slug":"bad"}"#)          // missing required "name"
        await #expect(throws: ContentLoadFailure.self) { try await store.reload() }
        #expect(await store.current === first)
        #expect(try await store.current?.records("authors").count == 1)

        try content.write("authors/bad.json", #"{"slug":"grace","name":"Grace"}"#)
        let second = try await store.reload()
        #expect(await store.current === second)
        #expect(second.generation != first.generation)
        #expect(try second.records("authors").map(\.id) == ["ada", "grace"])
    }

    @Test("a reader keeps its snapshot while the store moves on")
    func readersKeepTheirSnapshot() async throws {
        let content = try TempContent([
            "author.schema.json": authorSchema,
            "authors/ada.json": #"{"slug":"ada","name":"Ada"}"#,
        ])
        let store = ContentStore(root: content.url, configuration: configuration)
        let held = try await store.reload()
        try content.remove("authors/ada.json")
        try content.write("authors/grace.json", #"{"slug":"grace","name":"Grace"}"#)
        _ = try await store.reload()
        #expect(try held.records("authors").map(\.id) == ["ada"])
        #expect(try await store.current?.records("authors").map(\.id) == ["grace"])
    }

    @Test("snapshots() delivers the current snapshot, then every publication, and skips failed reloads")
    func snapshotStream() async throws {
        let content = try TempContent([
            "author.schema.json": authorSchema,
            "authors/ada.json": #"{"slug":"ada","name":"Ada"}"#,
        ])
        let store = ContentStore(root: content.url, configuration: configuration)
        let first = try await store.reload()
        var iterator = await store.snapshots().makeAsyncIterator()
        #expect(await iterator.next() === first)

        try content.write("authors/bad.json", #"{"slug":"bad"}"#)
        await #expect(throws: ContentLoadFailure.self) { try await store.reload() }
        try content.write("authors/bad.json", #"{"slug":"grace","name":"Grace"}"#)
        let second = try await store.reload()
        #expect(await iterator.next() === second)
    }

    @Test("a stream opened before the first load starts with the first publication")
    func snapshotStreamBeforeFirstLoad() async throws {
        let content = try TempContent([
            "author.schema.json": authorSchema,
            "authors/ada.json": #"{"slug":"ada","name":"Ada"}"#,
        ])
        let store = ContentStore(root: content.url, configuration: configuration)
        let stream = await store.snapshots()
        let first = try await store.reload()
        var iterator = stream.makeAsyncIterator()
        #expect(await iterator.next() === first)
    }

#if !os(WASI)  // needs POSIX features WASI lacks
    @Test("loading runs on the executor the caller prefers")
    func loadHonoursTaskExecutorPreference() async throws {
        let content = try TempContent([
            "author.schema.json": authorSchema,
            "authors/ada.json": #"{"slug":"ada","name":"Ada"}"#,
        ])
        let executor = CountingExecutor()
        let store = ContentStore(root: content.url, configuration: configuration)
        let snapshot = try await withTaskExecutorPreference(executor) {
            try await ContentLoader(root: content.url, configuration: configuration).load()
        }
        #expect(try snapshot.records("authors").count == 1)
        let afterLoad = executor.jobs
        #expect(afterLoad > 0)
        _ = try await withTaskExecutorPreference(executor) { try await store.reload() }
        #expect(executor.jobs > afterLoad)
    }
#endif
}

#if !os(WASI)  // needs threads
/// A task executor that runs every job on one private dispatch queue and counts them.
private final class CountingExecutor: TaskExecutor, @unchecked Sendable {
    private let queue = DispatchQueue(label: "content-collections.tests.executor")
    private let lock = NSLock()
    private var count = 0

    var jobs: Int { lock.withLock { count } }

    func enqueue(_ job: consuming ExecutorJob) {
        lock.withLock { count += 1 }
        let job = UnownedJob(job)
        queue.async { job.runSynchronously(on: self.asUnownedTaskExecutor()) }
    }
}
#endif
