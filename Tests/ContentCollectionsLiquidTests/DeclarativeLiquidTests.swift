// Compiled only with the `Liquid` package trait (on by default); see ADR 0021.
#if Liquid
import ContentCollections
import ContentCollectionsLiquid
import ContentCollectionsMarkdown
import ContentCollectionsYAML
import Liquid
import Testing

@Suite("Declarative resident Liquid")
struct DeclarativeLiquidTests {
    @Test("manifest and transform files can be removed before rendering prepared Markdown")
    func rendersAfterRemoval() async throws {
        let manifest = #"""
        {"version":1,"collections":{
          "authors":{"mode":"records","sources":[{"file":"author.yaml"}],"format":"yaml","schema":"schema.json","id":{"field":"/slug"}},
          "posts":{"mode":"records","sources":[{"file":"post.md"}],"format":{"markdown":{"frontmatter":"yaml"}},"schema":"schema.json","id":"fileStem","references":{"/author":"authors"}}
        },"materializations":{"articles":{"from":"posts","transform":"article.jq","schema":"output.schema.json","bindings":{"author":{"reference":"/author"}}}},
        "views":{"publishedArticles":{"from":"articles"}}}
        """#
        let files = ["content.json":manifest, "schema.json":#"{"$schema":"https://json-schema.org/draft/2020-12/schema","type":"object"}"#,
                     "output.schema.json":#"{"$schema":"https://json-schema.org/draft/2020-12/schema","type":"object","properties":{"headline":{"title":"Prepared <heading>"}}}"#,
                     "author.yaml":"slug: ada\nname: Ada\n", "post.md":"---\ntitle: Hello\nauthor: ada\n---\n# Hi *there*\n",
                     "article.jq":#"{headline:.title,author:$author.name}"#]
        let formats = ContentFormatRegistry.standard.registeringYAML().registeringMarkdown(frontmatter: ["yaml": .yaml])
        let configuration = try ContentConfiguration(manifest: Array(manifest.utf8), formats: formats)
        // `load` removes the complete temporary root before returning.
        let snapshot = try await load(files, configuration)
        let projection = try ContentLiquid(snapshot: snapshot)
        let policy = try ContentLiquid.MarkdownPolicy.trustedLocalAuthors(collections: ["articles"])
        let environment = try projection.residentEnvironment(descriptors: ["articles"], markdown: policy)
        let text = "{% for article in views.publishedArticles %}{{ article.headline.$descriptor.title | escape }}={{ article.headline }}:{{ article.author }}|{{ article.body.$html }}{% endfor %}"
        #expect(!text.contains("content_ref"))
        let template = try LiquidTemplate(text, extensionProfile: .closedSystemV1)
        let registry = try LiquidTemplateRegistry([])
        let output = try await projection.engine().render(template, environment: environment, registry: registry)
        #expect(output.utf8.elementsEqual("Prepared &lt;heading&gt;=Hello:Ada|<h1>Hi <em>there</em></h1>\n".utf8))
    }
}
#endif
