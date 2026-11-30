import ContentCollections
import ContentCollectionsLiquid
import Foundation
import Liquid

// The content is loaded and validated before the resident environment is built.
let root = CommandLine.arguments.count > 1
    ? URL(fileURLWithPath: CommandLine.arguments[1])
    : URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("../../content").standardizedFileURL
let configuration = ContentConfiguration(collections: [
    .records("authors", sources: [.directory("authors", matching: "*.json")],
             schema: "schemas/author.schema.json", id: .field("/slug")),
    .document("site", sources: [.file("site.json")], schema: "schemas/site.schema.json"),
], views: [.init("byName", from: "authors", sort: [.ascending("/name")])])

let snapshot = try await ContentStore(root: root, configuration: configuration).reload()
let projection = try ContentLiquid(snapshot: snapshot, options: .init(
    projectionLimits: .init(maxNodes: 10_000), residentProjectionLimits: .init(maxNodes: 10_000)))
let environment = try projection.residentEnvironment()
let template = try LiquidTemplate("""
{{ collections.site.title.$value }}
{% for author in views.byName %}{{ author.id }}: {{ author.name.$value }}
{% endfor %}
""", extensionProfile: .closedSystemV1)
let registry = try LiquidTemplateRegistry([])
print(try await projection.engine().render(template, environment: environment, registry: registry), terminator: "")
