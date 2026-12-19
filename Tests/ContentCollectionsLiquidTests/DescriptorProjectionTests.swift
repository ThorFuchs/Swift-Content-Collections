// Compiled only with the `Liquid` package trait (on by default); see ADR 0021.
#if Liquid
import ContentCollections
import ContentCollectionsLiquid
import ContentCollectionsMarkdown
import ContentCollectionsYAML
import Foundation
import JSON
import Liquid
import Testing

private let schema = #"""
{
 "$schema":"https://json-schema.org/draft/2020-12/schema","type":"object",
 "properties":{
  "price":{"type":"number","title":"Price <EUR>","description":"Exact café cost","deprecated":false},
  "legacy":{"type":["string","null"],"title":"","deprecated":true},
  "currency":{"type":"string","title":"Currency"},
  "plain":{"type":"string"},"group":{"type":"string"},
  "nested":{"type":"object","properties":{"inner":{"title":"Nested hidden"}}},
  "array":{"type":"array","items":{"title":"Item hidden"}},
  "é":{"type":"string","title":"Composed"},"e\u0301":{"type":"string","title":"Decomposed"},
  "viaRef":{"$ref":"#/$defs/ref"},"source":{"title":"Not source metadata"},
  "missing":{"title":"This very long annotation belongs to a missing field and must never be admitted as a descriptor"}
 },
 "$defs":{"ref":{"type":"string","title":"Reference hidden"}},
 "allOf":[{"properties":{"viaAllOf":{"title":"Composition hidden"}}}]
}
"""#
private let data = #"{"price":1.5,"legacy":null,"plain":"ok","group":"g","nested":{"inner":"v"},"array":["v"],"é":"one","e\u0301":"two","viaRef":"v","viaAllOf":"v"}"#
private let otherSchema = #"{"$schema":"https://json-schema.org/draft/2020-12/schema","type":"object","properties":{"price":{"title":"Other price"},"id":{"title":"Authored ID"},"source":{"title":"Authored source"}}}"#
private let files = [
 "schema.json": schema, "items/a.json": data, "items/b.json": data,
 "other.schema.json": otherSchema, "others/a.json": #"{"id":"authored","price":2}"#,
]
private func config() throws -> ContentConfiguration {
    ContentConfiguration(collections: [
        .records("items", sources: [.directory("items")], schema: "schema.json", id: .none, defaults: try JSON.parse(#"{"currency":"EUR"}"#)),
        .records("others", sources: [.directory("others")], schema: "other.schema.json", id: .fileStem),
    ], views: [.init("allItems", from: "items"), .init("groupedItems", from: "items", groupBy: "/group")])
}
private func liquid() async throws -> ContentLiquid {
    try ContentLiquid(snapshot: try await load(files, config()), options: .init(projections: ["others": .nested]))
}
private func renderDescriptor(_ source: String, _ projection: ContentLiquid, _ environment: LiquidSystemEnvironment,
                              registry: LiquidTemplateRegistry? = nil) async throws -> String {
    let template = try LiquidTemplate(source, extensionProfile: .closedSystemV1)
    let selected: LiquidTemplateRegistry
    if let registry { selected = registry } else { selected = try LiquidTemplateRegistry([]) }
    return try await projection.engine().render(template, environment: environment, registry: selected)
}

@Suite("Resident authored descriptors")
struct DescriptorProjectionTests {
    @Test("authored fields, defaults and null render with direct descriptors across views")
    func association() async throws {
        let projection = try await liquid()
        let snapshot = projection.snapshot
        #expect(try snapshot.records("items").allSatisfy { $0.id == nil })
        #expect(try snapshot.records("items").count == 2)
        let environment = try projection.residentEnvironment(descriptors: ["items", "others"])
        let source = """
        {% for p in collections.items %}{{ p.price }}:{{ p.price.$descriptor.title | escape }}:{{ p.price.$descriptor.description }}:\
        {% if p.price.$descriptor.deprecated %}yes{% else %}no{% endif %}:\
        {% if p.legacy.$descriptor.deprecated %}yes{% else %}no{% endif %}:{{ p.currency.$descriptor.title }};{% endfor %}|\
        {{ views.allItems[1].price.$descriptor.title }}|\
        {{ views.groupedItems[0].entries[0].price.$descriptor.title }}|\
        {{ collections.others[0].data.price.$descriptor.title }}|{{ collections.others[0].data.id.$descriptor.title }}|\
        {{ collections.items[0]['é'].$descriptor.title }}|{{ collections.items[0]['e\u{301}'].$descriptor.title }}
        """
        let expected = "1.5:Price &lt;EUR&gt;:Exact café cost:no:yes:Currency;1.5:Price &lt;EUR&gt;:Exact café cost:no:yes:Currency;|Price <EUR>|Price <EUR>|Other price|Authored ID|Composed|Decomposed"
        let output = try await renderDescriptor(source, projection, environment)
        #expect(output.utf8.elementsEqual(expected.utf8))
        let registry = try LiquidTemplateRegistry([.init("product", .raw("{{ product.price.$descriptor.title | escape }}"))])
        #expect(try await renderDescriptor("{% render 'product' with collections.items[0] as product %}", projection, environment, registry: registry) == "Price &lt;EUR&gt;")
        #expect(try await renderDescriptor("{{ collections.items[0].legacy.$descriptor.title }}", projection, environment) == "")
        let annotations = try snapshot.annotations(in: "items")
        #expect(annotations[JSONKey("legacy")]?.title == "")
        #expect(annotations[JSONKey("price")]?.deprecated == false)
    }

    @Test("unsupported and missing metadata remain unavailable; synthetic fields are not annotated")
    func unavailable() async throws {
        let projection = try await liquid()
        let environment = try projection.residentEnvironment(descriptors: ["items", "others"])
        let queries = ["collections.items[0].plain", "collections.items[0].missing", "collections.items[0].nested.inner", "collections.items[0].array[0]", "collections.items[0].viaRef", "collections.items[0].viaAllOf", "collections.items[0].source", "collections.others[0].id", "collections.others[0].source"]
        for query in queries {
            await #expect(throws: LiquidSystemError.unavailable(property: .descriptor, state: .notAdmitted)) {
                try await renderDescriptor("{{ \(query).$descriptor }}", projection, environment)
            }
        }
        #expect(try await renderDescriptor("{{ collections.items[0].price.$descriptor.type }}|{{ collections.items[0].price.$descriptor.required }}|{{ collections.items[0].price.$descriptor.nullable }}", projection, environment) == "||")
        let itemsOnly = try projection.residentEnvironment(descriptors: ["items"])
        await #expect(throws: LiquidSystemError.unavailable(property: .descriptor, state: .notAdmitted)) {
            try await renderDescriptor("{{ collections.others[0].data.price.$descriptor }}", projection, itemsOnly)
        }
        let disabled = try projection.residentEnvironment()
        await #expect(throws: LiquidSystemError.unavailable(property: .descriptor, state: .notAdmitted)) {
            try await renderDescriptor("{{ collections.items[0].price.$descriptor }}", projection, disabled)
        }
        let error = try #require(throws: ContentError.self) { try projection.residentEnvironment(descriptors: ["zMissing", "aMissing"]) }
        #expect(error.code == .unknownCollection)
        #expect(error.collection == "aMissing")
    }

    @Test("value extraction and custom filters do not transfer descriptor decorations")
    func extraction() async throws {
        let projection = try await liquid()
        let environment = try projection.residentEnvironment(descriptors: ["items"])
        await #expect(throws: LiquidSystemError.unavailable(property: .descriptor, state: .notAdmitted)) {
            try await renderDescriptor("{{ collections.items[0].$value.price.$descriptor }}", projection, environment)
        }
        let identity = LiquidFilter("identity") { value, _, _ in value }
        let template = try LiquidTemplate("{% assign p = collections.items[0] | identity %}{{ p.price.$descriptor }}", extensionProfile: .closedSystemV1)
        await #expect(throws: LiquidSystemError.unavailable(property: .descriptor, state: .notAdmitted)) {
            try await projection.engine(filters: [identity]).render(template, environment: environment, registry: LiquidTemplateRegistry([]))
        }
        await #expect(throws: LiquidSystemError.unavailable(property: .html, state: .notAdmitted)) {
            try await renderDescriptor("{{ collections.items[0].price.$descriptor.title.$html }}", projection, environment)
        }
    }

    @Test("Markdown HTML and authored descriptors compose without annotating synthetic body")
    func markdownComposition() async throws {
        let schema = #"{"$schema":"https://json-schema.org/draft/2020-12/schema","type":"object","properties":{"title":{"type":"string","title":"Article <title>","description":"Authored heading","deprecated":false},"body":{"title":"Authored only"},"content":{"title":"Authored content"}}}"#
        let files = ["schema.json":schema,"posts/a.md":"---\ntitle: Hello\n---\n# Hi *there*\n"]
        let configuration = ContentConfiguration(collections: [.records("posts", sources:[.directory("posts")], format:.markdown(frontmatter:.yaml), schema:"schema.json")])
        let projection = try ContentLiquid(snapshot: try await load(files, configuration))
        let policy = try ContentLiquid.MarkdownPolicy.trustedLocalAuthors(collections: ["posts"])
        let environment = try projection.residentEnvironment(descriptors: ["posts"], markdown: policy)
        let output = try await renderDescriptor("{{ collections.posts[0].title.$descriptor.title | escape }}|{{ collections.posts[0].title.$descriptor.description }}|{{ collections.posts[0].body.$html }}", projection, environment)
        #expect(output.utf8.elementsEqual("Article &lt;title&gt;|Authored heading|<h1>Hi <em>there</em></h1>\n".utf8))
        await #expect(throws: LiquidSystemError.unavailable(property: .descriptor, state: .notAdmitted)) {
            try await renderDescriptor("{{ collections.posts[0].body.$descriptor }}", projection, environment)
        }
        await #expect(throws: LiquidSystemError.unavailable(property: .descriptor, state: .notAdmitted)) {
            try await renderDescriptor("{{ collections.posts[0].content.$descriptor }}", projection, environment)
        }
    }

    @Test("native per-descriptor and aggregate limits and cancellation propagate")
    func limits() async throws {
        let projection = try await liquid()
        #expect(throws: LiquidSystemDescriptor.AdmissionError.limitExceeded("fields")) {
            try projection.residentEnvironment(descriptors: ["items"], descriptorLimits: .init(fields: 1))
        }
        #expect(throws: LiquidSystemDescriptor.AdmissionError.limitExceeded("textBytes")) {
            try projection.residentEnvironment(descriptors: ["items"], descriptorLimits: .init(textBytes: 1))
        }
        #expect(throws: LiquidSystemEnvironment.AdmissionError.limitExceeded("systemDescriptorFields")) {
            try projection.residentEnvironment(descriptors: ["items"], limits: .init(descriptorFields: 0))
        }
        #expect(throws: LiquidSystemEnvironment.AdmissionError.limitExceeded("systemDescriptorBytes")) {
            try projection.residentEnvironment(descriptors: ["items"], limits: .init(descriptorBytes: 0))
        }
        // Limits apply to admitted descriptors, not annotations on absent fields.
        _ = try projection.residentEnvironment(descriptors: ["items"], descriptorLimits: .init(textBytes: 64))
        let task = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            return try projection.residentEnvironment(descriptors: ["items"])
        }
        await #expect(throws: CancellationError.self) { try await task.value }
        let emptySelection = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            return try projection.residentEnvironment(descriptors: [])
        }
        await #expect(throws: CancellationError.self) { try await emptySelection.value }
    }
}
#endif
