@testable import Website
import BlogPublication
import ContentCollections
import ContentCollectionsLiquid
import DirectoryCapture
import EditorialFixture
import Foundation
import JSON
import Liquid
import Testing

private actor TreeQueue {
    var trees: [ContentMemoryFileTree]
    init(_ trees: [ContentMemoryFileTree]) { self.trees = trees }
    func next() -> ContentMemoryFileTree { trees.removeFirst() }
}

private actor Gate {
    private var isEntered = false
    private var enteredWaiter: CheckedContinuation<Void, Never>?
    private var releaseWaiter: CheckedContinuation<Void, Never>?
    func waitForEntry() async {
        if !isEntered { await withCheckedContinuation { enteredWaiter = $0 } }
    }
    func block() async {
        isEntered = true
        enteredWaiter?.resume(); enteredWaiter = nil
        await withCheckedContinuation { releaseWaiter = $0 }
    }
    func release() { releaseWaiter?.resume(); releaseWaiter = nil }
}

/// The legacy content twice, the second time with another title for the post `hello`.
private func twoTrees() throws -> (ContentMemoryFileTree, ContentMemoryFileTree) {
    let fixture = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
        .appendingPathComponent("../../content").standardizedFileURL
    let root = FileManager.default.temporaryDirectory.appendingPathComponent("website-\(UUID().uuidString)")
    try FileManager.default.copyItem(at: fixture, to: root)
    defer { try? FileManager.default.removeItem(at: root) }
    let first = try ContentMemoryFileTree.capture(root)
    let file = root.appendingPathComponent("posts/hello.md")
    let text = try String(contentsOf: file, encoding: .utf8)
    try text.replacingOccurrences(of: "Hello, collections", with: "Changed title").write(to: file, atomically: true, encoding: .utf8)
    return (first, try ContentMemoryFileTree.capture(root))
}

private func title(_ site: Site) async throws -> JSONPresence<JSON>? {
    try await site.current?.snapshot.entry("posts", id: "hello")?.value(at: "/title")
}

@Suite("Reference host generation isolation")
struct GenerationIsolationTests {
    @Test("a request keeps route lookup and page context from the same generation")
    func requestCapturesOneGeneration() async throws {
        let fixture = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .appendingPathComponent("../../content").standardizedFileURL
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("website-\(UUID().uuidString)")
        try FileManager.default.copyItem(at: fixture, to: root)
        defer { try? FileManager.default.removeItem(at: root) }
        let site = Site(root: root, templates: ["witness": "{{ post.title }}|{{ collections.posts[0].title }}"])
        await site.refresh()
        let before = try #require(await site.current)
        let post = try #require(before.liquid.entry("posts", id: "hello"))
        let path = root.appendingPathComponent("posts/hello.md")
        let original = try String(contentsOf: path, encoding: .utf8)
        try original.replacingOccurrences(of: "Hello, collections", with: "Changed title").write(to: path, atomically: true, encoding: .utf8)
        await site.refresh()
        let after = try #require(await site.current)
        #expect(before.snapshot.generation != after.snapshot.generation)
        let observed = try await before.render("witness", variables: [.init("post", post)])
        #expect(observed == "Hello, collections|Hello, collections")
        let newPost = try #require(after.liquid.entry("posts", id: "hello"))
        #expect(try await after.render("witness", variables: [.init("post", newPost)]) == "Changed title|Changed title")
    }

    @Test("resident admission failure retains the preceding complete generation")
    func admissionFailure() async throws {
        let (first, second) = try twoTrees()
        let queue = TreeQueue([first, second])
        let site = Site(capture: { await queue.next() }, authorize: { try await .read($0, formats: contentFormats) },
                        prepare: { files, authorization in
            let blog = try await PublicBlog.load(files, authorization: authorization, formats: contentFormats)
            if try blog.snapshot.entry("posts", id: "hello")?.value(at: "/title") == .value("Changed title") {
                _ = try ContentLiquid(snapshot: blog.snapshot).residentEnvironment(limits: .init(nodes: 0))
            }
            return try PreparedGeneration(blog, templates: [:])
        })
        await site.refresh()
        let admitted = try #require(await site.current)
        await site.refresh()
        #expect(await site.current?.snapshot === admitted.snapshot)
        #expect(await site.failure != nil)
    }

