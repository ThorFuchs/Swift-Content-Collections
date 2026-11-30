@testable import ContentCollections
import Foundation
import JSON
import Testing

@Suite("Bounded ordinary references")
struct BoundedReferenceTests {
    private func fixture() throws -> TempContent {
        try TempContent(["schema.json": "{}", "people/a.json": #"{"id":"a"}"#,
                         "items/a.json": #"{"owners":["a","a","a"]}"#])
    }

    private func configuration(_ limits: ContentLimits) -> ContentConfiguration {
        .init(collections: [
            .records("items", sources: [.file("items/a.json")], schema: "schema.json",
                     references: ["/owners/*": "people"]),
            .records("people", sources: [.file("people/a.json")], schema: "schema.json", id: .field("/id")),
        ], limits: limits)
    }

    @Test("wildcard reference occurrences obey a finite aggregate ceiling")
    func occurrenceLimit() async throws {
        let root = try fixture()
        let failure = try #require(await root.failure(configuration(.init(maxReferenceOccurrences: 2))))
        #expect(failure.codes.contains(.limitExceeded))
        #expect(failure.errors.contains { $0.message.contains("maxReferenceOccurrences") })
    }

    @Test("ordinary reference traversal obeys a finite work ceiling")
    func traversalLimit() async throws {
        let root = try fixture()
        let failure = try #require(await root.failure(configuration(.init(maxReferenceWork: 1))))
        #expect(failure.codes.contains(.limitExceeded))
        #expect(failure.errors.contains { $0.message.contains("maxReferenceWork") })
    }

    @Test("streamed wildcard matches retain document order and exact key identity")
    func exactOrder() throws {
        let input = try json(#"{"é":["wrong"],"e\u0301":[["a",null],["b"]]}"#)
        let pattern = try #require(ReferencePattern("/e\u{301}/*/*"))
        var counts = ReferenceTraversalCounts()
        var pointers: [String] = []
        try pattern.visit(in: input, counts: &counts, limits: .default, collection: "items", location: .init(file: "items/a.json")) { match in
            switch match {
            case .value(let pointer, _), .null(let pointer), .wrongKind(let pointer, _): pointers.append(pointer)
            }
        }
        #expect(pointers == ["/e\u{301}/0/0", "/e\u{301}/0/1", "/e\u{301}/1/0"])
        #expect(counts.occurrences == 3)
    }

    @Test("checked traversal counters fail closed on overflow")
    func counterOverflow() throws {
        let pattern = try #require(ReferencePattern("/x"))
        var counts = ReferenceTraversalCounts(work: Int.max, occurrences: 0)
        let failure = try #require(throws: ContentError.self) {
            try pattern.visit(in: try json(#"{"x":1}"#), counts: &counts, limits: .init(maxReferenceWork: Int.max),
                              collection: "items", location: .init(file: "item.json")) { _ in }
        }
        #expect(failure.code == .limitExceeded)
        #expect(failure.message.contains("maxReferenceWork"))
    }

    @Test("cancellation interrupts wildcard traversal")
    func cancellation() async throws {
        let pattern = try #require(ReferencePattern("/owners/*"))
        let input = try json(#"{"owners":["a","a","a"]}"#)
        let cancelled = await Task { () -> Bool in
            var counts = ReferenceTraversalCounts()
            var checks = 0
            do {
                try pattern.visit(in: input, counts: &counts, limits: .default, collection: "items", location: .init(file: "item.json"), checkpoint: {
                    checks += 1
                    if checks == 4 { withUnsafeCurrentTask { $0?.cancel() } }
                    try Task.checkCancellation()
                }) { _ in }
                return false
            } catch is CancellationError { return checks == 4 }
            catch { return false }
        }.value
        #expect(cancelled)
    }

    @Test("cancellation during the final reference match is propagated")
    func cancellationAtFinalMatch() async throws {
        let pattern = try #require(ReferencePattern("/owner"))
        let input = try json(#"{"owner":"a"}"#)
        let cancelled = await Task { () -> Bool in
            var counts = ReferenceTraversalCounts()
            do {
                try pattern.visit(in: input, counts: &counts, limits: .default, collection: "items", location: .init(file: "item.json")) { _ in
                    withUnsafeCurrentTask { $0?.cancel() }
                }
                return false
            } catch is CancellationError { return true }
            catch { return false }
        }.value
        #expect(cancelled)
    }

    @Test("failed reference admission leaves the committed snapshot unchanged")
    func failedReload() async throws {
        let root = try fixture()
        try root.write("items/a.json", #"{"owners":["a"]}"#)
        let store = ContentStore(root: root.url, configuration: configuration(.init(maxReferenceOccurrences: 2)))
        let prior = try await store.reload()
        try root.write("items/a.json", #"{"owners":["a","a","a"]}"#)
        await #expect(throws: ContentLoadFailure.self) { try await store.reload() }
        #expect(await store.current === prior)
    }

    @Test("ordinary reference limits are aggregate across source entries")
    func aggregateAcrossEntries() async throws {
        let root = try fixture()
        try root.write("items/a.json", #"{"owners":["a","a"]}"#)
        try root.write("items/b.json", #"{"owners":["a","a"]}"#)
        let config = ContentConfiguration(collections: [
            .records("items", sources: [.directory("items")], schema: "schema.json", references: ["/owners/*": "people"]),
            .records("people", sources: [.file("people/a.json")], schema: "schema.json", id: .field("/id")),
        ], limits: .init(maxReferenceOccurrences: 3))
        let failure = try #require(await root.failure(config))
        let error = try #require(failure.first(.limitExceeded))
        #expect(error.location?.file == "items/b.json")
    }

    @Test("snapshot resolution propagates cancellation")
    func resolutionCancellation() async throws {
        let root = try fixture()
        let snapshot = try await root.load(configuration(.default))
        let entry = try snapshot.records("items")[0]
        let cancelled = await Task { () -> Bool in
            withUnsafeCurrentTask { $0?.cancel() }
            do { _ = try snapshot.resolveAll(entry, at: "/owners/*"); return false }
            catch is CancellationError { return true }
            catch { return false }
        }.value
        #expect(cancelled)
    }

    @Test("nondefault reference policies affect generation identity")
    func policyIdentity() async throws {
        let root = try fixture()
        let first = try await root.load(configuration(.init(maxReferenceWork: 1000)))
        let second = try await root.load(configuration(.init(maxReferenceWork: 1001)))
        #expect(first.generation != second.generation)
    }
}
