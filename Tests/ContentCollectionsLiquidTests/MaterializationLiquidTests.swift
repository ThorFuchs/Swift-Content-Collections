// Compiled only with the `Liquid` package trait (on by default); see ADR 0021.
#if Liquid
import ContentCollections
import ContentCollectionsLiquid
import ContentCollectionsMarkdown
import ContentCollectionsYAML
import JSON
import Liquid
import Testing

@Suite("Materialized records in resident Liquid")
struct MaterializationLiquidTests {
    @Test("prepared schema descriptors and inherited Markdown render after files are removed")
    func rendering() async throws {
        let inputSchema = #"{"$schema":"https://json-schema.org/draft/2020-12/schema","type":"object","required":["title","score"],"properties":{"title":{"type":"string","title":"Source title"},"score":{"type":"number"}}}"#
        let outputSchema = #"{"$schema":"https://json-schema.org/draft/2020-12/schema","type":"object","required":["headline","score"],"properties":{"headline":{"type":"string","title":"Prepared <heading>","description":"Output schema"},"score":{"type":"number"}}}"#
        let files = ["source.schema.json":inputSchema,"article.schema.json":outputSchema,
                     "posts/one.md":"---\ntitle: Hello\nscore: 0.1\n---\n# Hi *there*\n"]
        let config = ContentConfiguration(collections: [.records("posts", sources: [.directory("posts")], format: .markdown(frontmatter: .yaml), schema: "source.schema.json", id: .fileStem)],
            materializations: [.init("articles", from: "posts", transform: #"{headline: .title, score: (.score + 0.2)}"#, schema: "article.schema.json", executionLimits: .init())],
            views: [.init("prepared", from: "articles")])
        let snapshot = try await load(files, config)
        let source = try #require(try snapshot.entry("posts", id: "one"))
        let article = try #require(try snapshot.entry("articles", id: "one"))
        #expect(source.location == article.location)
        #expect(source.body == article.body)
        #expect(article.body?.markdown == "# Hi *there*\n")
        #expect(try article.value(at: "/score") == .value(try JSON.parse("0.3")))
        #expect(try snapshot.annotations(in: "articles")["headline"]?.title == "Prepared <heading>")
        #expect(try snapshot.annotations(in: "articles")["title"].map { _ in true } == nil)
        let projection = try ContentLiquid(snapshot: snapshot)
        let policy = try ContentLiquid.MarkdownPolicy.trustedLocalAuthors(collections: ["articles"])
        let env = try projection.residentEnvironment(descriptors: ["articles"], markdown: policy)
        let sourceTemplate = "{% for article in views.prepared %}{% render 'card' with article as article %}{% endfor %}"
        let partial = "{{ article.headline.$descriptor.title | escape }}={{ article.headline }}:{{ article.score }}|{{ article.body.$html }}"
        let template = try LiquidTemplate(sourceTemplate, extensionProfile: .closedSystemV1)
        let registry = try LiquidTemplateRegistry([.init("card", .raw(partial))])
        let output = try await projection.engine().render(template, environment: env, registry: registry)
        #expect(output.utf8.elementsEqual("Prepared &lt;heading&gt;=Hello:0.3|<h1>Hi <em>there</em></h1>\n".utf8))
    }
}
#endif
