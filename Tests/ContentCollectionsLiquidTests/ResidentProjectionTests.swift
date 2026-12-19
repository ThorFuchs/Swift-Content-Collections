// Compiled only with the `Liquid` package trait (on by default); see ADR 0021.
#if Liquid
import ContentCollections
import ContentCollectionsLiquid
import Liquid
import Testing

private let files = [
    "post.schema.json": #"{"$schema":"https://json-schema.org/draft/2020-12/schema","type":"object","required":["title","date","details"],"properties":{"title":{"type":"string"},"date":{"type":"string"},"details":{"type":"object","required":["items"],"properties":{"items":{"type":"array"}}},"editor":{"type":["string","null"]}}}"#,
    "site.schema.json": #"{"$schema":"https://json-schema.org/draft/2020-12/schema","type":"object","required":["title"],"properties":{"title":{"type":"string"}}}"#,
    "posts/a.json": #"{"title":"Alpha","date":"2026-01-01","details":{"items":[1,null,"é"]},"editor":null}"#,
    "posts/b.json": #"{"title":"Beta","date":"2026-02-01","details":{"items":[2]}}"#,
    "site.json": #"{"title":"Example"}"#,
]

private let configuration = ContentConfiguration(collections: [
    .records("posts", sources: [.directory("posts")], schema: "post.schema.json", id: .fileStem),
    .document("site", sources: [.file("site.json")], schema: "site.schema.json"),
], views: [.init("recent", from: "posts", sort: [.descending("/date")])])

private func residentRender(_ source: String, _ liquid: ContentLiquid) async throws -> String {
    let template = try LiquidTemplate(source, extensionProfile: .closedSystemV1)
    return try await liquid.engine().render(template, environment: liquid.residentEnvironment(), registry: LiquidTemplateRegistry([]))
}

private func member(_ name: String, of value: LiquidSystemValue) -> LiquidSystemValue? {
    guard case .decorated(let decoration) = value, case .object(let entries) = decoration.primary else { return nil }
    return entries.first { $0.name == name }?.value
}

@Suite("Resident Liquid projection")
struct ResidentProjectionTests {
    @Test("schema-invalid content is rejected before projection")
    func validation() async throws {
        var invalid = files
        invalid["posts/a.json"] = #"{"title":7,"date":"2026-01-01","details":{"items":[]}}"#
        await #expect(throws: ContentLoadFailure.self) { try await load(invalid, configuration) }
    }

    @Test("validated collections, nested values, null and named views render through the closed system")
    func rendering() async throws {
        let snapshot = try await load(files, configuration)
        let liquid = try ContentLiquid(snapshot: snapshot)
        let output = try await residentRender("""
        {{ collections.site.title }}|{{ collections.site.title.$value }}|\
        {% for p in collections.posts %}{{ p.id.$value }}={{ p.title }}:{{ p.source.$value }}:{{ p.details.items[0].$value }};{% endfor %}|\
        {{ collections.posts[0].details.items[2].$value }}|\
        {% for p in views.recent %}{{ p.title.$value }};{% endfor %}|\
        {% if collections.posts[0].editor == nil %}null{% endif %}|\
        {% if collections.posts[0].missing == nil %}equal{% else %}missing{% endif %}
        """, liquid)
        #expect(output == "Example|Example|a=Alpha:posts/a.json:1;b=Beta:posts/b.json:2;|é|Beta;Alpha;|null|missing")
        let missingTest = "{% if collections.posts[0].missing == nil %}equal{% else %}missing{% endif %}"
        #expect(try await residentRender(missingTest, liquid) == render(missingTest, liquid))

        let env = try liquid.residentEnvironment()
        let collections = try #require(env.entries.first { $0.name == "collections" }?.value)
        let posts = try #require(member("posts", of: collections))
        guard case .decorated(let array) = posts, case .array(let entries) = array.primary else {
            Issue.record("Expected resident posts array"); return
        }
        let editor = try #require(member("editor", of: entries[0]))
        guard case .decorated(let null) = editor, case .ordinary(.null) = null.primary else {
            Issue.record("Explicit null was not retained"); return
        }
        #expect(member("missing", of: entries[0]).map { _ in true } == nil)
    }

    @Test("unavailable products and extraction report native Liquid errors")
    func unavailable() async throws {
        let liquid = try ContentLiquid(snapshot: try await load(files, configuration))
        await #expect(throws: LiquidSystemError.unavailable(property: .html, state: .notRequested)) {
            try await residentRender("{{ collections.site.title.$html }}", liquid)
        }
        await #expect(throws: LiquidSystemError.unavailable(property: .descriptor, state: .notAdmitted)) {
            try await residentRender("{{ collections.site.$value.title.$descriptor }}", liquid)
        }
    }

    @Test("grouped views retain order and lookup filters return ordinary values")
    func groupsAndFilters() async throws {
        let liquid = try ContentLiquid(snapshot: try await load(blogFiles, blogConfiguration))
        let groups = "{% for g in views.byTag %}{{ g.key.$value }}={% for p in g.entries %}{{ p.id.$value }}{% unless forloop.last %}+{% endunless %}{% endfor %};{% endfor %}"
        #expect(try await residentRender(groups, liquid) == "swift=a;web=a+b;")
        #expect(try await residentRender("{% assign a = 'ada' | content_ref: 'authors' %}{{ a.name }}", liquid) == "Ada")
        await #expect(throws: LiquidSystemError.unavailable(property: .value, state: .notAdmitted)) {
            try await residentRender("{% assign a = 'ada' | content_ref: 'authors' %}{{ a.name.$value }}", liquid)
        }
    }

    @Test("numeric policies apply before native environment admission")
    func numbers() async throws {
        let input = ["schema.json": anySchema, "n.json": #"{"tenth":0.1,"big":12345678901234567890.25}"#]
        let config = ContentConfiguration(collections: [.document("n", sources: [.file("n.json")], schema: "schema.json")])
        let snapshot = try await load(input, config)
        let error = try #require(throws: ContentLiquidError.self) { try ContentLiquid(snapshot: snapshot) }
        #expect(error.pointer == "/big")
        let liquid = try ContentLiquid(snapshot: snapshot, options: .init(numbers: .string))
        #expect(try await residentRender("{{ collections.n.tenth.$value }}|{{ collections.n.big.$value }}", liquid) == "0.1|12345678901234567890.25")
    }

    @Test("native admission limits and cancellation are propagated")
    func admission() async throws {
        let liquid = try ContentLiquid(snapshot: try await load(files, configuration))
        #expect(throws: LiquidSystemEnvironment.AdmissionError.limitExceeded("systemNodes")) {
            try liquid.residentEnvironment(limits: .init(nodes: 0))
        }
        let task = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            return try liquid.residentEnvironment()
        }
        await #expect(throws: CancellationError.self) { try await task.value }
    }

    @Test("nested projection retains data colliding with reserved fields")
    func collisions() async throws {
        let input = ["schema.json": anySchema, "items/x.json": #"{"id":"own"}"#]
        let config = ContentConfiguration(collections: [.records("items", sources: [.directory("items")], schema: "schema.json", id: .fileStem)])
        let snapshot = try await load(input, config)
        #expect(throws: ContentLiquidError.self) { try ContentLiquid(snapshot: snapshot) }
        let liquid = try ContentLiquid(snapshot: snapshot, options: .init(projection: .nested))
        #expect(try await residentRender("{{ collections.items[0].id.$value }}/{{ collections.items[0].data.id.$value }}", liquid) == "x/own")
    }
}
#endif
