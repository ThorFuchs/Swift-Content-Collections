import ContentCollections
import Foundation
import Testing

@Suite("Bounded input admission")
struct InputAdmissionTests {
    @Test("an oversized manifest is rejected at the bootstrap boundary")
    func oversizedManifest() throws {
        let root = try TempContent()
        let manifest = root.url.appendingPathComponent("content.json")
        try Data().write(to: manifest)
        let file = try FileHandle(forWritingTo: manifest)
        try file.truncate(atOffset: UInt64(ContentLimits.default.maxFileBytes) + 1)
        try file.close()

        let failure = try #require(throws: ContentLoadFailure.self) {
            try ContentConfiguration.manifest(root: root.url)
        }
        #expect(failure.codes == [.limitExceeded])
        #expect(failure.errors.first?.location?.file == "content.json")
    }

    @Test("an inline source is subject to the per-input byte limit")
    func oversizedInlineSource() async throws {
        let root = try TempContent(["schema.json": "{}"])
        let input = #"{"value":""# + String(repeating: "a", count: 80) + #""}"#
        let configuration = ContentConfiguration(collections: [
            .records("items", sources: [.inline(name: "large.json", bytes: Array(input.utf8))], schema: "schema.json")
        ], limits: ContentLimits(maxFileBytes: 32))

        let failure = try #require(await root.failure(configuration))
        #expect(failure.codes == [.limitExceeded])
        #expect(failure.errors.first?.location?.file == "large.json")
    }
}
