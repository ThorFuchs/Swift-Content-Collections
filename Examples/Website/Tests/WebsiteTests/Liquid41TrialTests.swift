@testable import Website
import ContentCollections
import EditorialFixture
import Foundation
import Liquid
import Testing

/// Trial of the Swift-Liquid 4.1 extension API in a real site: a contextual filter, custom tags,
/// templates loaded on demand from the template directory, and the report route with a sink,
/// a read set and output origins.
@Suite("Liquid 4.1 trial")
struct Liquid41TrialTests {
    /// A contextual filter: links a post relative to `site_base` from the template scope and
    /// names the template it was called from.
    static let postLink = LiquidFilter(contextual: "post_link", origin: .derivedFromArguments) { value, arguments, context in
        guard case .string(let id) = value else { throw LiquidFilterFailure("post_link expects a post id") }
        let base: String
        if case .string(let text) = try await context.value(at: ["site_base"]) { base = text } else { base = "" }
        let anchor = try arguments.string(0, default: "")
        return .string("\(base)/posts/\(id)\(anchor.isEmpty ? "" : "#" + anchor)")
    }

    /// An inline tag with arguments and a block tag with a Liquid body.
    static let badge = LiquidTag.inline("generation_badge", markup: .arguments) { call in
        let label = try call.arguments.string(0, default: "generation")
        guard case .string(let generation) = try await call.context.value(at: ["generation"]) else {
            throw LiquidTagFailure("no generation in scope")
        }
        return "<span class=\"badge\">\(label) \(generation)</span>"
    }
    static let callout = LiquidTag.block("callout", markup: .arguments) { call in
        let kind = try call.arguments.string(0, default: "note")
        return "<aside class=\"\(kind)\">\(try await call.renderBody())</aside>"
    }

    static func profile() throws -> LiquidExtensionProfile {
        try LiquidExtensionProfile(name: "website", filters: [postLink], tags: [badge, callout])
    }

    static let trialTemplate = """
    {% render "layout", page_title: "Trial", content_error: content_error, generation: generation %}
    {% generation_badge "build" %}
    {% callout "tip" %}<ul>{% for post in views.recentPosts %}{% assign author = post.author | content_ref: "authors" %}\
    <li><a href="{{ post.id | post_link: "top" }}">{{ post.title | escape }}</a> by {{ author.name | escape }}</li>{% endfor %}</ul>{% endcallout %}
    {% render "footer" %}
    """

    private func generation() async throws -> PreparedGeneration {
        let tree = try ContentMemoryFileTree(texts: try EditorialFixture.files())
        let site = Site(capture: { tree })
        await site.refresh()
        return try #require(await site.current)
    }

    private func context(_ generation: PreparedGeneration) -> LiquidObject {
        var entries = generation.liquid.context.entries
        entries.append(.init("generation", .string(String(generation.snapshot.generation.hex.prefix(12)))))
        entries.append(.init("site_base", .string("https://example.org")))
        return LiquidObject(entries)
    }

    @Test("the template directory loads on demand, and existing pages render unchanged through the cache")
    func directoryCache() async throws {
        let generation = try await generation()
        let source = try LiquidDirectorySource(directory: templateRoot.path)
        #expect(try source.templateNames() == ["footer.liquid", "index.liquid", "layout.liquid", "post.liquid", "tag.liquid"])
        let cache = LiquidTemplateCache(source: source, extensionProfile: try Self.profile())
        let root = try await cache.template(named: "index.liquid")
        let registry = try await cache.registry(for: root)
        let engine = try generation.liquid.engine()
        let viaCache = try await engine.renderReport(root, context: context(generation),
                                                     options: .init(composition: .exactRegistry(registry)))
        let viaDictionary = try await engine.render(template: try loadTemplates()["index"]!, context: context(generation),
                                                    templates: try loadTemplates())
        #expect(viaCache.output == viaDictionary)
        // Only the page and the partials it renders were read, in load order.
        #expect(await cache.cachedNames == ["index.liquid", "footer.liquid", "layout.liquid"])
    }

    @Test("a contextual filter and two custom tags render with the content lookups, into a sink, with reads and origins")
    func extensionsInReport() async throws {
        let generation = try await generation()
        let profile = try Self.profile()
        let pages = LiquidMemoryTemplateSource(["trial.liquid": Self.trialTemplate,
                                                "layout.liquid": try String(contentsOf: templateRoot.appendingPathComponent("layout.liquid"), encoding: .utf8),
                                                "footer.liquid": try String(contentsOf: templateRoot.appendingPathComponent("footer.liquid"), encoding: .utf8)])
        let cache = LiquidTemplateCache(source: pages, extensionProfile: profile)
        let root = try await cache.template(named: "trial.liquid")
        let registry = try await cache.registry(for: root)
        let engine = try generation.liquid.engine()
        let sink = LiquidStringSink()
        let report = try await engine.renderReport(root, context: context(generation),
                                                   options: .init(composition: .exactRegistry(registry),
                                                                  recordOrigins: .init(), recordReads: .init()),
                                                   into: sink)
        let html = await sink.output
        #expect(report.output.isEmpty)
        #expect(report.outputByteCount == html.utf8.count)
        #expect(html.contains("<span class=\"badge\">build "))
        #expect(html.contains("<aside class=\"tip\"><ul><li><a href=\"https://example.org/posts/"))
        #expect(html.contains("#top\">"))
        #expect(!html.contains(EditorialFixture.marker))
        let reads = try #require(report.reads)
        #expect(reads.partials == ["layout.liquid", "footer.liquid"])
        #expect(reads.values.contains { String(describing: $0).contains("site_base") })
        let origins = try #require(report.origins)
        #expect(!origins.segments.isEmpty)
        // content_ref does not declare origins yet, so the read set marks it opaque.
        #expect(reads.opaque == [.filter("content_ref")])
    }
}
