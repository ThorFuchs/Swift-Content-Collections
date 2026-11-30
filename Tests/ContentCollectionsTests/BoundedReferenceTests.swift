import ContentCollections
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
}
