import ContentCollections
import ContentCollectionsMarkdown
import ContentCollectionsYAML
import ContentCollectionsLiquid
import Foundation
import Liquid
import Vapor

// A small Vapor site rendering Liquid templates from a content snapshot.
//
//   swift run Website serve            # http://127.0.0.1:8080
//
// In the development environment a watcher reloads content when files change. A broken edit keeps the
// previous snapshot online and shows the collected errors in a banner until the content is fixed.

let exampleRoot = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("../..").standardizedFileURL
let contentRoot = ProcessInfo.processInfo.environment["CONTENT_ROOT"].map { URL(fileURLWithPath: $0) }
    ?? exampleRoot.appendingPathComponent("content")
let templateRoot = exampleRoot.appendingPathComponent("templates")

/// The current Liquid projection plus the last reload failure, if any.
actor Site {
    private let store: ContentStore
    private(set) var liquid: ContentLiquid?
    private(set) var failure: String?

    init(root: URL) {
        // content.json, re-read on reload, may use json, yaml and markdown (with yaml frontmatter).
        let formats = ContentFormatRegistry.standard.registeringYAML().registeringMarkdown(frontmatter: ["yaml": .yaml])
        store = ContentStore(root: root, formats: formats)
    }

    func reload() async {
        do {
            let snapshot = try await store.reload()
            liquid = try ContentLiquid(snapshot: snapshot)   // projected once per generation
            failure = nil
        } catch {
            failure = String(describing: error)              // keep serving the previous projection
        }
    }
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

let environment = try Environment.detect()
let app = try await Application.make(environment)
let site = Site(root: contentRoot)
await site.reload()
let templates = try loadTemplates()
let isDevelopment = app.environment == .development

/// Renders one page template with the snapshot context plus page variables.
func page(_ name: String, _ variables: [LiquidObject.Entry] = []) async throws -> Response {
    guard let liquid = await site.liquid else {
        let failure = await site.failure ?? "no content loaded"
        return html("<h1>Content failed to load</h1><pre>\(isDevelopment ? escape(failure) : "")</pre>", status: .internalServerError)
    }
    var entries = liquid.context.entries
    entries.append(.init("generation", .string(String(liquid.snapshot.generation.hex.prefix(12)))))
    if isDevelopment, let failure = await site.failure { entries.append(.init("content_error", .string(failure))) }
    entries += variables
    guard let source = templates[name] else { throw Abort(.internalServerError) }
    return html(try await liquid.engine().render(template: source, context: LiquidObject(entries), templates: templates))
}

app.get { _ in try await page("index") }

app.get("posts", ":id") { request in
    guard let id = request.parameters.get("id"), let post = await site.liquid?.entry("posts", id: id) else { throw Abort(.notFound) }
    return try await page("post", [.init("post", post)])
}

app.get("tags", ":slug") { request in
    guard let slug = request.parameters.get("slug"), let liquid = await site.liquid,
          let tag = liquid.entry("tags", id: slug) else { throw Abort(.notFound) }
    let group = try liquid.snapshot.view("postsByTag").groups?.first { $0.key == .string(slug) }
    let posts = (group?.entries ?? []).compactMap { $0.id.flatMap { liquid.entry("posts", id: $0) } }
    return try await page("tag", [.init("tag", tag), .init("posts", .array(posts))])
}

let watcher = isDevelopment ? Task { await watch(contentRoot, site: site, logger: app.logger) } : nil
try await app.execute()
watcher?.cancel()
try await app.asyncShutdown()
