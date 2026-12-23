import ContentCollections
import Foundation
import JSON
import JSONStreaming
import LineRecords
import Testing

private let schema = #"{"$schema":"https://json-schema.org/draft/2020-12/schema","type":"object","required":["id"],"properties":{"id":{"type":["string","integer"]},"n":{"type":"number"},"note":{"type":["string","null"]}}}"#

private func tree(_ bytes: [UInt8]) throws -> ContentMemoryFileTree {
    try ContentMemoryFileTree(["data.ndjson": bytes, "schema.json": Array(schema.utf8)])
}
private func configuration(_ format: some ContentFormat = LineRecordsFormat(), limits: ContentLimits = .default) -> ContentConfiguration {
    ContentConfiguration(collections: [.records("lines", sources: [.file("data.ndjson")], format: format, schema: "schema.json", id: .field("/id"))],
                         limits: limits)
}
private func load(_ bytes: [UInt8], limits: ContentLimits = .default) async throws -> ContentSnapshot {
    try await ContentLoader(files: tree(bytes), configuration: configuration(limits: limits)).load()
}
private func load(_ text: String, limits: ContentLimits = .default) async throws -> ContentSnapshot { try await load(Array(text.utf8), limits: limits) }
private func errors(_ bytes: [UInt8], limits: ContentLimits = .default) async throws -> [ContentError] {
    do { _ = try await load(bytes, limits: limits); return [] } catch let failure as ContentLoadFailure { return failure.errors }
}
/// The values that Swift-JSON's asynchronous reader finds, or nil if it refuses the input.
private func readerValues(_ bytes: [UInt8]) async -> [JSON]? {
    let source = AsyncStream<JSONByteChunk> { $0.yield(JSONByteChunk(bytes)); $0.finish() }
    return try? await NDJSONValueSequence(source).collectComplete(maximumCount: 1000).result
}

@Suite struct LineRecordsTests {
    @Test("LF, CRLF and a missing last line end give the same records", arguments: [
        "{\"id\":\"a\"}\n{\"id\":\"b\"}\n", "{\"id\":\"a\"}\r\n{\"id\":\"b\"}\r\n", "{\"id\":\"a\"}\n{\"id\":\"b\"}", " {\"id\":\"a\"}\t\r\n{\"id\":\"b\"}",
    ])
    func lineEnds(text: String) async throws {
        let records = try await load(text).records("lines")
        #expect(records.map(\.id) == ["a", "b"])
        #expect(records.map(\.location.line) == [1, 2])
        #expect(records.map(\.location.index) == [0, 1])
        #expect(await readerValues(Array(text.utf8)) == records.map(\.data))
    }

    @Test("an empty file is a valid collection without records")
    func emptyFile() async throws {
        #expect(try await load("").records("lines").isEmpty)
        #expect(await readerValues([]) == [])
    }

    /// Each input, the line of the error, and whether Swift-JSON's reader refuses it as well.
    static let refused: [(name: String, bytes: [UInt8], line: Int, readerRefuses: Bool)] = [
        ("blank line", Array("{\"id\":\"a\"}\n\n{\"id\":\"b\"}\n".utf8), 2, true),
        ("line of spaces", Array("{\"id\":\"a\"}\n \t\n".utf8), 2, true),
        ("blank CRLF line", Array("{\"id\":\"a\"}\r\n\r\n".utf8), 2, true),
        ("two line ends at the end", Array("{\"id\":\"a\"}\n\n".utf8), 2, true),
        ("only a line end", Array("\n".utf8), 1, true),
        ("CR between records", Array("{\"id\":\"a\"}\r{\"id\":\"b\"}".utf8), 1, true),
        ("CR inside a record", Array("{\"id\":\"a\"}\n{\"id\":\r\"b\"}\n".utf8), 2, false),
        ("CR at the end of the file", Array("{\"id\":\"a\"}\r".utf8), 1, false),
        ("byte order mark", [0xEF, 0xBB, 0xBF] + Array("{\"id\":\"a\"}\n".utf8), 1, true),
        ("invalid UTF-8", Array("{\"id\":\"a\"}\n{\"id\":\"".utf8) + [0xFF] + Array("\"}\n".utf8), 2, true),
        ("malformed later line", Array("{\"id\":\"a\"}\n{\"id\":\"b\"}\n{\"id\":\n".utf8), 3, true),
        ("two records on one line", Array("{\"id\":\"a\"}\n{\"id\":\"b\"} {\"id\":\"c\"}\n".utf8), 2, true),
        ("record over two lines", Array("{\"id\":\"a\"}\n{\"id\":\n\"b\"}\n".utf8), 2, true),
        ("duplicate key", Array("{\"id\":\"a\"}\n{\"id\":\"b\",\"id\":\"c\"}\n".utf8), 2, true),
    ]
    @Test("malformed input is refused at its physical line", arguments: refused.indices)
    func refusedInput(index: Int) async throws {
        let input = Self.refused[index]
        let found = try await errors(input.bytes)
        #expect(found.count == 1, "\(input.name)")
        #expect(found.first?.code == .decode, "\(input.name)")
        #expect(found.first?.collection == "lines")
        #expect(found.first?.location?.line == input.line, "\(input.name)")
        #expect((await readerValues(input.bytes) == nil) == input.readerRefuses, "\(input.name)")
    }

