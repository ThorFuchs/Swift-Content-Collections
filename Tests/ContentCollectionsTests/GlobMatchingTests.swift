@testable import ContentCollections
import Foundation
import Testing

@Suite("Bounded glob matching")
struct GlobMatchingTests {
    private struct TooMuchWork: Error {}

    @Test("a wildcard segment terminal mismatch does not revisit combinatorial states")
    func segmentMismatch() throws {
        let pattern = String(repeating: "*a", count: 10) + "b"
        let glob = try #require(Glob(pattern))
        var operations = 0
        do {
            let result = try glob.matches([String(repeating: "a", count: 18)]) {
                operations += 1
                if operations > 10_000 { throw TooMuchWork() }
            }
            #expect(!result)
        } catch is TooMuchWork {
            Issue.record("segment matcher exceeded 10,000 operations on a small terminal mismatch")
        }
    }

    @Test("recursive path wildcard mismatch does not revisit combinatorial states")
    func pathMismatch() throws {
        let pattern = Array(repeating: "**", count: 8).joined(separator: "/") + "/b"
        let glob = try #require(Glob(pattern))
        var operations = 0
        do {
            let result = try glob.matches(Array(repeating: "a", count: 16)) {
                operations += 1
                if operations > 10_000 { throw TooMuchWork() }
            }
            #expect(!result)
        } catch is TooMuchWork {
            Issue.record("path matcher exceeded 10,000 operations on a small terminal mismatch")
        }
    }

    @Test("representative globs preserve wildcard, recursive and hidden-name behavior")
    func representativePatterns() throws {
        let cases: [(String, [String], Bool)] = [
            ("file.json", ["file.json"], true), ("file.json", ["other.json"], false),
            ("*.json", ["a.json"], true), ("*a*b?", ["zzaxby"], true),
            ("?.json", ["ab.json"], false), ("?.json", ["é.json"], true),
            ("é.json", ["e\u{301}.json"], true),
            ("*.json", [".hidden.json"], false), (".*.json", [".hidden.json"], true),
            ("**/*.json", ["a.json"], true), ("**/*.json", ["x", "a.json"], true),
            ("**/*.json", [".hidden", "a.json"], false),
            ("**/.hidden.json", ["x", ".hidden.json"], true),
            ("a/**/b", ["a", "b"], true), ("a/**/b", ["a", "x", "y", "b"], true),
            ("a/**/b", ["a", ".x", "b"], false)
        ]
        for (pattern, path, expected) in cases {
            let glob = try #require(Glob(pattern))
            #expect(try glob.matches(path) == expected, "pattern \(pattern), path \(path)")
        }
    }

    @Test("long patterns and paths are matched without recursive stack growth")
    func longInputs() throws {
        let glob = try #require(Glob(String(repeating: "a", count: 20_000) + "b"))
        #expect(try !glob.matches(["a"]))
        let recursive = try #require(Glob("**/last"))
        #expect(try !recursive.matches(Array(repeating: "part", count: 2_000)))
    }

    @Test("deep source discovery uses the configured limit without recursive descent")
    func deepDiscovery() async throws {
        let path = Array(repeating: "d", count: 80).joined(separator: "/")
        let root = try TempContent(["schema.json": "{}", "items/\(path)/a.json": "{}"])
        let configuration = ContentConfiguration(collections: [
            .records("items", sources: [.directory("items", matching: "**/*.json")], schema: "schema.json")
        ], limits: .init(maxTraversalDepth: Int.max))
        let snapshot = try await root.load(configuration)
        #expect(try snapshot.records("items").count == 1)
    }

    @Test("matching-work exhaustion and arithmetic overflow are explicit limits")
    func matchingLimit() throws {
        let glob = try #require(Glob("*.json"))
        var work = 0
        let failure = try #require(throws: ContentError.self) {
            try glob.matches(["article.json"], work: &work, limit: 3, checkpoint: {})
        }
        #expect(failure.code == .limitExceeded)
        #expect(failure.message.contains("maxGlobMatchWork"))
        var overflowing = Int.max
        let overflow = try #require(throws: ContentError.self) {
            try glob.matches(["a"], work: &overflowing, limit: Int.max, checkpoint: {})
        }
        #expect(overflow.code == .limitExceeded)
    }

    @Test("matching checks cancellation during dynamic-programming work")
    func cancellation() async throws {
        let glob = try #require(Glob(String(repeating: "*a", count: 10) + "b"))
        let interrupted = await Task { () -> Bool in
            var checks = 0
            var work = 0
            do {
                _ = try glob.matches([String(repeating: "a", count: 18)], work: &work, limit: 100_000) {
                    checks += 1
                    if checks == 20 { withUnsafeCurrentTask { $0?.cancel() } }
                    try Task.checkCancellation()
                }
                return false
            } catch is CancellationError { return checks == 20 }
            catch { return false }
        }.value
        #expect(interrupted)
    }

    @Test("matching work is shared across directory sources and a failed reload keeps the snapshot")
    func loadWideLimit() async throws {
        let root = try TempContent(["schema.json": "{}", "one/a.json": "{}"])
        try FileManager.default.createDirectory(at: root.url.appendingPathComponent("two"), withIntermediateDirectories: true)
        let contentRoot = try ContentRoot(root.url)
        let glob = try #require(Glob("*.json"))
        var probe = DirectoryDiscovery()
        _ = try contentRoot.files(in: RelativePath("one"), matching: glob, limits: .default, discovery: &probe)
        #expect(probe.matchWork > 0)
        let configuration = ContentConfiguration(collections: [
            .records("items", sources: [.directory("one", matching: "*.json"),
                                         .directory("two", matching: "*.json", optional: true)], schema: "schema.json")
        ], limits: .init(maxGlobMatchWork: probe.matchWork))
        let store = ContentStore(root: root.url, configuration: configuration)
        let prior = try await store.reload()
        try root.write("two/a.json", "{}")
        do {
            _ = try await store.reload()
            Issue.record("expected matching-work exhaustion")
        } catch let failure as ContentLoadFailure {
            #expect(failure.errors.contains { $0.code == .limitExceeded && $0.message.contains("maxGlobMatchWork") && $0.location?.file == "two/a.json" })
        }
        #expect(await store.current === prior)
        var changed = configuration
        changed.limits.maxGlobMatchWork += 1_000
        let updated = try await root.load(changed)
        #expect(updated.generation != prior.generation)
    }
}
