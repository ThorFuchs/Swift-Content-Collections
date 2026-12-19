// Compiled only with the `Liquid` package trait (on by default); see ADR 0021.
#if Liquid
import ContentCollections
import ContentCollectionsLiquid
import Liquid
import Testing

@Suite("Exact ordinary Liquid identity")
struct ExactLiquidIdentityTests {
    @Test("ordinary lookups refuse a byte-distinct ID when only its canonical equivalent exists")
    func noCanonicalFallback() async throws {
        let files = ["schema.json": anySchema,
                     "authors/a.json": #"{"slug":"\u00e9","name":"Composed"}"#,
                     "posts/p.json": #"{"author":"e\u0301","editors":["e\u0301"]}"#]
        let configuration = ContentConfiguration(collections: [
            .records("authors", sources: [.directory("authors")], schema: "schema.json", id: .field("/slug")),
            .records("posts", sources: [.directory("posts")], schema: "schema.json")
        ])
        let projection = try ContentLiquid(snapshot: try await load(files, configuration))
        #expect(projection.entry("authors", id: "e\u{0301}") == nil)
        await #expect(throws: (any Error).self) {
            try await render("{{ collections.posts[0].author | content_ref: 'authors' }}", projection)
        }
        await #expect(throws: (any Error).self) {
            try await render("{{ collections.posts[0].editors | content_refs: 'authors' }}", projection)
        }
    }

    @Test("entry lookup and both reference filters distinguish canonically equivalent IDs")
    func exactLookups() async throws {
        let files = [
            "schema.json": anySchema,
            "authors/a.json": #"{"slug":"\u00e9","name":"Composed"}"#,
            "authors/b.json": #"{"slug":"e\u0301","name":"Decomposed"}"#,
            "posts/p.json": #"{"author":"\u00e9","editors":["e\u0301","\u00e9"]}"#,
        ]
        let configuration = ContentConfiguration(collections: [
            .records("authors", sources: [.directory("authors")], schema: "schema.json", id: .field("/slug")),
            .records("posts", sources: [.directory("posts")], schema: "schema.json", id: .fileStem,
                     references: ["/author": "authors", "/editors/*": "authors"]),
        ])
        let projection = try ContentLiquid(snapshot: try await load(files, configuration))
        guard case .object(let first)? = projection.entry("authors", id: "\u{00E9}"),
              case .object(let second)? = projection.entry("authors", id: "e\u{0301}") else {
            Issue.record("Both exact IDs must be present"); return
        }
        #expect(first["name"] == .string("Composed"))
        #expect(second["name"] == .string("Decomposed"))
        let output = try await render("""
        {% assign p = collections.posts[0] %}{{ p.author | content_ref: 'authors' | map: 'name' }}|
        {% assign editors = p.editors | content_refs: 'authors' %}{% for e in editors %}{{ e.name }};{% endfor %}
        """, projection)
        #expect(output == "Composed|\nDecomposed;Composed;")
    }
}
#endif
