// Compiled only with the `Liquid` package trait (on by default); see ADR 0021.
#if Liquid
import ContentCollections
import ContentCollectionsLiquid
import ContentCollectionsMarkdown
import ContentCollectionsYAML
import JSON
import Foundation
import Liquid
import Testing

@Suite("Prepared reference bindings in resident Liquid")
struct ReferenceBindingLiquidTests {
    @Test("prepared Markdown articles render author and ordered tag data after all input files are removed")
    func preparedArticle() async throws {
        let schema = #"{"$schema":"https://json-schema.org/draft/2020-12/schema","type":"object"}"#
        let outputSchema = #"{"$schema":"https://json-schema.org/draft/2020-12/schema","type":"object","required":["headline","author","url","labels","total"],"properties":{"headline":{"type":"string","title":"Prepared <heading>"},"author":{"type":"string"},"url":{"type":"string"},"labels":{"type":"array"},"total":{"type":"number"}}}"#
        let files = ["schema.json": schema, "output.schema.json": outputSchema,
                     "authors/ada.yaml": "slug: ada\nname: Ada\nwebsite: https://example.org\nscore: 0.1\n",
                     "tags.json": #"[{"slug":"swift","label":"Swift"},{"slug":"css","label":"CSS"}]"#,
                     "posts/a.md": "---\ntitle: Hello\nauthor: ada\ntags: [swift, css, swift]\n---\n# Hi *there*\n"]
        let configuration = ContentConfiguration(collections: [
            .records("authors", sources: [.directory("authors")], format: .yaml, schema: "schema.json", id: .field("/slug")),
            .records("tags", sources: [.file("tags.json")], format: .json(layout: .array), schema: "schema.json", id: .field("/slug")),
            .records("posts", sources: [.directory("posts")], format: .markdown(frontmatter: .yaml), schema: "schema.json", id: .fileStem,
                     references: ["/author": "authors", "/tags/*": "tags"]),
        ], materializations: [.init("articles", from: "posts",
            transform: #"{headline:.title,author:$author.name,url:$author.website,labels:($tags | map(.label)),total:($author.score + 0.2)}"#,
            schema: "output.schema.json", bindings: [.reference("author", at: "/author"), .reference("tags", at: "/tags/*")], executionLimits: .init())],
           views: [.init("prepared", from: "articles")])
        // The helper deletes the complete temporary source tree before returning the snapshot.
        let snapshot = try await load(files, configuration)
        let source = try #require(try snapshot.entry("posts", id: "a"))
        let article = try #require(try snapshot.entry("articles", id: "a"))
        #expect(article.body == source.body)
        #expect(article.location == source.location)
        #expect(try article.value(at: "/total") == .value(try JSON.parse("0.3")))
        let projection = try ContentLiquid(snapshot: snapshot)
        let policy = try ContentLiquid.MarkdownPolicy.trustedLocalAuthors(collections: ["articles"])
        let environment = try projection.residentEnvironment(descriptors: ["articles"], markdown: policy)
        let text = "{% for article in views.prepared %}{% render 'card' with article as article %}{% endfor %}"
        let partial = "{{ article.headline.$descriptor.title | escape }}={{ article.headline }}:{{ article.author }}:{{ article.url }}:{{ article.labels | join: '/' }}:{{ article.total }}|{{ article.body.$html }}"
        #expect(!text.contains("content_ref") && !partial.contains("content_ref"))
        let template = try LiquidTemplate(text, extensionProfile: .closedSystemV1)
        let registry = try LiquidTemplateRegistry([.init("card", .raw(partial))])
        let html = try await projection.engine().render(template, environment: environment, registry: registry)
        #expect(html.utf8.elementsEqual("Prepared &lt;heading&gt;=Hello:Ada:https://example.org:Swift/CSS/Swift:0.3|<h1>Hi <em>there</em></h1>\n".utf8))
    }
    @Test("a late missing binding preserves the previous prepared body and annotations")
    func failedReloadKeepsBodyAndAnnotations() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("scc-binding-reload-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: root) }
        func write(_ path: String, _ text: String) throws {
            let file = root.appendingPathComponent(path)
            try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data(text.utf8).write(to: file)
        }
        let schema = #"{"$schema":"https://json-schema.org/draft/2020-12/schema","type":"object"}"#
        let output = #"{"$schema":"https://json-schema.org/draft/2020-12/schema","type":"object","properties":{"headline":{"type":"string","title":"Prepared heading"}}}"#
        try write("schema.json", schema)
        try write("output.schema.json", output)
        try write("authors/a.yaml", "slug: ada\nname: Ada\n")
        try write("posts/a.md", "---\ntitle: Hello\nauthor: ada\n---\n# Hi\n")
        let configuration = ContentConfiguration(collections: [
            .records("authors", sources: [.directory("authors")], format: .yaml, schema: "schema.json", id: .field("/slug")),
            .records("posts", sources: [.directory("posts")], format: .markdown(frontmatter: .yaml), schema: "schema.json", id: .fileStem,
                     references: ["/author": "authors"]),
        ], materializations: [.init("articles", from: "posts", transform: "{headline:.title,author:$author.name}",
            schema: "output.schema.json", bindings: [.reference("author", at: "/author")], executionLimits: .init())])
        let store = ContentStore(root: root, configuration: configuration)
        let previous = try await store.reload()
        let article = try #require(try previous.entry("articles", id: "a"))
        #expect(article.body?.html == "<h1>Hi</h1>\n")
        #expect(try previous.annotations(in: "articles")["headline"]?.title == "Prepared heading")
        // This valid base record sorts after a.md but lacks the strict binding.
        try write("posts/q.md", "---\ntitle: Later\n---\n# Later\n")
        await #expect(throws: ContentLoadFailure.self) { try await store.reload() }
        #expect(await store.current === previous)
        #expect(try await store.current?.entry("articles", id: "a")?.body == article.body)
        #expect(try await store.current?.annotations(in: "articles")["headline"]?.title == "Prepared heading")
    }

}
#endif