    @Test("a value that is not an object, a schema violation and a duplicate ID name line, item and pointer")
    func recordErrors() async throws {
        let found = try await errors(Array("{\"id\":\"a\"}\n7\n[]\n{\"id\":\"b\",\"n\":\"x\"}\n{\"n\":1}\n{\"id\":\"a\"}\n".utf8))
        #expect(found.map(\.code) == [.recordNotObject, .recordNotObject, .schemaViolation, .missingID, .duplicateID])
        #expect(found.map(\.location?.line) == [2, 3, 4, 5, 6])
        #expect(found.map(\.location?.index) == [1, 2, 3, 4, 5])
        #expect(found[2].pointer == "/n")
        #expect(found[2].schemaLocation?.contains("/properties/n/type") == true)
        // Swift-JSON's reader is not limited to objects.
        #expect(await readerValues(Array("7\n[]\n".utf8))?.count == 2)
    }

    @Test("missing and null stay different, numbers keep every digit, and Unicode is unchanged")
    func values() async throws {
        let text = "{\"id\":9007199254740993,\"n\":0.30000000000000000001}\n{\"id\":\"e\u{301}\",\"note\":null}\n{\"id\":\"\u{e9}\",\"note\":\"潮\"}\n"
        let records = try await load(text).records("lines")
        #expect(records.map(\.id) == ["9007199254740993", "e\u{301}", "\u{e9}"])
        let writer = JSONWriter(options: JSONWritingOptions(numberStyle: .preserved))
        #expect(try records.map { try writer.writeString($0.data) } == text.split(separator: "\n").map(String.init))
        #expect(await readerValues(Array(text.utf8)) == records.map(\.data))
    }

    @Test("the limits of the load apply to the file, the records and the depth of a line")
    func limits() async throws {
        let text = "{\"id\":\"a\"}\n{\"id\":\"b\"}\n{\"id\":\"c\",\"x\":[[[[1]]]]}\n"
        _ = try await load(text, limits: ContentLimits(maxFileBytes: max(text.utf8.count, schema.utf8.count), maxEntries: 3, maxDepth: 5))
        let entries = try await errors(Array(text.utf8), limits: ContentLimits(maxEntries: 2))
        #expect(entries.map(\.code) == [.limitExceeded] && entries.first?.location?.line == 3)
        let depth = try await errors(Array(text.utf8), limits: ContentLimits(maxDepth: 4))
        #expect(depth.map(\.code) == [.limitExceeded] && depth.first?.location?.line == 3)
        let long = Array(repeating: "{\"id\":\"a\"}\n", count: 1000).joined()
        let size = try await errors(Array(long.utf8), limits: ContentLimits(maxFileBytes: 5000))
        #expect(size.map(\.code) == [.limitExceeded])
    }

