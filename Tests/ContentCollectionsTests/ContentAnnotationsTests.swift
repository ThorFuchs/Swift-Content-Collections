import ContentCollections
import Foundation
import JSON
import Testing

private let annotationSchema = #"""
{
  "$schema":"https://json-schema.org/draft/2020-12/schema",
  "type":"object",
  "properties":{
    "price":{"type":"number","title":"Price <EUR>","description":"Exact cafe\u0301 cost","deprecated":false},
    "legacy":{"type":["string","null"],"title":"","deprecated":true},
    "plain":{"type":"string"},
    "emptyDescription":{"type":"string","description":""},
    "nested":{"type":"object","properties":{"inner":{"title":"Not exposed"}}},
    "array":{"type":"array","items":{"title":"Not exposed"}},
    "é":{"type":"string","title":"Composed"},
    "e\u0301":{"type":"string","title":"Decomposed"},
    "viaRef":{"$ref":"#/$defs/referenced"}
  },
  "$defs":{"referenced":{"type":"string","title":"Not exposed"}},
  "allOf":[{"properties":{"viaAllOf":{"title":"Not exposed"}}}]
}
"""#
private let annotationData = #"{"price":1.5,"legacy":null,"plain":"ok","nested":{"inner":"v"},"array":["v"],"é":"one","e\u0301":"two","viaRef":"v","viaAllOf":"v"}"#
private let annotationConfig = ContentConfiguration(collections: [
    .records("items", sources: [.directory("items")], schema: "schema.json"),
])

@Suite("Authored annotation catalogue")
struct ContentAnnotationsTests {
    @Test("direct annotations preserve exact keys, empty strings, false and absence")
    func catalogue() async throws {
        let root = try TempContent(["schema.json": annotationSchema, "items/a.json": annotationData])
        let snapshot = try await root.load(annotationConfig)
        let annotations = try snapshot.annotations(in: "items")
        let price = try #require(annotations[JSONKey("price")])
        #expect(price.title == "Price <EUR>")
        #expect(price.description?.utf8.elementsEqual("Exact cafe\u{301} cost".utf8) == true)
        #expect(price.deprecated == false)
        let legacy = try #require(annotations[JSONKey("legacy")])
        #expect(legacy.title == "")
        #expect(legacy.description == nil)
        #expect(legacy.deprecated == true)
        #expect(annotations[JSONKey("é")]?.title == "Composed")
        #expect(annotations[JSONKey("e\u{301}")]?.title == "Decomposed")
        #expect(annotations[JSONKey("plain")].map { _ in true } == nil)
        #expect(annotations[JSONKey("emptyDescription")]?.description == "")
        #expect(annotations[JSONKey("emptyDescription")]?.deprecated == nil)
        #expect(annotations[JSONKey("nested")].map { _ in true } == nil)
        #expect(annotations[JSONKey("array")].map { _ in true } == nil)
        #expect(annotations[JSONKey("viaRef")].map { _ in true } == nil)
        #expect(annotations[JSONKey("viaAllOf")].map { _ in true } == nil)
        let unknown = try #require(throws: ContentError.self) { try snapshot.annotations(in: "unknown") }
        #expect(unknown.code == .unknownCollection)
        #expect(unknown.collection == "unknown")
    }

    @Test("schema annotations belong to each successful generation and failed reload preserves the last")
    func lifetime() async throws {
        let root = try TempContent(["schema.json": annotationSchema, "items/a.json": annotationData])
        let store = ContentStore(root: root.url, configuration: annotationConfig)
        let first = try await store.reload()
        try root.write("schema.json", annotationSchema.replacingOccurrences(of: "Price <EUR>", with: "Changed price"))
        let second = try await store.reload()
        #expect(first.generation != second.generation)
        #expect(try first.annotations(in: "items")[JSONKey("price")]?.title == "Price <EUR>")
        #expect(try second.annotations(in: "items")[JSONKey("price")]?.title == "Changed price")
        try root.write("items/a.json", #"{"price":"bad"}"#)
        await #expect(throws: ContentLoadFailure.self) { try await store.reload() }
        #expect(await store.current === second)
        #expect(try await store.current?.annotations(in: "items")[JSONKey("price")]?.title == "Changed price")
        try root.write("items/a.json", annotationData)
        try root.write("schema.json", #"{"$schema":"https://json-schema.org/draft/2020-12/schema","properties":{"price":{"title":7}}}"#)
        await #expect(throws: ContentLoadFailure.self) { try await store.reload() }
        #expect(await store.current === second)
    }

    @Test("malformed direct annotation types are rejected rather than coerced")
    func malformed() async throws {
        for (keyword, value) in [("title", "7"), ("description", "false"), ("deprecated", "\"yes\"")] {
            let schema = #"{"$schema":"https://json-schema.org/draft/2020-12/schema","properties":{"price":{\#(String(reflecting: keyword)):\#(value)}}}"#
            let root = try TempContent(["schema.json": schema, "items/a.json": #"{"price":1}"#])
            let failure = try #require(await root.failure(annotationConfig))
            #expect(failure.codes.contains(.invalidSchema))
            #expect(failure.errors.contains { $0.pointer == "/properties/price/\(keyword)" })
        }
    }
}
