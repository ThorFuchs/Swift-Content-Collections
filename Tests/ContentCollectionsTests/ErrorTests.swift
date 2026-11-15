import ContentCollections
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

        try FileManager.default.createDirectory(at: content.url.appendingPathComponent("items"), withIntermediateDirectories: true)
        try FileManager.default.createSymbolicLink(at: content.url.appendingPathComponent("items/link.json"),
                                                   withDestinationURL: outside.url.appendingPathComponent("secret.json"))
        let viaGlob = try #require(await content.failure(records()))
        #expect(viaGlob.codes == [.pathOutsideRoot])
        let viaFile = try #require(await content.failure(records(sources: [.file("items/link.json")])))
        #expect(viaFile.codes == [.pathOutsideRoot])
    }

    @Test("readFailed: unreadable file")
    func readFailed() async throws {
        let content = try TempContent(["schema.json": objectSchema, "items/a.json": "{}"])
        let file = content.url.appendingPathComponent("items/a.json")
        try FileManager.default.setAttributes([.posixPermissions: 0o000], ofItemAtPath: file.path)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o644], ofItemAtPath: file.path) }
        let failure = try #require(await content.failure(records()))
        #expect(failure.codes == [.readFailed])
    }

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
}
