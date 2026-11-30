@testable import ContentCollectionsLiquid
import ContentCollections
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

    @Test("ordinary projection checks slot, text and depth ceilings")
    func ordinaryPolicies() async throws {
        let snapshot = try await load(blogFiles, blogConfiguration)
        for (limits, name) in [(ContentLiquid.ProjectionLimits(maxSlots: 1), "maxSlots"),
                               (.init(maxTextBytes: 1), "maxTextBytes"), (.init(maxDepth: 0), "maxDepth")] {
            let failure = try #require(throws: ContentLiquidError.self) {
                try ContentLiquid(snapshot: snapshot, options: .init(projectionLimits: limits))
            }
            #expect(failure.message.contains(name))
        }
    }

    @Test("descriptor projection uses the separate resident construction ceiling")
    func descriptors() async throws {
        let snapshot = try await load(blogFiles, blogConfiguration)
        let liquid = try ContentLiquid(snapshot: snapshot, options: .init(residentProjectionLimits: .init(maxNodes: 1)))
        let failure = try #require(throws: ContentLiquidError.self) { try liquid.residentEnvironment(descriptors: ["posts"]) }
        #expect(failure.message.contains("maxNodes"))
    }

    @Test("projection counters fail closed on arithmetic overflow")
    func overflow() throws {
        var counts = try ProjectionCounts(.init(maxNodes: Int.max))
        try counts.admit(nodes: Int.max, collection: "items")
        let failure = try #require(throws: ContentLiquidError.self) { try counts.admit(nodes: 1, collection: "items") }
        #expect(failure.message.contains("maxNodes"))
    }

    @Test("cancelled ordinary projection propagates cancellation")
    func cancellation() async throws {
        let snapshot = try await load(blogFiles, blogConfiguration)
        let cancelled = await Task { () -> Bool in
            withUnsafeCurrentTask { $0?.cancel() }
            do { _ = try ContentLiquid(snapshot: snapshot); return false }
            catch is CancellationError { return true }
            catch { return false }
        }.value
        #expect(cancelled)
    }

    @Test("cancellation interrupts projection construction counters")
    func cancellationDuringConstruction() async {
        let cancelled = await Task { () -> Bool in
            var checks = 0
            do {
                var counts = try ProjectionCounts(.init())
                for _ in 0..<10 {
                    try counts.admit(nodes: 1, collection: "items", checkpoint: {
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

    @Test("negative and excessive projection limits are rejected")
    func invalidPolicies() async throws {
        let snapshot = try await load(blogFiles, blogConfiguration)
        for limits in [ContentLiquid.ProjectionLimits(maxNodes: -1), .init(maxDepth: 129)] {
            let failure = try #require(throws: ContentLiquidError.self) {
                try ContentLiquid(snapshot: snapshot, options: .init(projectionLimits: limits))
            }
            #expect(failure.message.contains("invalid projection limits"))
        }
    }

    @Test("ID indexes and repeated view projections consume temporary slots")
    func repeatedSlots() async throws {
        let files = ["schema.json": "{}", "item.json": #"{"slug":"a"}"#]
        let collection = ContentCollectionDefinition.records("items", sources: [.file("item.json")], schema: "schema.json", id: .field("/slug"))
        let base = try await load(files, .init(collections: [collection]))
        let withView = try await load(files, .init(collections: [collection], views: [.init("again", from: "items")]))
        _ = try ContentLiquid(snapshot: base, options: .init(projectionLimits: .init(maxSlots: 9)))
        let failure = try #require(throws: ContentLiquidError.self) {
            try ContentLiquid(snapshot: withView, options: .init(projectionLimits: .init(maxSlots: 9)))
        }
        #expect(failure.message.contains("maxSlots"))
        _ = try ContentLiquid(snapshot: withView, options: .init(projectionLimits: .init(maxSlots: 14)))
    }
}
