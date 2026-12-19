// Compiled only with the `CLI` package trait (on by default); see ADR 0021.
#if CLI
@testable import ContentCLI
import ContentCollections
import JSON
import Testing

@Suite("Materialized snapshot export")
struct MaterializationExportTests {
    @Test("prepared collections and views export deterministically with exact numbers")
    func export() async throws {
        let files = ["schema.json": #"{"$schema":"https://json-schema.org/draft/2020-12/schema","type":"object"}"#,
                     "items/a.json": #"{"n":9007199254740993.25}"#]
        let a = try Workspace(files), b = try Workspace(files)
        let config = ContentConfiguration(collections: [.records("items", sources: [.directory("items")], schema: "schema.json", id: .fileStem)],
            materializations: [.init("prepared", from: "items", transform: #"{total: (.n * 2)}"#, schema: "schema.json", executionLimits: .init())],
            views: [.init("preparedView", from: "prepared")])
        let first = try await ContentLoader(root: a.url, configuration: config).load()
        let second = try await ContentLoader(root: b.url, configuration: config).load()
        let one = Report.json(try Report.snapshot(first)), two = Report.json(try Report.snapshot(second))
        #expect(one.utf8.elementsEqual(two.utf8))
        let exported = try JSON.parse(one)
        #expect(try JSONPointer(parsing: "/collections/prepared/0/data/total").resolve(in: exported) == JSON.parse("18014398509481986.5"))
        #expect(try JSONPointer(parsing: "/views/preparedView/0/id").resolve(in: exported) == .string("a"))
    }
}
#endif
