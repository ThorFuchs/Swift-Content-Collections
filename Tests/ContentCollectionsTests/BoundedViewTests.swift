@testable import ContentCollections
import Testing

@Suite("Bounded view preparation")
struct BoundedViewTests {
    @Test("group membership amplification has a separate aggregate ceiling")
    func groupMembershipLimit() async throws {
        let root = try blogContent()
        var config = blogConfiguration(views: [.init("byTag", from: "posts", groupBy: "/tags/*")])
        config.limits.maxGroupMemberships = 2
        let failure = try #require(await root.failure(config))
        #expect(failure.codes.contains(.limitExceeded))
        #expect(failure.errors.contains { $0.message.contains("maxGroupMemberships") })
    }

    @Test("view preparation has a finite aggregate work ceiling")
    func viewWorkLimit() async throws {
        let root = try blogContent()
        var config = blogConfiguration(views: [.init("all", from: "posts")])
        config.limits.maxViewWork = 1
        let failure = try #require(await root.failure(config))
        #expect(failure.codes.contains(.limitExceeded))
        #expect(failure.errors.contains { $0.message.contains("maxViewWork") })
    }

    @Test("duplicate group keys consume one retained membership per entry")
    func deduplication() async throws {
        let root = try TempContent(["schema.json": "{}", "items/a.json": #"{"tags":["x","x"]}"#])
        let config = ContentConfiguration(collections: [
            .records("items", sources: [.file("items/a.json")], schema: "schema.json")
        ], views: [.init("tags", from: "items", groupBy: "/tags/*")], limits: .init(maxGroupMemberships: 1))
        let snapshot = try await root.load(config)
        let groups = try #require(try snapshot.view("tags").groups)
        #expect(groups.count == 1)
        #expect(groups[0].entries.count == 1)
    }

    @Test("view work counters fail closed on overflow")
    func overflow() throws {
        var counts = ViewPreparationCounts(work: Int.max, memberships: 0)
        let failure = try #require(throws: ContentError.self) {
            try ViewEvaluator.charge(&counts, limits: .init(maxViewWork: Int.max), view: .init("all", from: "items"))
        }
        #expect(failure.code == .limitExceeded)
    }

    @Test("view preparation work checks cancellation")
    func cancellation() async {
        let cancelled = await Task { () -> Bool in
            var counts = ViewPreparationCounts()
            var checks = 0
            do {
                for _ in 0..<10 {
                    try ViewEvaluator.charge(&counts, limits: .default, view: .init("all", from: "items"), checkpoint: {
                        checks += 1
                        if checks == 4 { withUnsafeCurrentTask { $0?.cancel() } }
                        try Task.checkCancellation()
                    })
                }
                return false
            } catch is CancellationError { return checks == 4 }
            catch { return false }
        }.value
        #expect(cancelled)
    }

    @Test("view-limit failure preserves the previous snapshot")
    func failedReload() async throws {
        let root = try TempContent(["schema.json": "{}", "items/a.json": #"{"tags":["x"]}"#])
        let config = ContentConfiguration(collections: [
            .records("items", sources: [.file("items/a.json")], schema: "schema.json")
        ], views: [.init("tags", from: "items", groupBy: "/tags/*")], limits: .init(maxGroupMemberships: 1))
        let store = ContentStore(root: root.url, configuration: config)
        let prior = try await store.reload()
        try root.write("items/a.json", #"{"tags":["x","y"]}"#)
        await #expect(throws: ContentLoadFailure.self) { try await store.reload() }
        #expect(await store.current === prior)
    }

    @Test("nondefault view policies change generation identity")
    func policyIdentity() async throws {
        let root = try blogContent()
        var a = blogConfiguration(views: [.init("all", from: "posts")])
        a.limits.maxViewWork = 1000
        var b = a
        b.limits.maxViewWork = 1001
        let first = try await root.load(a)
        let second = try await root.load(b)
        #expect(first.generation != second.generation)
    }

    @Test("sorting is stable and its comparison work is bounded")
    func stableSort() async throws {
        let root = try TempContent(["schema.json": "{}", "items.json": #"[{"id":"a","key":1},{"id":"b","key":1},{"id":"c","key":0},{"id":"d","key":2}]"#])
        func config(_ work: Int) -> ContentConfiguration {
            .init(collections: [.records("items", sources: [.file("items.json")], format: .json(layout: .array),
                                         schema: "schema.json", id: .field("/id"))],
                  views: [.init("sorted", from: "items", sort: [.ascending("/key")])], limits: .init(maxViewWork: work))
        }
        let snapshot = try await root.load(config(1000))
        #expect(try snapshot.view("sorted").entries.map(\.id) == ["c", "a", "b", "d"])
        let failure = try #require(await root.failure(config(16)))
        #expect(failure.errors.contains { $0.code == .limitExceeded && $0.message.contains("maxViewWork") })
    }
}
