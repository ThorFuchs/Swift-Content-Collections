import ContentCollections
import ContentCollectionsLiquid
import ContentCollectionsMarkdown
import ContentCollectionsYAML
import JSON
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
}
