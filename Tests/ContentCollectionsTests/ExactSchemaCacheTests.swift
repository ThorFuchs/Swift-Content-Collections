import ContentCollections
import Foundation
import JSON
import Testing

#if os(Linux)
@Suite("Exact schema file identity")
struct ExactSchemaCacheTests {
    private let composed = "schemas/\u{00E9}.json"
    private let decomposed = "schemas/e\u{0301}.json"

    private func fixture(_ secondType: String) throws -> TempContent {
        let root = try TempContent(["first.json": #"{"value":"yes"}"#,
                                    "second.json": secondType == "integer" ? #"{"value":3}"# : #"{"value":"yes"}"#])
        try root.write(composed, #"{"$schema":"https://json-schema.org/draft/2020-12/schema","properties":{"value":{"type":"string","title":"First"}}}"#)
        try root.write(decomposed, #"{"$schema":"https://json-schema.org/draft/2020-12/schema","properties":{"value":{"type":"\#(secondType)","title":"Second"}}}"#)
        return root
    }

    private var configuration: ContentConfiguration {
        .init(collections: [
            .records("first", sources: [.file("first.json")], schema: composed),
            .records("second", sources: [.file("second.json")], schema: decomposed)
        ])
    }

    @Test("canonically equivalent file names compile separate validators")
    func distinctValidators() async throws {
        let root = try fixture("integer")
        let snapshot = try await root.load(configuration)
        #expect(try snapshot.records("second").count == 1)
    }

    @Test("canonically equivalent file names keep separate annotations")
    func distinctAnnotations() async throws {
        let root = try fixture("string")
        let snapshot = try await root.load(configuration)
        #expect(try snapshot.annotations(in: "first")[JSONKey("value")]?.title == "First")
        #expect(try snapshot.annotations(in: "second")[JSONKey("value")]?.title == "Second")
        let identical = try await root.load(configuration)
        #expect(snapshot.generation == identical.generation)
        try root.write(decomposed, #"{"$schema":"https://json-schema.org/draft/2020-12/schema","properties":{"value":{"type":"string","title":"Revised"}}}"#)
        let changed = try await root.load(configuration)
        #expect(snapshot.generation != changed.generation)
        #expect(try snapshot.annotations(in: "second")[JSONKey("value")]?.title == "Second")
        #expect(try changed.annotations(in: "second")[JSONKey("value")]?.title == "Revised")
    }
}
#endif
