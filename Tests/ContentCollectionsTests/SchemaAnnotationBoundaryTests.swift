import ContentCollections
import JSON
import JSONSchema
import Testing

private let dialect = "https://json-schema.org/draft/2020-12/schema"
private let configuration = ContentConfiguration(collections: [
    .records("items", sources: [.directory("items")], schema: "schema.json", id: .fileStem),
])

/// What JSON Schema's own evaluation reports, next to what the snapshot exposes.
private func evaluationKeywords(_ schema: String, _ instance: String) throws -> [String] {
    let plan = try JSONSchemaCompiler().compile(JSONSchemaDocument(json(schema)))
    let result = try JSONSchemaValidator(options: .init(collectAnnotations: true)).validate(json(instance), against: plan)
    #expect(result.isValid)
    return result.annotations.map(\.keyword.string)
}

/// `ContentSnapshot.annotations(in:)` lists `title`, `description` and `deprecated` as authored directly
/// under `properties`. It is not the annotation output of a JSON Schema evaluation.
@Suite("Schema annotations on the load path")
struct SchemaAnnotationBoundaryTests {
    @Test("contentSchema without contentMediaType loads and is no evaluation annotation")
    func contentSchemaAlone() async throws {
        let schema = #"""
        {"$schema":"\#(dialect)","type":"object",
         "properties":{"payload":{"type":"string","title":"Payload","contentSchema":{"type":"number","title":"Inner"}}}}
        """#
        let data = #"{"payload":"not a number"}"#
        let snapshot = try await TempContent(["schema.json": schema, "items/a.json": data]).load(configuration)
        let entry = try #require(try snapshot.entry("items", id: "a"))
        #expect(try entry.data == json(data))
        let catalogue = try snapshot.annotations(in: "items")
        #expect(catalogue.count == 1)
        #expect(catalogue["payload"]?.title == "Payload")

        #expect(try evaluationKeywords(schema, data).contains("contentSchema") == false)
        let typed = schema.replacingOccurrences(of: #""contentSchema""#, with: #""contentMediaType":"application/json","contentSchema""#)
        #expect(try evaluationKeywords(typed, data).contains("contentSchema"))
    }

    @Test("propertyNames annotations describe names and never reach the property values")
    func propertyNamesAnnotations() async throws {
        let schema = #"""
        {"$schema":"\#(dialect)","type":"object","propertyNames":{"pattern":"^[a-z]+$","title":"Lowercase name"},
         "properties":{"price":{"type":"number"}}}
        """#
        let data = #"{"price":4.90}"#
        let snapshot = try await TempContent(["schema.json": schema, "items/a.json": data]).load(configuration)
        #expect(try snapshot.annotations(in: "items").isEmpty)
        #expect(try evaluationKeywords(schema, data).contains("title") == false)
    }

    @Test("an invalid property name reports file, line, pointer and schema path, and keeps the snapshot")
    func invalidPropertyName() async throws {
        let schema = #"{"$schema":"\#(dialect)","type":"object","propertyNames":{"pattern":"^[a-z]+$"}}"#
        let content = try TempContent(["schema.json": schema, "items/a.json": #"{"price":1}"#])
        let store = ContentStore(root: content.url, configuration: configuration)
        let first = try await store.reload()
        try content.write("items/a.json", "{\n  \"price\": 1,\n  \"Bad/Key\": 2\n}")
        let failure = try #require(await #expect(throws: ContentLoadFailure.self) { try await store.reload() })
        #expect(failure.errors.count == 1)
        let error = try #require(failure.errors.first)
        #expect(error.code == .schemaViolation)
        #expect(error.collection == "items")
        #expect(error.description == """
            items/a.json:3 [items]: schemaViolation: string does not match the required pattern \
            (at /Bad~1Key) (schema /propertyNames/pattern)
            """)
        #expect(await store.current === first)
    }

    @Test("a nested $schema may repeat the dialect in effect, and no other")
    func repeatedDialect() async throws {
        func schema(_ nested: String) -> String {
            #"{"$schema":"\#(dialect)","type":"object","properties":{"price":{"$schema":"\#(nested)","type":"number","title":"Price"}}}"#
        }
        let content = try TempContent(["schema.json": schema(dialect), "items/a.json": #"{"price":4.90}"#])
        let store = ContentStore(root: content.url, configuration: configuration)
        let first = try await store.reload()
        #expect(try first.annotations(in: "items")["price"]?.title == "Price")

        // The repeated dialect does not weaken validation below it.
        try content.write("items/a.json", #"{"price":"4.90"}"#)
        let violation = try #require(await #expect(throws: ContentLoadFailure.self) { try await store.reload() })
        #expect(violation.codes == [.schemaViolation])
        #expect(violation.errors.first?.pointer == "/price")

        try content.write("schema.json", schema("http://json-schema.org/draft-07/schema#"))
        let rejected = try #require(await #expect(throws: ContentLoadFailure.self) { try await store.reload() })
        #expect(rejected.first(.invalidSchema)?.pointer == "/properties/price")
        #expect(await store.current === first)
    }
}