    @Test("a refused or cancelled reload keeps the snapshot, and the next good one replaces it")
    func recovery() async throws {
        let store = ContentStore(files: try tree(Array("{\"id\":\"a\"}\n".utf8)), configuration: configuration())
        let first = try await store.reload()
        await #expect(throws: ContentLoadFailure.self) { try await store.reload(files: tree(Array("{\"id\":\"a\"}\n{\"id\"".utf8))) }
        #expect(await store.current === first)
        let next = try tree(Array("{\"id\":\"a\"}\n{\"id\":\"b\"}\n".utf8))
        let cancelled = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            try await store.reload(files: next)
        }
        await #expect(throws: CancellationError.self) { try await cancelled.value }
        #expect(await store.current === first)
        try await store.reload(files: next)
        #expect(try await store.current?.records("lines").count == 2)
    }

    @Test("a cancelled task stops between lines")
    func cancellationInsideAFile() async throws {
        struct Cancelling: ContentFormat {
            let identity = "cancelling"
            func decode(_ bytes: [UInt8], context: ContentFormatContext) throws -> [ContentDecodedItem] {
                withUnsafeCurrentTask { $0?.cancel() }
                return try LineRecordsFormat().decode(bytes, context: context)
            }
        }
        // The last line is malformed. Its error would show that all lines were read.
        let bytes = Array((String(repeating: "{\"id\":\"a\"}\n", count: 5000) + "{").utf8)
        let task = Task { try await ContentLoader(files: tree(bytes), configuration: configuration(Cancelling())).load() }
        await #expect(throws: CancellationError.self) { try await task.value }
    }

    @Test("the same bytes give the same generation; another line end or another format does not")
    func generation() async throws {
        let text = "{\"id\":\"a\"}\n{\"id\":\"b\"}\n"
        let first = try await load(text)
        #expect(try await load(text).generation == first.generation)
        #expect(try await load(text.replacing("\n", with: "\r\n")).generation != first.generation)
        // One line is also one JSON file. The format is part of the generation.
        let one = try tree(Array("{\"id\":\"a\"}\n".utf8))
        let asLines = try await ContentLoader(files: one, configuration: configuration()).load()
        let asFile = try await ContentLoader(files: one, configuration: configuration(JSONContentFormat())).load()
        #expect(try asLines.records("lines").map(\.data) == asFile.records("lines").map(\.data) && asLines.generation != asFile.generation)
    }

    @Test("the project loads through the manifest, equals the same records as a JSON array, and refuses options and documents")
    func manifest() async throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("project")
        let formats = ContentFormatRegistry.standard.registeringLineRecords()
        var files: [String: [UInt8]] = [:]
        for path in ["content.json", "stations.json", "readings.ndjson", "schemas/station.schema.json", "schemas/reading.schema.json"] {
            files[path] = Array(try Data(contentsOf: root.appendingPathComponent(path)))
        }
        func load(_ manifest: (String) -> String = { $0 }, _ change: (inout [String: [UInt8]]) -> Void = { _ in }) async throws -> ContentSnapshot {
            var files = files
            files["content.json"] = Array(manifest(String(decoding: files["content.json"] ?? [], as: UTF8.self)).utf8)
            change(&files)
            let tree = try ContentMemoryFileTree(files)
            return try await ContentLoader(files: tree, configuration: .manifest(files: tree, formats: formats)).load()
        }
        let lines = try await load()
        let array = try await load({ $0.replacing("\"lineRecords\"", with: "{\"json\":{\"layout\":\"array\"}}") }) { files in
            let records = String(decoding: files["readings.ndjson"] ?? [], as: UTF8.self).split(separator: "\n")
            files["readings.ndjson"] = Array("[\(records.joined(separator: ","))]".utf8)
        }
        let readings = try lines.records("readings")
        #expect(readings.map(\.id) == ["r1", "r2", "r3"])
        #expect(try readings.map(\.data) == array.records("readings").map(\.data))
        #expect(try readings.map { try lines.resolve($0, at: "/station")?.id } == ["quay", "muehle", "quay"])
        #expect(try array.records("readings").map { try array.resolve($0, at: "/station")?.id } == ["quay", "muehle", "quay"])
        await #expect(throws: ContentLoadFailure.self) { _ = try await load { $0.replacing("\"lineRecords\"", with: "{\"lineRecords\":{\"x\":1}}") } }

        let document = ContentConfiguration(collections: [.document("lines", sources: [.file("data.ndjson")], format: LineRecordsFormat(), schema: "schema.json")])
        let failure = await #expect(throws: ContentLoadFailure.self) { try await ContentLoader(files: tree(Array("{\"id\":\"a\"}\n".utf8)), configuration: document).load() }
        #expect(failure?.errors.map(\.code) == [.configuration])
    }
}
