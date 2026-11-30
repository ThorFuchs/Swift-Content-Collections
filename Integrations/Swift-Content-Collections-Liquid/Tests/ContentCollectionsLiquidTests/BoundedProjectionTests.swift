import ContentCollectionsLiquid
import Testing

@Suite("Bounded Liquid projection")
struct BoundedProjectionTests {
    @Test("ordinary projection fails before exceeding its temporary-node limit")
    func ordinaryNodes() async throws {
        let snapshot = try await load(blogFiles, blogConfiguration)
        let error = try #require(throws: ContentLiquidError.self) {
            try ContentLiquid(snapshot: snapshot, options: .init(projectionLimits: .init(maxNodes: 1)))
        }
        #expect(error.message.contains("maxNodes"))
    }

    @Test("resident projection has an independent temporary-node limit")
    func residentNodes() async throws {
        let snapshot = try await load(blogFiles, blogConfiguration)
        let liquid = try ContentLiquid(snapshot: snapshot, options: .init(residentProjectionLimits: .init(maxNodes: 1)))
        let error = try #require(throws: ContentLiquidError.self) { try liquid.residentEnvironment() }
        #expect(error.message.contains("maxNodes"))
    }
}
