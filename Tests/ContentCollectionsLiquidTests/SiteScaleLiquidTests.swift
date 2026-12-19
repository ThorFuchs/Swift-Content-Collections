// Compiled only with the `Liquid` package trait (on by default); see ADR 0021.
#if Liquid
import ContentCollections
import ContentCollectionsLiquid
import ContentCollectionsMarkdown
import ContentCollectionsYAML
import Liquid
import Testing

private let schema = #"{"$schema":"https://json-schema.org/draft/2020-12/schema","type":"object","required":["title","date","tag"],"properties":{"title":{"type":"string"},"date":{"type":"string"},"tag":{"type":"string"},"rank":{"type":"integer"}}}"#

/// A decorated Markdown body of roughly 1.5 KiB, rendered to about 2 KiB of HTML.
private func body(_ index: Int) -> String {
    var text = "# Post \(index)\n\n"
    for paragraph in 0..<6 {
        text += "Paragraph \(paragraph) of post \(index) with *emphasis*, **strong text**, `code` and a [link](https://example.com/\(index)/\(paragraph)). "
        text += "It repeats a little so that every entry carries a realistic amount of prose.\n\n"
    }
    text += "- First\n- Second\n- Third\n\n```swift\nlet value = \(index)\n```\n"
    return text
}

private func siteFiles(count: Int) -> [String: String] {
    var files = ["schema.json": schema]
    for index in 0..<count {
        let day = String(index % 28 + 1).count == 1 ? "0\(index % 28 + 1)" : "\(index % 28 + 1)"
        files["posts/p\(index).md"] = "---\ntitle: Post \(index)\ndate: 2026-01-\(day)\ntag: t\(index % 10)\nrank: \(Int64(1) << 40 + Int64(index))\n---\n" + body(index)
    }
    return files
}

private let siteConfiguration = ContentConfiguration(collections: [
    .records("posts", sources: [.directory("posts", matching: "*.md")],
             format: .markdown(frontmatter: .yaml), schema: "schema.json", id: .fileStem),
], views: [
    .init("recent", from: "posts", sort: [.descending("/date")]),
    .init("alphabetical", from: "posts", sort: [.ascending("/title")]),
    .init("tags", from: "posts", groupBy: "/tag"),
])

@Suite("Site-scale Liquid 4.0 environments")
struct SiteScaleLiquidTests {
    @Test("a 1,000-entry Markdown site in a collection and three views fits the default site limits")
    func thousandEntrySite() async throws {
        let snapshot = try await load(siteFiles(count: 1_000), siteConfiguration)
        let liquid = try ContentLiquid(snapshot: snapshot)
        let policy = try ContentLiquid.MarkdownPolicy.trustedLocalAuthors(collections: ["posts"])

        #expect(throws: (any Error).self) { try liquid.residentEnvironment(markdown: policy, limits: .default) }
        let environment = try liquid.residentEnvironment(markdown: policy)

        let template = try LiquidTemplate("""
        {{ collections.posts.size }}|{{ views.recent.size }}|{{ views.alphabetical.size }}|{{ views.tags.size }}|\
        {{ collections.posts[0].rank.$value }}|{{ collections.posts[999].body.$html }}
        """, extensionProfile: .closedSystemV1)
        let output = try await liquid.engine().render(template, environment: environment, registry: LiquidTemplateRegistry([]))
        let parts = output.split(separator: "|").map(String.init)
        #expect(parts.prefix(4) == ["1000", "1000", "1000", "10"])
        #expect(parts[4] == String(Int64(1) << 40))
        #expect(parts[5].hasPrefix("<h1>Post 999</h1>") && parts[5].utf8.count > 1_500)
    }

    @Test("a 2,000-entry site renders through the adapter's default engine limits")
    func twoThousandEntrySite() async throws {
        let snapshot = try await load(siteFiles(count: 2_000), siteConfiguration)
        let liquid = try ContentLiquid(snapshot: snapshot)
        let environment = try liquid.residentEnvironment(markdown: try .trustedLocalAuthors(collections: ["posts"]))
        let template = try LiquidTemplate("{% for p in views.recent %}{{ p.id.$value }},{% endfor %}", extensionProfile: .closedSystemV1)
        let registry = try LiquidTemplateRegistry([])
        await #expect(throws: (any Error).self) {
            try await liquid.engine(limits: .default).render(template, environment: environment, registry: registry)
        }
        let output = try await liquid.engine().render(template, environment: environment, registry: registry)
        #expect(output.split(separator: ",").count == 2_000)
    }
}
#endif