    @Test("an older suspended refresh cannot replace a newer admitted generation")
    func overlappingReloads() async throws {
        let (first, second) = try twoTrees()
        let queue = TreeQueue([first, second])
        let gate = Gate()
        let site = Site(capture: { await queue.next() }, authorize: { try await .read($0, formats: contentFormats) },
                        prepare: { files, authorization in
            let blog = try await PublicBlog.load(files, authorization: authorization, formats: contentFormats)
            if try blog.snapshot.entry("posts", id: "hello")?.value(at: "/title") == .value("Hello, collections") { await gate.block() }
            return try PreparedGeneration(blog, templates: [:])
        })
        let older = Task { await site.refresh() }
        await gate.waitForEntry()
        await site.refresh()
        #expect(try await title(site) == .value("Changed title"))
        await gate.release()
        await older.value
        #expect(try await title(site) == .value("Changed title"))
    }

    @Test("author URL policy admits only absolute HTTP and HTTPS links")
    func authorURLs() {
        for value in ["https://example.org/grace", "http://example.org/a?x=1&y=2", "HTTPS://example.org/", "http://[::1]:8080/"] {
            #expect(admittedAuthorURL(value) == value)
        }
        for value in ["javascript:alert(1)", "data:text/html,x", "//example.org", "https:example.org",
                      "https://user@example.org/", "https://example.org/a b", "https://example.org/\nhi",
                      "https://example.org\\@evil.example/", "https://", "https://example.org:bad/",
                      "https://example.org/%ZZ", "https://example.org:65536/", "https://example.org:/",
                      "https://example.org:999999999999999999999999999999/"] {
            #expect(admittedAuthorURL(value) == nil)
        }
    }

    @Test("production rendering does not expose development diagnostics")
    func diagnostics() {
        #expect(visibleDiagnostic("private path", development: false) == nil)
        #expect(visibleDiagnostic("private path", development: true) == "private path")
    }

    @Test("resident prepared articles match the Blog fixture and refuse hostile author links")
    func preparedArticles() async throws {
        let base = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("../../..").standardizedFileURL
        let fixture = base.appendingPathComponent("Blog/content")
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("website-blog-\(UUID().uuidString)")
        try FileManager.default.copyItem(at: fixture, to: root)
        defer { try? FileManager.default.removeItem(at: root) }
        let site = Site(root: root)
        await site.refresh()
        let generation = try #require(await site.current)
        let expected = try String(contentsOf: base.appendingPathComponent("Blog/expected-materialized.html"), encoding: .utf8)
        #expect(try await generation.renderArticles() == expected)
        let author = root.appendingPathComponent("authors/grace.yaml")
        let authored = try String(contentsOf: author, encoding: .utf8)
        try authored.replacingOccurrences(of: "https://example.org/grace", with: "javascript:alert(1)")
            .write(to: author, atomically: true, encoding: .utf8)
        await site.refresh()
        let changed = try #require(await site.current)
        let html = try await changed.renderArticles()
        #expect(html.contains("Grace Hopper"))
        #expect(!html.contains("javascript:"))
        #expect(!html.contains("<a href="))
        try FileManager.default.removeItem(at: root)
        #expect(try await changed.renderArticles() == html)
    }

    @Test("accepted author links and authored text are HTML-escaped")
    func htmlEscaping() async throws {
        let base = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("../../..").standardizedFileURL
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("website-escape-\(UUID().uuidString)")
        try FileManager.default.copyItem(at: base.appendingPathComponent("Blog/content"), to: root)
        defer { try? FileManager.default.removeItem(at: root) }
        let author = root.appendingPathComponent("authors/grace.yaml")
        let text = try String(contentsOf: author, encoding: .utf8)
        try text.replacingOccurrences(of: "Grace Hopper", with: "<Grace>")
            .replacingOccurrences(of: "https://example.org/grace", with: "https://example.org/?x=1&y=2")
            .write(to: author, atomically: true, encoding: .utf8)
        let site = Site(root: root)
        await site.refresh()
        let generation = try #require(await site.current)
        let html = try await generation.renderArticles()
        #expect(html.contains("&lt;Grace&gt;"))
        #expect(html.contains("href=\"https://example.org/?x=1&amp;y=2\""))
    }
}
