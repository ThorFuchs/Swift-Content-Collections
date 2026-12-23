@testable import Website
import BlogPublication
import ContentCollections
import EditorialFixture
import Foundation
import Liquid
import Testing

/// Prints every collection field, the views and both lookup filters, including fields that must not exist.
private let probe = """
{% for p in collections.posts %}{% assign a = p.author | content_ref: "authors" %}{{ p.id }}|{{ p.title }}|{{ p.content }}|{{ p.source }}|\
{{ p.editorNote }}|{{ a.name }}|{{ a.email }}|{% assign ts = p.tags | content_refs: "tags" %}{% for t in ts %}{{ t.label }},{% endfor %};{% endfor %}\
{% for p in views.recentPosts %}{{ p.id }},{% endfor %}{% for g in views.postsByTag %}{{ g.key }}:{% for e in g.entries %}{{ e.title }},{% endfor %}{% endfor %}
"""

@Suite("Public read model in the site")
struct PublicReadModelTests {
    private func site(_ files: [String: String], templates: [String: String] = [:]) async throws -> Site {
        let tree = try ContentMemoryFileTree(texts: files)
        let site = Site(capture: { tree }, templates: templates)
        await site.refresh()
        return site
    }

    @Test("ordinary templates, lookups and prepared articles contain no private value")
    func noPrivateValue() async throws {
        let site = try await site(try EditorialFixture.files(), templates: try loadTemplates().merging(["probe": probe]) { $1 })
        let generation = try #require(await site.current)
        for name in ["probe", "index"] {
            let html = try await generation.render(name)
            #expect(!html.contains(EditorialFixture.marker))
            #expect(html.contains("Note 24"))
        }
        let text = try await generation.render("probe")
        #expect(text.contains("archive|From the archive|"))
        #expect(!text.contains("release"))
        let articles = try await generation.renderArticles()
        #expect(!articles.contains(EditorialFixture.marker))
        #expect(articles.contains("From the archive"))
        #expect(articles.components(separatedBy: "<article>").count == 8)
    }

    @Test("an older post outside the page limit has a detail value; drafts, withdrawn posts and their relations have none")
    func detailLookups() async throws {
        let generation = try #require(await site(try EditorialFixture.files()).current)
        #expect(generation.liquid.entry("posts", id: "archive") != nil)
        for (collection, id) in [("posts", "release"), ("posts", "withdrawn"), ("articles", "release"),
                                 ("authors", "eve"), ("tags", "release"), ("tags", "internal")] {
            #expect(generation.liquid.entry(collection, id: id) == nil)
        }
        for (filter, id, collection) in [("content_ref", "eve", "authors"), ("content_ref", "release", "posts")] {
            let template = "{{ \"\(id)\" | \(filter): \"\(collection)\" }}"
            await #expect(throws: (any Error).self) {
                try await generation.liquid.engine().render(template: template, context: generation.liquid.context)
            }
        }
        // The resident environment is built from the same public values.
        let engine = try generation.liquid.engine()
        let template = try LiquidTemplate("{% for p in collections.posts %}{{ p.id }},{{ p.editorNote }}{% endfor %}{% for a in collections.authors %}{{ a.id }},{{ a.email }}{% endfor %}",
                                          extensionProfile: .closedSystemV1)
        let output = try await engine.render(template, environment: generation.resident, registry: try LiquidTemplateRegistry([]))
        #expect(output == "archive,hello,note-21,note-22,note-23,note-24,views,ada,grace,")
    }
}
