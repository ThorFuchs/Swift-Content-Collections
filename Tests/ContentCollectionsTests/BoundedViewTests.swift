import ContentCollections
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
}
