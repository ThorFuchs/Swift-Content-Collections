import ContentCollections
import ContentCollectionsLiquid
import ContentCollectionsMarkdown
import ContentCollectionsTOML
import ContentCollectionsYAML
import Foundation
import Liquid

// Load and validate before preparing the resident environment.
let root = CommandLine.arguments.count > 1
    ? URL(fileURLWithPath: CommandLine.arguments[1])
    : URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("../../content").standardizedFileURL
let formats = ContentFormatRegistry.standard.registeringYAML().registeringTOML()
    .registeringMarkdown(frontmatter: ["yaml": .yaml])
let snapshot = try await ContentStore(root: root, formats: formats).reload()
let projection = try ContentLiquid(snapshot: snapshot)
// The host explicitly trusts these local authors and the HTML flow-fragment placement.
let policy = try ContentLiquid.MarkdownPolicy.trustedLocalAuthors(collections: ["posts"])
let environment = try projection.residentEnvironment(descriptors: ["posts"], markdown: policy)
let template = try LiquidTemplate("{% for article in views.recentPosts %}{% render 'article' with article as article %}{% endfor %}",
                                  extensionProfile: .closedSystemV1)
let partial = """
<article><h2>{{ article.title | escape }}</h2>
<p class="annotation">{{ article.title.$descriptor.title | escape }}: {{ article.title.$descriptor.description | escape }} (deprecated={% if article.title.$descriptor.deprecated %}true{% else %}false{% endif %})</p>
{{ article.body.$html }}</article>

"""
let registry = try LiquidTemplateRegistry([.init("article", .raw(partial))])
let engine = try projection.engine()
let html = try await engine.render(template, environment: environment, registry: registry)
print(html, terminator: "")
