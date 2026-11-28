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
let snapshot = try await ContentStore(root: root, formats: formats).reload()
let projection = try ContentLiquid(snapshot: snapshot)
let markdown = try ContentLiquid.MarkdownPolicy.trustedLocalAuthors(collections: ["articles"])
let environment = try projection.residentEnvironment(descriptors: ["articles"], markdown: markdown)
let template = try LiquidTemplate("{% for article in views.publishedArticles %}{% render 'card' with article as article %}{% endfor %}",
                                  extensionProfile: .closedSystemV1)
let partial = """
<article><h2>{{ article.headline | escape }}</h2>
<p>{{ article.headline.$descriptor.title | escape }}; {{ article.date }}; by {{ article.authorName | escape }}{% if article.authorURL %} (<a href="{{ article.authorURL | escape }}">site</a>){% endif %}; tags={{ article.tagLabels | join: ", " | escape }}; count={{ article.tagCount }}</p>
{{ article.body.$html }}</article>

"""
let registry = try LiquidTemplateRegistry([.init("card", .raw(partial))])
print(try await projection.engine().render(template, environment: environment, registry: registry), terminator: "")
