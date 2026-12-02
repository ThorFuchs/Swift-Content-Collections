import ContentCollections
import Foundation
import Testing

private struct AuditFormat: ContentFormat {
    let identity: String
    func decode(_ bytes: [UInt8], context: ContentFormatContext) throws -> [ContentDecodedItem] {
        try JSONContentFormat().decode(bytes, context: context)
    }
}

@Suite("CC05.4 generation identity audit")
struct GenerationIdentityAuditTests {
    private let files = ["schema.json": objectSchema, "input.json": #"{"a":1,"b":1}"#]

    private func configuration(format: any ContentFormat = JSONContentFormat(),
                               views: [ContentViewDefinition] = [], limits: ContentLimits = .default) -> ContentConfiguration {
        .init(collections: [.records("items", sources: [.file("input.json")], format: format, schema: "schema.json")],
              views: views, limits: limits)
    }

    @Test("identical inputs and explicit defaults are stable across content roots")
    func stableAcrossRoots() async throws {
        let a = try TempContent(files), b = try TempContent(files)
        let first = try await a.load(configuration())
        let repeated = try await a.load(configuration(limits: ContentLimits()))
        let moved = try await b.load(configuration())
        #expect(first.generation == repeated.generation)
        #expect(first.generation == moved.generation)
    }

    @Test("input bytes, schema bytes and format identity affect generations")
    func inputSensitivity() async throws {
        let content = try TempContent(files)
        let initial = try await content.load(configuration())
        let changedFormat = try await content.load(configuration(format: AuditFormat(identity: "audit-format-v2")))
        #expect(initial.generation != changedFormat.generation)
        try content.write("input.json", #"{"a":1,"b":1} "#)
        let changedInput = try await content.load(configuration())
        #expect(initial.generation != changedInput.generation)
        try content.write("input.json", #"{"a":1,"b":1}"#)
        try content.write("schema.json", objectSchema + " ")
        let changedSchema = try await content.load(configuration())
        #expect(initial.generation != changedSchema.generation)
    }

    @Test("nondefault bounded view policy affects generation while old snapshot remains unchanged")
    func policiesAndSnapshots() async throws {
        let content = try TempContent(files)
        let store = ContentStore(root: content.url, configuration: configuration())
        let original = try await store.reload()
        let originalID = original.generation
        try content.write("input.json", #"{"a":2,"b":1}"#)
        let newer = try await store.reload()
        #expect(original.generation == originalID)
        #expect(newer.generation != originalID)
        var limits = ContentLimits.default
        limits.maxViewWork -= 1
        let changedPolicy = try await content.load(configuration(limits: limits))
        #expect(newer.generation != changedPolicy.generation)
    }

    @Test("Swift and manifest configuration with explicit defaults have equivalent generations")
    func manifestEquivalence() async throws {
        let content = try TempContent(files)
        let manifest = #"{"version":1,"collections":{"items":{"mode":"records","sources":[{"file":"input.json","optional":false}],"format":"json","schema":"schema.json"}}}"#
        let authored = try ContentConfiguration(manifest: Array(manifest.utf8))
        let swift = try await content.load(configuration())
        let decoded = try await content.load(authored)
        #expect(swift.generation == decoded.generation)
    }

    @Test("byte-distinct Unicode pointers retain their identity and select different fields")
    func unicodePointers() async throws {
        let content = try TempContent(["schema.json": objectSchema, "input.json": #"{"\u00e9":1,"e\u0301":2}"#])
        let composed = ContentViewDefinition("selection", from: "items", filter: .equals("/\u{00e9}", 1, ifMissing: .exclude))
        let decomposed = ContentViewDefinition("selection", from: "items", filter: .equals("/e\u{0301}", 1, ifMissing: .exclude))
        let a = try await content.load(configuration(views: [composed]))
        let b = try await content.load(configuration(views: [decomposed]))
        #expect(try a.view("selection").entries.count == 1)
        #expect(try b.view("selection").entries.count == 0)
        #expect(a.generation != b.generation)
    }

    @Test("ordered view declarations and optional filters enter identity")
    func viewOrderAndOptionalFilter() async throws {
        let content = try TempContent(files)
        let first = ContentViewDefinition("first", from: "items")
        let second = ContentViewDefinition("second", from: "items")
        let ordered = try await content.load(configuration(views: [first, second]))
        let reversed = try await content.load(configuration(views: [second, first]))
        #expect(ordered.viewNames == ["first", "second"])
        #expect(reversed.viewNames == ["second", "first"])
        #expect(ordered.generation != reversed.generation)
        let absent = try await content.load(configuration(views: [first]))
        let empty = try await content.load(configuration(views: [.init("first", from: "items", filter: .all([]))]))
        #expect(absent.generation != empty.generation)
    }

    @Test("inline and file inputs with identical bytes retain source ownership")
    func sourceKinds() async throws {
        let content = try TempContent(files)
        let file = try await content.load(configuration())
        let inline = ContentConfiguration(collections: [
            .records("items", sources: [.inline(name: "input.json", bytes: Array(#"{"a":1,"b":1}"#.utf8))], schema: "schema.json")
        ])
        let prepared = try await content.load(inline)
        #expect(try file.records("items")[0].data == prepared.records("items")[0].data)
        #expect(file.generation != prepared.generation)
    }

    @Test("each participating core limit independently affects generation")
    func coreLimitSensitivity() async throws {
        let content = try TempContent(files)
        let original = try await content.load(configuration())
        let policies: [WritableKeyPath<ContentLimits, Int>] = [
            \.maxFileBytes, \.maxTotalBytes, \.maxFiles, \.maxEntries, \.maxDepth,
            \.maxVisitedEntries, \.maxVisitedDirectories, \.maxTraversalDepth, \.maxGlobMatchWork,
            \.maxReferenceWork, \.maxReferenceOccurrences, \.maxViewWork, \.maxGroupMemberships,
        ]
        for policy in policies {
            var limits = ContentLimits.default
            limits[keyPath: policy] -= 1
            let changed = try await content.load(configuration(limits: limits))
            #expect(changed.generation != original.generation)
        }
    }

    @Test("collection name, mode, schema path, ID and defaults affect generation")
    func collectionSensitivity() async throws {
        let content = try TempContent(files.merging(["other-schema.json": objectSchema]) { first, _ in first })
        let baseline = try await content.load(configuration())
        let alternatives: [ContentCollectionDefinition] = [
            .records("other", sources: [.file("input.json")], schema: "schema.json"),
            .document("items", sources: [.file("input.json")], schema: "schema.json"),
            .records("items", sources: [.file("input.json")], schema: "other-schema.json"),
            .records("items", sources: [.file("input.json")], schema: "schema.json", id: .field("/a")),
            .records("items", sources: [.file("input.json")], schema: "schema.json", defaults: object(["new": true])),
        ]
        for definition in alternatives {
            let changed = try await content.load(.init(collections: [definition]))
            #expect(changed.generation != baseline.generation)
        }
    }

    @Test("distinct view filters with delimiter-bearing pointers must not share a generation")
    func delimiterCollision() async throws {
        let content = try TempContent(files)
        let twoChecks = ContentViewDefinition("selection", from: "items", filter: .all([.exists("/a"), .exists("/b")]))
        let oneCheck = ContentViewDefinition("selection", from: "items", filter: .all([.exists("/a), exists(/b")]))
        let first = try await content.load(configuration(views: [twoChecks]))
        let second = try await content.load(configuration(views: [oneCheck]))
        #expect(try first.view("selection").entries.count == 1)
        #expect(try second.view("selection").entries.count == 0)
        #expect(first.generation != second.generation)
    }

    @Test("distinct sort lists with delimiter-bearing pointers must not share a generation")
    func sortDelimiterCollision() async throws {
        let content = try TempContent([
            "schema.json": objectSchema,
            "input.json": #"[{"a":2,"b":1,"a ascending missing=last, ":{"b":0}},{"a":1,"b":1,"a ascending missing=last, ":{"b":1}}]"#,
        ])
        let definition = ContentCollectionDefinition.records("items", sources: [.file("input.json")],
                                                              format: .json(layout: .array), schema: "schema.json")
        let twoKeys = ContentViewDefinition("selection", from: "items", sort: [.ascending("/a"), .ascending("/b")])
        let oneKey = ContentViewDefinition("selection", from: "items", sort: [.ascending("/a ascending missing=last, /b")])
        let first = try await content.load(.init(collections: [definition], views: [twoKeys]))
        let second = try await content.load(.init(collections: [definition], views: [oneKey]))
        #expect(try first.view("selection").entries[0].value(at: "/a") == .value(1))
        #expect(try second.view("selection").entries[0].value(at: "/a") == .value(2))
        #expect(first.generation != second.generation)
    }
}
