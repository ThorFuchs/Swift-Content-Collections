@testable import Website
import ContentCollections
import ContentCollectionsLiquid
import Foundation
import Liquid
import Testing

private actor SnapshotQueue {
    var snapshots: [ContentSnapshot]
    init(_ snapshots: [ContentSnapshot]) { self.snapshots = snapshots }
    func next() -> ContentSnapshot { snapshots.removeFirst() }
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

private func twoSnapshots() async throws -> (ContentSnapshot, ContentSnapshot) {
    let fixture = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
        .appendingPathComponent("../../content").standardizedFileURL
    let root = FileManager.default.temporaryDirectory.appendingPathComponent("website-\(UUID().uuidString)")
    try FileManager.default.copyItem(at: fixture, to: root)
    defer { try? FileManager.default.removeItem(at: root) }
    let site = Site(root: root)
    await site.reload()
    let first = try #require(await site.current?.snapshot)
    let file = root.appendingPathComponent("posts/hello.md")
    let text = try String(contentsOf: file, encoding: .utf8)
    try text.replacingOccurrences(of: "Hello, collections", with: "Changed title").write(to: file, atomically: true, encoding: .utf8)
    await site.reload()
    return (first, try #require(await site.current?.snapshot))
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
        await site.reload()
        let before = try #require(await site.current)
        let post = try #require(before.liquid.entry("posts", id: "hello"))
        let path = root.appendingPathComponent("posts/hello.md")
        let original = try String(contentsOf: path, encoding: .utf8)
        try original.replacingOccurrences(of: "Hello, collections", with: "Changed title").write(to: path, atomically: true, encoding: .utf8)
        await site.reload()
        let after = try #require(await site.current)
        #expect(before.snapshot.generation != after.snapshot.generation)
        let observed = try await before.render("witness", variables: [.init("post", post)])
        #expect(observed == "Hello, collections|Hello, collections")
        let newPost = try #require(after.liquid.entry("posts", id: "hello"))
        #expect(try await after.render("witness", variables: [.init("post", newPost)]) == "Changed title|Changed title")
    }

    @Test("resident admission failure retains the preceding complete generation")
    func admissionFailure() async throws {
        let (first, second) = try await twoSnapshots()
        let queue = SnapshotQueue([first, second])
        let site = Site(load: { await queue.next() }, prepare: { snapshot in
            if snapshot.generation == second.generation {
                let liquid = try ContentLiquid(snapshot: snapshot)
                _ = try liquid.residentEnvironment(limits: .init(nodes: 0))
            }
            return try PreparedGeneration(snapshot: snapshot, templates: [:])
        })
        await site.reload()
        let admitted = try #require(await site.current)
        await site.reload()
        #expect(await site.current?.snapshot === admitted.snapshot)
        #expect(await site.failure != nil)
    }

    @Test("an older suspended reload cannot replace a newer admitted generation")
    func overlappingReloads() async throws {
        let (first, second) = try await twoSnapshots()
        let queue = SnapshotQueue([first, second])
        let gate = Gate()
        let site = Site(load: { await queue.next() }, prepare: { snapshot in
            if snapshot.generation == first.generation { await gate.block() }
            return try PreparedGeneration(snapshot: snapshot, templates: [:])
        })
        let older = Task { await site.reload() }
        await gate.waitForEntry()
        await site.reload()
        #expect(await site.current?.snapshot === second)
        await gate.release()
        await older.value
        #expect(await site.current?.snapshot === second)
    }
}
