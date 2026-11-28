@testable import Website
import Foundation
import Liquid
import Testing

@Suite("Reference host generation isolation")
struct GenerationIsolationTests {
    @Test("a request keeps route lookup and page context from the same generation")
    func requestCapturesOneGeneration() async throws {
        let fixture = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .appendingPathComponent("../../content").standardizedFileURL
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("website-\(UUID().uuidString)")
        try FileManager.default.copyItem(at: fixture, to: root)
        defer { try? FileManager.default.removeItem(at: root) }
        let site = Site(root: root)
        await site.reload()
        let before = try #require(await site.liquid)
        let post = try #require(before.entry("posts", id: "hello"))
        let path = root.appendingPathComponent("posts/hello.md")
        let original = try String(contentsOf: path, encoding: .utf8)
        try original.replacingOccurrences(of: "Hello, collections", with: "Changed title").write(to: path, atomically: true, encoding: .utf8)
        await site.reload()
        let after = try #require(await site.liquid)
        let source = "{{ post.title }}|{{ collections.posts[0].title }}"
        let oldContext = LiquidObject(before.context.entries + [.init("post", post)])
        let mixedContext = LiquidObject(after.context.entries + [.init("post", post)])
        let expected = try await before.engine().render(template: source, context: oldContext)
        let observed = try await after.engine().render(template: source, context: mixedContext)
        #expect(observed == expected)
    }
}
