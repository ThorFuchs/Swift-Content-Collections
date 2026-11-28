import ContentCollections
import ContentCollectionsLiquid
import ContentCollectionsMarkdown
import ContentCollectionsTOML
import ContentCollectionsYAML
import Foundation
import Liquid

let root = CommandLine.arguments.count > 1
    ? URL(fileURLWithPath: CommandLine.arguments[1])
    : URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("../../content").standardizedFileURL
let formats = ContentFormatRegistry.standard.registeringYAML().registeringTOML()
    .registeringMarkdown(frontmatter: ["yaml": .yaml])
var configuration = try ContentConfiguration.manifest(root: root, formats: formats)
configuration.materializations = [
    .init("articles", from: "posts",
          transform: #"{headline: .title, tagCount: (.tags | length), published: (.draft == false)}"#,
          schema: "schemas/article.schema.json", executionLimits: .init())
]
configuration.views.append(.init("publishedArticles", from: "articles",
                                 filter: .equals("/published", true, ifMissing: .exclude)))
let snapshot = try await ContentLoader(root: root, configuration: configuration).load()
let projection = try ContentLiquid(snapshot: snapshot)
let markdown = try ContentLiquid.MarkdownPolicy.trustedLocalAuthors(collections: ["articles"])
let environment = try projection.residentEnvironment(descriptors: ["articles"], markdown: markdown)
let template = try LiquidTemplate("{% for article in views.publishedArticles %}{% render 'card' with article as article %}{% endfor %}",
                                  extensionProfile: .closedSystemV1)
let partial = """
<article><h2>{{ article.headline | escape }}</h2>
<p>{{ article.headline.$descriptor.title | escape }}; tags={{ article.tagCount }}</p>
{{ article.body.$html }}</article>

"""
let registry = try LiquidTemplateRegistry([.init("card", .raw(partial))])
print(try await projection.engine().render(template, environment: environment, registry: registry), terminator: "")
