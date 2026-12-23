import ContentCollections
#if canImport(Glibc)
import Glibc
#elseif canImport(Darwin)
import Darwin
#elseif canImport(Musl)
import Musl
#elseif canImport(Android)
import Android
#endif
import Foundation
import JSON
import Testing

/// At least one negative test per `ContentError.Code`.
@Suite("Errors")
struct ErrorTests {
    func records(_ name: String = "items", sources: [ContentSource] = [.directory("items", matching: "*.json")],
                 format: any ContentFormat = .json, schema: String = "schema.json",
                 id: ContentIDStrategy = .none, limits: ContentLimits = .default) -> ContentConfiguration {
        ContentConfiguration(collections: [.records(name, sources: sources, format: format, schema: schema, id: id)], limits: limits)
    }

    @Test("configuration: bad names, duplicates, document IDs, empty sources and zero limits are all reported")
    func configuration() async throws {
        let content = try TempContent(["schema.json": objectSchema])
        let failure = try #require(await content.failure(ContentConfiguration(collections: [
            .records("Bad Name", sources: [.file("a.json")], schema: "schema.json"),
            .records("dup", sources: [.file("a.json")], schema: "schema.json"),
            .records("dup", sources: [], schema: "schema.json"),
            .init(name: "doc", mode: .document, sources: [.file("a.json")], format: .json, schema: "schema.json", id: .fileStem),
        ], limits: ContentLimits(maxEntries: 0))))
        #expect(failure.codes == Array(repeating: .configuration, count: 5))
        #expect(failure.errors.contains { $0.collection == "Bad Name" })
        #expect(failure.errors.contains { $0.collection == "doc" && $0.message.contains("ID strategy") })
        #expect(failure.errors.contains { $0.message.contains("maxEntries") })

        let empty = try #require(await content.failure(ContentConfiguration(collections: [])))
        #expect(empty.codes == [.configuration])
    }

    @Test("fileNotFound: missing root, missing file, empty directory match")
    func fileNotFound() async throws {
        let content = try TempContent(["schema.json": objectSchema, "items/readme.txt": "x"])
        let missingFile = try #require(await content.failure(records(sources: [.file("nope.json")])))
        #expect(missingFile.codes == [.fileNotFound])
        #expect(missingFile.errors[0].location?.file == "nope.json")

        let noMatch = try #require(await content.failure(records()))
        #expect(noMatch.codes == [.fileNotFound])
        #expect(noMatch.errors[0].message.contains("matched no files"))

        let missingSchema = try #require(await content.failure(records(sources: [.inline(name: "a.json", bytes: Array("{}".utf8))], schema: "nope.json")))
        #expect(missingSchema.codes == [.fileNotFound])

        let gone = content.url.appendingPathComponent("does-not-exist")
        do {
            _ = try await ContentLoader(root: gone, configuration: records()).load()
            Issue.record("expected failure")
        } catch let failure as ContentLoadFailure {
            #expect(failure.codes == [.fileNotFound])
            #expect(!failure.description.contains(gone.path))   // no absolute paths in messages
        }
    }

    @Test("pathOutsideRoot: '..', absolute paths and symlinks leaving the root")
    func pathOutsideRoot() async throws {
        let outside = try TempContent(["secret.json": #"{"a":1}"#])
        let content = try TempContent(["schema.json": objectSchema])
        let dotdot = try #require(await content.failure(records(sources: [.file("../secret.json")])))
        #expect(dotdot.codes == [.pathOutsideRoot])
        let absolute = try #require(await content.failure(records(sources: [.file("/etc/hosts")])))
        #expect(absolute.codes == [.pathOutsideRoot])

        #if !os(WASI)  // WASI preopens refuse symbolic links that leave them
        try FileManager.default.createDirectory(at: content.url.appendingPathComponent("items"), withIntermediateDirectories: true)
        try FileManager.default.createSymbolicLink(at: content.url.appendingPathComponent("items/link.json"),
                                                   withDestinationURL: outside.url.appendingPathComponent("secret.json"))
        let viaGlob = try #require(await content.failure(records()))
        #expect(viaGlob.codes == [.pathOutsideRoot])
        let viaFile = try #require(await content.failure(records(sources: [.file("items/link.json")])))
        #expect(viaFile.codes == [.pathOutsideRoot])
        #endif
    }

#if !os(WASI)  // needs POSIX features WASI lacks
    @Test("readFailed: an entry that exists but cannot be read (a Unix socket named like a file)")
    func readFailed() async throws {
        // A socket cannot be opened for reading, not even by root (CI containers run as root,
        // where file permissions would not stop a read). The short /tmp path keeps the socket
        // path under the platform's sockaddr_un limit.
        let root = URL(fileURLWithPath: "/tmp/scc-\(UUID().uuidString.prefix(8))")
        defer { try? FileManager.default.removeItem(at: root) }
        try FileManager.default.createDirectory(at: root.appendingPathComponent("items"), withIntermediateDirectories: true)
        try Data(objectSchema.utf8).write(to: root.appendingPathComponent("schema.json"))
        let socketFD = try makeUnixSocket(at: root.appendingPathComponent("items/a.json").path)
        defer { close(socketFD) }

        do {
            _ = try await ContentLoader(root: root, configuration: records()).load()
            Issue.record("expected the load to fail")
        } catch let failure as ContentLoadFailure {
            #expect(failure.codes == [.readFailed])
            #expect(failure.errors.first?.location?.file == "items/a.json")
        }
    }
#endif

    @Test("decode: invalid JSON and duplicate keys report file and line")
    func decode() async throws {
        let content = try TempContent([
            "schema.json": objectSchema,
            "items/a.json": "{\n  \"x\": 1,\n  \"x\": 2\n}",
            "items/b.json": "{\n  \"y\": \n}",
        ])
        let failure = try #require(await content.failure(records()))
        #expect(failure.codes == [.decode, .decode])
        #expect(failure.errors[0].location?.file == "items/a.json")
        #expect(failure.errors[0].message.contains("duplicate"))
        #expect(failure.errors[0].location?.line == 3)
        #expect(failure.errors[1].location?.file == "items/b.json")

        let layout = try #require(await content.failure(records(sources: [.inline(name: "x.json", bytes: Array("{}".utf8))], format: .json(layout: .array))))
        #expect(layout.codes == [.decode])
    }

    @Test("array records: every element reports its own lines, also for nested, repeated and missing values")
    func arrayLines() async throws {
        let schema = #"""
            {"$schema":"https://json-schema.org/draft/2020-12/schema","type":"object","required":["a"],
             "properties":{"a":{"type":"array","items":{"type":"object","properties":{"b":{"type":"string"}}}}}}
            """#
        // Elements 0, 1 and 3 have the same paths inside; element 1 repeats the shape of the file itself.
        let text = """
            [
              {"a": [{"b": "x"},
                     {"b": 1}]},
              {
                "a": [
                  {"b": 2}, {"b": "y"},
                  {"b":
                    3}
                ]
              },
              {
                "c": []
              },
              {"a": [], "c": {"a": [{"b": 4}]}}, {"a": 5},
              6
            ]
            """
        let content = try TempContent(["schema.json": schema, "items.json": text])
        let failure = try #require(await content.failure(records(sources: [.file("items.json")], format: .json(layout: .array))))
        let found = failure.errors.map { "\($0.location?.index ?? -1) \($0.pointer ?? "-") \($0.location?.line ?? -1)" }
        #expect(found == ["0 /a/1/b 3", "1 /a/0/b 6", "1 /a/2/b 8", "2  11", "4 /a 14", "5  15"])
    }

    @Test("invalidSchema: schema that is not JSON or not a valid Draft 2020-12 schema")
    func invalidSchema() async throws {
        let content = try TempContent([
            "broken.json": "{",
            "wrong.json": #"{"type": 5}"#,
            "items/a.json": "{}",
        ])
        let notJSON = try #require(await content.failure(records(schema: "broken.json")))
        #expect(notJSON.codes == [.invalidSchema])
        let wrong = try #require(await content.failure(records(schema: "wrong.json")))
        #expect(wrong.codes == [.invalidSchema])
        #expect(wrong.errors[0].location?.file == "wrong.json")
    }

    @Test("schemaViolation: one error per failing leaf with pointer, schema location and line")
    func schemaViolation() async throws {
        let content = try TempContent([
            "schema.json": authorSchema,
            "items/a.json": "{\n  \"slug\": \"a\",\n  \"name\": 42,\n  \"extra\": true\n}",
            "items/b.json": #"{"slug":"b"}"#,
        ])
        let failure = try #require(await content.failure(records(id: .field("/slug"))))
        #expect(failure.errors.allSatisfy { $0.code == .schemaViolation && $0.collection == "items" })
        let type = try #require(failure.errors.first { $0.pointer == "/name" })
        #expect(type.location == ContentLocation(file: "items/a.json", line: 3))
        #expect(type.schemaLocation == "/properties/name/type")
        #expect(failure.errors.contains { $0.location?.file == "items/a.json" && $0.schemaLocation?.hasPrefix("/additionalProperties") == true })
        #expect(failure.errors.contains { $0.location?.file == "items/b.json" && $0.schemaLocation == "/required" })
        #expect(!failure.errors.contains { $0.schemaLocation == "/properties" })   // applicators are not reported
    }

    @Test("recordNotObject: a record that is an array or scalar")
    func recordNotObject() async throws {
        let content = try TempContent(["schema.json": anySchema, "items/a.json": "[1]", "items/b.json": "3"])
        let failure = try #require(await content.failure(records()))
        #expect(failure.codes == [.recordNotObject, .recordNotObject])
        #expect(failure.errors[0].message.contains("array"))
    }

    @Test("documentCardinality: zero or several items for a document")
    func documentCardinality() async throws {
        let content = try TempContent(["schema.json": anySchema, "docs/a.json": "1", "docs/b.json": "2"])
        let two = try #require(await content.failure(ContentConfiguration(collections: [
            .document("doc", sources: [.directory("docs", matching: "*.json")], schema: "schema.json"),
        ])))
        #expect(two.codes == [.documentCardinality])
        let zero = try #require(await content.failure(ContentConfiguration(collections: [
            .document("doc", sources: [.file("none.json", optional: true)], schema: "schema.json"),
        ])))
        #expect(zero.codes == [.documentCardinality])

        // A document whose only file is broken reports the decode error, not an extra cardinality error.
        let broken = try #require(await content.failure(ContentConfiguration(collections: [
            .document("doc", sources: [.inline(name: "doc.json", bytes: Array("{".utf8))], schema: "schema.json"),
        ])))
        #expect(broken.codes == [.decode])
    }

    @Test("missingID, invalidID and duplicateID")
    func identity() async throws {
        let content = try TempContent([
            "schema.json": objectSchema,
            "items/1.json": #"{"slug":"same"}"#,
            "items/2.json": #"{"slug":"same"}"#,
            "items/3.json": #"{"other":1}"#,
            "items/4.json": #"{"slug":null}"#,
            "items/5.json": #"{"slug":true}"#,
            "items/6.json": #"{"slug":""}"#,
            "items/7.json": #"{"slug":1.5}"#,
        ])
        let failure = try #require(await content.failure(records(id: .field("/slug"))))
        #expect(failure.codes == [.duplicateID, .missingID, .missingID, .invalidID, .invalidID, .invalidID])
        let duplicate = try #require(failure.first(.duplicateID))
        #expect(duplicate.location?.file == "items/2.json")
        #expect(duplicate.message.contains("items/1.json"))

        let badPointer = try #require(await content.failure(records(id: .field("slug"))))
        #expect(badPointer.codes == [.invalidPointer])
    }

    @Test("limitExceeded: file size, total size, file count, entry count and depth")
    func limits() async throws {
        let content = try TempContent([
            "schema.json": anySchema,
            "items/a.json": #"{"text":"0123456789"}"#,
            "items/b.json": #"{"nested":[[[[1]]]]}"#,
        ])
        let fileBytes = try #require(await content.failure(records(limits: ContentLimits(maxFileBytes: 20))))
        // The schema file and items/a.json are both over 20 bytes; each is reported.
        #expect(fileBytes.errors.allSatisfy { $0.code == .limitExceeded && $0.message.contains("maxFileBytes") })
        #expect(fileBytes.errors.contains { $0.location?.file == "items/a.json" })

        let total = try #require(await content.failure(records(limits: ContentLimits(maxTotalBytes: 50))))
        #expect(total.codes == [.limitExceeded])

        let files = try #require(await content.failure(records(limits: ContentLimits(maxFiles: 2))))
        #expect(files.codes == [.limitExceeded])

        let entries = try #require(await content.failure(records(limits: ContentLimits(maxEntries: 1))))
        #expect(entries.codes == [.limitExceeded])

        let depth = try #require(await content.failure(records(limits: ContentLimits(maxDepth: 3))))
        #expect(depth.codes == [.limitExceeded])
        #expect(depth.errors[0].location?.file == "items/b.json")
    }

    @Test("errors are collected across files and truncated at maxErrors")
    func aggregation() async throws {
        var files = ["schema.json": anySchema]
        for i in 0..<5 { files["items/\(i).json"] = "[\(i)]" }
        let content = try TempContent(files)
        let all = try #require(await content.failure(records()))
        #expect(all.errors.count == 5)
        #expect(!all.truncated)
        #expect(all.errors.map { $0.location?.file } == (0..<5).map { "items/\($0).json" })

        let capped = try #require(await content.failure(records(limits: ContentLimits(maxErrors: 2))))
        #expect(capped.errors.count == 2)
        #expect(capped.truncated)
        #expect(capped.description.contains("further errors omitted"))
    }

    @Test("unknownCollection: missing name or wrong mode")
    func unknownCollection() async throws {
        let content = try TempContent(["schema.json": anySchema, "items/a.json": "{}", "doc.json": "1"])
        let snapshot = try await content.load(ContentConfiguration(collections: [
            .records("items", sources: [.directory("items")], schema: "schema.json"),
            .document("doc", sources: [.file("doc.json")], schema: "schema.json"),
        ]))
        #expect(throws: ContentError.self) { try snapshot.records("nope") }
        let wrongMode = try #require(throws: ContentError.self) { try snapshot.records("doc") }
        #expect(wrongMode.code == .unknownCollection)
        let wrongMode2 = try #require(throws: ContentError.self) { try snapshot.document("items") }
        #expect(wrongMode2.code == .unknownCollection)
    }

    @Test("error codes are an open set with stable raw values")
    func codesAreOpenAndStable() throws {
        let published: [(ContentError.Code, String)] = [
            (.configuration, "configuration"), (.fileNotFound, "fileNotFound"), (.pathOutsideRoot, "pathOutsideRoot"),
            (.readFailed, "readFailed"), (.decode, "decode"), (.invalidSchema, "invalidSchema"),
            (.schemaViolation, "schemaViolation"), (.recordNotObject, "recordNotObject"),
            (.documentCardinality, "documentCardinality"), (.missingID, "missingID"), (.invalidID, "invalidID"),
            (.duplicateID, "duplicateID"), (.limitExceeded, "limitExceeded"), (.materialization, "materialization"),
            (.unknownCollection, "unknownCollection"), (.invalidPointer, "invalidPointer"), (.wrongKind, "wrongKind"),
            (.danglingReference, "danglingReference"), (.invalidReference, "invalidReference"),
            (.viewEvaluation, "viewEvaluation"), (.unknownView, "unknownView"), (.modelDecoding, "modelDecoding"),
        ]
        for (code, raw) in published {
            #expect(code.rawValue == raw)
            #expect(ContentError.Code(rawValue: raw) == code)
            #expect(code.description == raw)
        }
        #expect(Set(published.map(\.0)).count == published.count)

        let custom = ContentError.Code(rawValue: "hostSpecific")
        let error = ContentError(custom, "from a host format")
        #expect(error.code == custom && error.code != .decode)
        #expect(error.description == "hostSpecific: from a host format")

        let encoded = try JSONEncoder().encode([ContentError.Code.decode])
        #expect(String(decoding: encoded, as: UTF8.self) == #"["decode"]"#)
        #expect(try JSONDecoder().decode([ContentError.Code].self, from: encoded) == [.decode])
    }
}

#if !os(WASI)  // needs POSIX features WASI lacks
/// Binds a Unix domain socket at `path` and returns its descriptor.
func makeUnixSocket(at path: String) throws -> Int32 {
    #if canImport(Glibc)
    let fd = socket(AF_UNIX, Int32(SOCK_STREAM.rawValue), 0)
    #else
    let fd = socket(AF_UNIX, SOCK_STREAM, 0)
    #endif
    guard fd >= 0 else { throw POSIXError(.EIO) }
    var address = sockaddr_un()
    address.sun_family = sa_family_t(AF_UNIX)
    let bytes = Array(path.utf8)
    guard bytes.count < MemoryLayout.size(ofValue: address.sun_path) else { close(fd); throw POSIXError(.ENAMETOOLONG) }
    withUnsafeMutableBytes(of: &address.sun_path) { buffer in
        buffer.copyBytes(from: bytes)
        buffer[bytes.count] = 0
    }
    let result = withUnsafePointer(to: &address) {
        $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { bind(fd, $0, socklen_t(MemoryLayout<sockaddr_un>.size)) }
    }
    guard result == 0 else { close(fd); throw POSIXError(.EADDRINUSE) }
    return fd
}
#endif
