import ContentCollections
import ContentCollectionsMarkdown
import ContentCollectionsYAML
import ContentCollectionsTOML
import ContentCollectionsLiquid
import Foundation
import Liquid
import Vapor
#if canImport(Darwin)
import Darwin
#else
import Glibc
#endif

// A small Vapor site rendering Liquid templates from a content snapshot.
//
//   swift run Website serve            # http://127.0.0.1:8080
//
// In the development environment a watcher reloads content when files change. A broken edit keeps the
// previous snapshot online and shows the collected errors in a banner until the content is fixed.

let exampleRoot = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("../..").standardizedFileURL
let contentRoot = ProcessInfo.processInfo.environment["CONTENT_ROOT"].map { URL(fileURLWithPath: $0) }
    ?? exampleRoot.deletingLastPathComponent().appendingPathComponent("Blog/content")
let templateRoot = exampleRoot.appendingPathComponent("templates")

/// Reference-host URL admission, separate from HTML escaping and Markdown trust.
func admittedAuthorURL(_ text: String) -> String? {
    guard !text.unicodeScalars.contains(where: { CharacterSet.whitespacesAndNewlines.contains($0) || CharacterSet.controlCharacters.contains($0) }),
          !text.contains("\\"),
          let parts = URLComponents(string: text),
          let scheme = parts.scheme?.lowercased(), ["http", "https"].contains(scheme),
          let host = parts.host, !host.isEmpty, parts.user == nil, parts.password == nil,
          !host.unicodeScalars.contains(where: { CharacterSet.whitespacesAndNewlines.contains($0) || CharacterSet.controlCharacters.contains($0) }),
          parts.string?.utf8.elementsEqual(text.utf8) == true,
          parts.port.map({ (1...65_535).contains($0) }) ?? true,
          let authority = text.components(separatedBy: "://").dropFirst().first?.split(whereSeparator: { "/?#".contains($0) }).first,
          !authority.hasSuffix(":"), parts.url != nil else { return nil }
    let hasPort: Bool
    if authority.hasPrefix("[") {
        guard let close = authority.firstIndex(of: "]") else { return nil }
        hasPort = authority.index(after: close) != authority.endIndex
    } else {
        hasPort = authority.contains(":")
    }
    guard !hasPort || parts.port != nil else { return nil }
    return text
}

private enum PreparedArticleTemplates {
    static let source = "{% for article in views.publishedArticles %}{% render 'card' with article as article %}{% endfor %}"
    static let partial = """
<article><h2>{{ article.headline | escape }}</h2>
<p>{{ article.headline.$descriptor.title | escape }}; {{ article.date }}; by {{ article.authorName | escape }}{% assign author_link = article.authorURL | author_url %}{% if author_link %} (<a href="{{ author_link | escape }}">site</a>){% endif %}; tags={{ article.tagLabels | join: ", " | escape }}; count={{ article.tagCount }}</p>
{{ article.body.$html }}</article>

"""
}

/// One fully admitted, immutable set of values used for an entire request.
struct PreparedGeneration: Sendable {
    let snapshot: ContentSnapshot
    let liquid: ContentLiquid
    let resident: LiquidSystemEnvironment
    let templates: [String: String]
    let articleEngine: LiquidEngine
    let articleTemplate: LiquidTemplate
    let articleRegistry: LiquidTemplateRegistry

    init(snapshot: ContentSnapshot, templates: [String: String]) throws {
        self.snapshot = snapshot
        let liquid = try ContentLiquid(snapshot: snapshot)
        self.liquid = liquid
        if snapshot.collectionNames.contains("articles") {
            let markdown = try ContentLiquid.MarkdownPolicy.trustedLocalAuthors(collections: ["articles"])
            self.resident = try liquid.residentEnvironment(descriptors: ["articles"], markdown: markdown)
        } else {
            self.resident = try liquid.residentEnvironment()
        }
        self.templates = templates
        let urlFilter = LiquidFilter("author_url") { value, _, _ in
            guard case .string(let text) = value, let safe = admittedAuthorURL(text) else { return .null }
            return .string(safe)
        }
        self.articleEngine = try liquid.engine(filters: [urlFilter])
        self.articleTemplate = try LiquidTemplate(PreparedArticleTemplates.source, extensionProfile: .closedSystemV1)
        self.articleRegistry = try LiquidTemplateRegistry([.init("card", .raw(PreparedArticleTemplates.partial))])
    }

    func render(_ name: String, variables: [LiquidObject.Entry] = [], diagnostic: String? = nil) async throws -> String {
        var entries = liquid.context.entries
        entries.append(.init("generation", .string(String(snapshot.generation.hex.prefix(12)))))
        if let diagnostic { entries.append(.init("content_error", .string(diagnostic))) }
        entries += variables
        guard let source = templates[name] else { throw Abort(.internalServerError) }
        return try await liquid.engine().render(template: source, context: LiquidObject(entries), templates: templates)
    }

    func renderArticles() async throws -> String {
        try await articleEngine.render(articleTemplate, environment: resident, registry: articleRegistry)
    }
}

