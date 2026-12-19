@testable import ContentCollections
import Foundation
import Testing
#if canImport(Darwin)
import Darwin
#elseif canImport(Glibc)
import Glibc
#elseif canImport(Musl)
import Musl
#elseif canImport(Android)
import Android
#endif

@Suite("Bounded input admission")
struct InputAdmissionTests {
    @Test("an oversized manifest is rejected at the bootstrap boundary")
    func oversizedManifest() throws {
        let root = try TempContent()
        let manifest = root.url.appendingPathComponent("content.json")
        try Data().write(to: manifest)
        let file = try FileHandle(forWritingTo: manifest)
        try file.truncate(atOffset: UInt64(ContentLimits.default.maxFileBytes) + 1)
        try file.close()

        let failure = try #require(throws: ContentLoadFailure.self) {
            try ContentConfiguration.manifest(root: root.url)
        }
        #expect(failure.codes == [.limitExceeded])
        #expect(failure.errors.first?.location?.file == "content.json")
    }

    @Test("an in-memory manifest has the same bootstrap limit before parsing")
    func oversizedManifestBytes() throws {
        let bytes = [UInt8](repeating: 0x20, count: ContentLimits.default.maxFileBytes + 1)
        let failure = try #require(throws: ContentLoadFailure.self) {
            try ContentConfiguration(manifest: bytes, file: "authored.json")
        }
        #expect(failure.codes == [.limitExceeded])
        #expect(failure.errors.first?.location?.file == "authored.json")
    }

    @Test("an inline source is subject to the per-input byte limit")
    func oversizedInlineSource() async throws {
        let root = try TempContent(["schema.json": "{}"])
        let input = #"{"value":""# + String(repeating: "a", count: 80) + #""}"#
        let configuration = ContentConfiguration(collections: [
            .records("items", sources: [.inline(name: "large.json", bytes: Array(input.utf8))], schema: "schema.json")
        ], limits: ContentLimits(maxFileBytes: 32))

        let failure = try #require(await root.failure(configuration))
        #expect(failure.codes == [.limitExceeded])
        #expect(failure.errors.first?.location?.file == "large.json")
    }

    @Test("regular files at the exact per-file and aggregate limits are admitted")
    func exactLimits() async throws {
        let root = try TempContent(["schema.json": "{}", "item.json": "{}"])
        let configuration = ContentConfiguration(collections: [
            .records("items", sources: [.file("item.json")], schema: "schema.json")
        ], limits: ContentLimits(maxFileBytes: 2, maxTotalBytes: 4, maxFiles: 2))
        let snapshot = try await root.load(configuration)
        #expect(try snapshot.records("items").count == 1)
    }

    @Test("aggregate exhaustion and oversized schemas and content are diagnosed")
    func byteLimits() async throws {
        let root = try TempContent(["schema.json": "{}", "item.json": #"{"x":1}"#])
        func configuration(_ limits: ContentLimits) -> ContentConfiguration {
            .init(collections: [.records("items", sources: [.file("item.json")], schema: "schema.json")], limits: limits)
        }
        let aggregate = try #require(await root.failure(configuration(.init(maxFileBytes: 16, maxTotalBytes: 8))))
        #expect(aggregate.codes.contains(.limitExceeded))
        #expect(aggregate.errors.contains { $0.message.contains("maxTotalBytes") })
        let content = try #require(await root.failure(configuration(.init(maxFileBytes: 4))))
        #expect(content.errors.contains { $0.code == .limitExceeded && $0.location?.file == "item.json" })
        try root.write("schema.json", #"{"type":"object"}"#)
        let schema = try #require(await root.failure(configuration(.init(maxFileBytes: 4))))
        #expect(schema.errors.contains { $0.code == .limitExceeded && $0.location?.file == "schema.json" })
    }

    @Test("nonmatching entries consume discovery capacity")
    func nonmatchingEntries() async throws {
        let root = try TempContent(["schema.json": "{}", "items/a.txt": "x", "items/b.txt": "x", "items/c.json": "{}"])
        func configuration(_ maximum: Int) -> ContentConfiguration {
            .init(collections: [.records("items", sources: [.directory("items", matching: "*.json")], schema: "schema.json")],
                  limits: .init(maxVisitedEntries: maximum))
        }
        let snapshot = try await root.load(configuration(3))
        #expect(try snapshot.records("items").count == 1)
        let failure = try #require(await root.failure(configuration(2)))
        #expect(failure.errors.contains { $0.code == .limitExceeded && $0.message.contains("maxVisitedEntries") })
    }

    @Test("directory count and descent depth have independent ceilings")
    func directoryLimits() async throws {
        let root = try TempContent(["schema.json": "{}", "items/one/two/item.json": "{}"])
        func configuration(_ limits: ContentLimits) -> ContentConfiguration {
            .init(collections: [.records("items", sources: [.directory("items", matching: "**/*.json")], schema: "schema.json")], limits: limits)
        }
        #expect(try await root.load(configuration(.init(maxVisitedDirectories: 3, maxTraversalDepth: 2))).records("items").count == 1)
        let directories = try #require(await root.failure(configuration(.init(maxVisitedDirectories: 2))))
        #expect(directories.errors.contains { $0.code == .limitExceeded && $0.message.contains("maxVisitedDirectories") })
        let depth = try #require(await root.failure(configuration(.init(maxTraversalDepth: 1))))
        #expect(depth.errors.contains { $0.code == .limitExceeded && $0.message.contains("maxTraversalDepth") })
    }

    @Test("manifest and Swift discovery policies have the same generation")
    func manifestPolicy() async throws {
        let root = try TempContent(["schema.json": "{}", "items/a.json": "{}"])
        let manifest = #"""
        {"version":1,"collections":{"items":{"mode":"records","sources":[{"directory":"items","matching":"*.json"}],"schema":"schema.json"}},
         "limits":{"maxFileBytes":2,"maxTotalBytes":4,"maxFiles":2,"maxVisitedEntries":3,"maxVisitedDirectories":2,"maxTraversalDepth":1,"maxGlobMatchWork":1000}}
        """#
        try root.write("content.json", manifest)
        let authored = try ContentConfiguration.manifest(root: root.url)
        let swift = ContentConfiguration(collections: [
            .records("items", sources: [.directory("items", matching: "*.json")], schema: "schema.json")
        ], limits: .init(maxFileBytes: 2, maxTotalBytes: 4, maxFiles: 2,
                         maxVisitedEntries: 3, maxVisitedDirectories: 2, maxTraversalDepth: 1, maxGlobMatchWork: 1000))
        let authoredSnapshot = try await root.load(authored)
        let swiftSnapshot = try await root.load(swift)
        #expect(authoredSnapshot.generation == swiftSnapshot.generation)
        var changed = swift
        changed.limits.maxVisitedEntries = 4
        #expect(try await root.load(changed).generation != swiftSnapshot.generation)
        changed = swift
        changed.limits.maxGlobMatchWork = 1001
        #expect(try await root.load(changed).generation != swiftSnapshot.generation)
    }

    @Test("a failed admission reload preserves the committed snapshot")
    func failedReload() async throws {
        let root = try TempContent(["schema.json": "{}", "item.json": "{}"])
        let configuration = ContentConfiguration(collections: [
            .records("items", sources: [.file("item.json")], schema: "schema.json")
        ], limits: .init(maxFileBytes: 8))
        let store = ContentStore(root: root.url, configuration: configuration)
        let prior = try await store.reload()
        try root.write("item.json", #"{"long":"content"}"#)
        await #expect(throws: ContentLoadFailure.self) { try await store.reload() }
        #expect(await store.current === prior)
    }

#if !os(WASI)  // needs POSIX features WASI lacks
    @Test("a FIFO is refused without reading its contents")
    func specialFile() throws {
        let root = try TempContent()
        let url = root.url.appendingPathComponent("pipe")
        #expect(mkfifo(url.path, 0o600) == 0)
        let failure = try #require(throws: ContentError.self) {
            try BoundedFileReader.read(url, location: ContentLocation(file: "pipe"), maximum: 8, limitMessage: "limit")
        }
        #expect(failure.code == .readFailed)
        #expect(failure.location?.file == "pipe")
    }
#endif

#if !os(WASI)  // needs POSIX features WASI lacks
    @Test("manifest, schema, and content reject a FIFO without blocking")
    func specialFileAtLoadBoundaries() async throws {
        let root = try TempContent(["schema.json": "{}", "item.json": "{}"])
        #expect(mkfifo(root.url.appendingPathComponent("pipe").path, 0o600) == 0)
        let manifest = try #require(throws: ContentLoadFailure.self) {
            try ContentConfiguration.manifest("pipe", root: root.url)
        }
        #expect(manifest.codes == [.readFailed])
        let schemaConfig = ContentConfiguration(collections: [
            .records("items", sources: [.file("item.json")], schema: "pipe")
        ])
        let schema = try #require(await root.failure(schemaConfig))
        #expect(schema.errors.contains { $0.code == .readFailed && $0.location?.file == "pipe" })
        let contentConfig = ContentConfiguration(collections: [
            .records("items", sources: [.file("pipe")], schema: "schema.json")
        ])
        let content = try #require(await root.failure(contentConfig))
        #expect(content.errors.contains { $0.code == .readFailed && $0.location?.file == "pipe" })
    }
#endif

    @Test("NUL bytes in authored paths are rejected before filesystem access")
    func nulPath() async throws {
        let root = try TempContent(["schema.json": "{}"])
        let manifest = try #require(throws: ContentLoadFailure.self) {
            try ContentConfiguration.manifest("content\0.json", root: root.url)
        }
        #expect(manifest.codes == [.configuration])
        let configuration = ContentConfiguration(collections: [
            .records("items", sources: [.file("bad\0.json")], schema: "schema.json")
        ])
        let failure = try #require(await root.failure(configuration))
        #expect(failure.codes.contains(.configuration))
        #expect(!failure.description.contains(root.url.path))
    }

    @Test("discovery counters reject arithmetic overflow")
    func discoveryOverflow() throws {
        let root = try TempContent(["items/a.txt": "a"])
        let contentRoot = try ContentRoot(root.url)
        let directory = try RelativePath("items")
        let glob = try #require(Glob("*.json"))
        var entries = DirectoryDiscovery(entries: Int.max, directories: 0)
        let entryError = try #require(throws: ContentError.self) {
            try contentRoot.files(in: directory, matching: glob, limits: .init(maxVisitedEntries: Int.max), discovery: &entries)
        }
        #expect(entryError.code == .limitExceeded)
        var directories = DirectoryDiscovery(entries: 0, directories: Int.max)
        let directoryError = try #require(throws: ContentError.self) {
            try contentRoot.files(in: directory, matching: glob, limits: .init(maxVisitedDirectories: Int.max), discovery: &directories)
        }
        #expect(directoryError.code == .limitExceeded)
    }

    @Test("cancellation interrupts a chunked file read")
    func cancelRead() async throws {
        let root = try TempContent(["large.json": String(repeating: " ", count: 40_000)])
        let url = root.url.appendingPathComponent("large.json")
        let interrupted = await Task { () -> Bool in
            var checks = 0
            do {
                _ = try BoundedFileReader.read(url, location: ContentLocation(file: "large.json"), maximum: 40_000,
                                               limitMessage: "limit", checkpoint: {
                    checks += 1
                    if checks == 3 { withUnsafeCurrentTask { $0?.cancel() } }
                    try Task.checkCancellation()
                })
                return false
            } catch is CancellationError { return checks == 3 }
            catch { return false }
        }.value
        #expect(interrupted)
    }

    @Test("cancellation interrupts directory enumeration")
    func cancelDiscovery() async throws {
        let root = try TempContent(["items/a.txt": "a", "items/b.txt": "b"])
        let url = root.url
        let interrupted = await Task { () -> Bool in
            var checks = 0
            var discovery = DirectoryDiscovery()
            do {
                let contentRoot = try ContentRoot(url)
                let directory = try RelativePath("items")
                guard let glob = Glob("*.json") else { return false }
                _ = try contentRoot.files(in: directory, matching: glob, limits: .default, discovery: &discovery,
                                          checkpoint: {
                    checks += 1
                    if checks == 3 { withUnsafeCurrentTask { $0?.cancel() } }
                    try Task.checkCancellation()
                })
                return false
            } catch is CancellationError { return checks == 3 }
            catch { return false }
        }.value
        #expect(interrupted)
    }
}