/// The current renderable generation and separately managed development diagnostic.
actor Site {
    typealias Loader = @Sendable () async throws -> ContentSnapshot
    typealias Preparation = @Sendable (ContentSnapshot) async throws -> PreparedGeneration
    private let load: Loader
    private let prepare: Preparation
    private var started: UInt64 = 0
    private var committed: UInt64 = 0
    private(set) var current: PreparedGeneration?
    private(set) var failure: String?

    init(root: URL, templates: [String: String] = [:]) {
        // content.json, re-read on reload, may use json, yaml and markdown (with yaml frontmatter).
        let formats = ContentFormatRegistry.standard.registeringYAML().registeringTOML().registeringMarkdown(frontmatter: ["yaml": .yaml])
        let store = ContentStore(root: root, formats: formats)
        self.load = { try await store.reload() }
        self.prepare = { snapshot in try PreparedGeneration(snapshot: snapshot, templates: templates) }
    }

    /// Dependency injection permits deterministic reload and admission tests.
    init(load: @escaping Loader, prepare: @escaping Preparation) {
        self.load = load; self.prepare = prepare
    }

    func reload() async {
        started += 1
        let ticket = started
        do {
            let snapshot = try await load()
            let candidate = try await prepare(snapshot)
            try Task.checkCancellation()
            if ticket > committed {
                committed = ticket
                current = candidate
                if ticket == started { failure = nil }
            }
        } catch {
            if ticket == started { failure = String(describing: error) }
        }
    }

    func capture() -> (PreparedGeneration?, String?) { (current, failure) }
}

/// Polls the content tree once a second and reloads when any path, size or modification time changes.
func watch(_ root: URL, site: Site, logger: Logger) async {
    func fingerprint() -> String {
        guard let walker = FileManager.default.enumerator(at: root, includingPropertiesForKeys: [.contentModificationDateKey, .fileSizeKey]) else { return "" }
        var lines: [String] = []
        for case let url as URL in walker {
            let values = try? url.resourceValues(forKeys: [.contentModificationDateKey, .fileSizeKey])
            lines.append("\(url.path)|\(values?.fileSize ?? -1)|\(values?.contentModificationDate?.timeIntervalSince1970 ?? 0)")
        }
        return lines.sorted().joined(separator: "\n")
    }
    var last = fingerprint()
    while !Task.isCancelled {
        try? await Task.sleep(for: .seconds(1))
        let current = fingerprint()
        guard current != last else { continue }
        last = current
        await site.reload()
        if let failure = await site.failure { logger.warning("content reload failed:\n\(failure)") } else { logger.info("content reloaded") }
    }
}

func loadTemplates() throws -> [String: String] {
    var templates: [String: String] = [:]
    for name in try FileManager.default.contentsOfDirectory(atPath: templateRoot.path) where name.hasSuffix(".liquid") {
        templates[String(name.dropLast(".liquid".count))] = try String(contentsOf: templateRoot.appendingPathComponent(name), encoding: .utf8)
    }
    return templates
}

func html(_ text: String, status: HTTPResponseStatus = .ok) -> Response {
    Response(status: status, headers: ["Content-Type": "text/html; charset=utf-8"], body: .init(string: text))
}

func escape(_ text: String) -> String {
    text.replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(of: "<", with: "&lt;").replacingOccurrences(of: ">", with: "&gt;")
}

func visibleDiagnostic(_ failure: String?, development: Bool) -> String? {
    development ? failure : nil
}

let templates = try loadTemplates()
let site = Site(root: contentRoot, templates: templates)
await site.reload()
if CommandLine.arguments.contains("--render-static") {
    guard let generation = await site.current else { throw Abort(.internalServerError) }
    print(try await generation.renderArticles(), terminator: "")
    exit(0)
}
let environment = try Environment.detect()
let app = try await Application.make(environment)
let isDevelopment = app.environment == .development

/// Renders one page template with the snapshot context plus page variables.
func page(_ name: String, generation: PreparedGeneration?, failure: String?, _ variables: [LiquidObject.Entry] = []) async throws -> Response {
    let diagnostic = visibleDiagnostic(failure ?? (generation == nil ? "no content loaded" : nil), development: isDevelopment)
    guard let generation else {
        return html("<h1>Content failed to load</h1><pre>\(diagnostic.map(escape) ?? "")</pre>", status: .internalServerError)
    }
    return html(try await generation.render(name, variables: variables, diagnostic: diagnostic))
}

app.get { _ in
    let (generation, failure) = await site.capture()
    return try await page("index", generation: generation, failure: failure)
}

app.get("articles") { _ in
    let (generation, _) = await site.capture()
    guard let generation else { throw Abort(.serviceUnavailable) }
    return html(try await generation.renderArticles())
}

app.get("posts", ":id") { request in
    let (generation, failure) = await site.capture()
    guard let id = request.parameters.get("id"), let post = generation?.liquid.entry("posts", id: id) else { throw Abort(.notFound) }
    return try await page("post", generation: generation, failure: failure, [.init("post", post)])
}

app.get("tags", ":slug") { request in
    let (generation, failure) = await site.capture()
    guard let slug = request.parameters.get("slug"), let liquid = generation?.liquid,
          let tag = liquid.entry("tags", id: slug) else { throw Abort(.notFound) }
    let group = try liquid.snapshot.view("postsByTag").groups?.first { $0.key == .string(slug) }
    let posts = (group?.entries ?? []).compactMap { $0.id.flatMap { liquid.entry("posts", id: $0) } }
    return try await page("tag", generation: generation, failure: failure, [.init("tag", tag), .init("posts", .array(posts))])
}

let watcher = isDevelopment ? Task { await watch(contentRoot, site: site, logger: app.logger) } : nil
try await app.execute()
watcher?.cancel()
try await app.asyncShutdown()
