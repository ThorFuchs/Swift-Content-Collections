@testable import ContentCollections
import Foundation
import JSON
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
        // Independently framed v2 oracle for this fixture; the legacy value is tested separately below.
        #expect(first.generation.hex == "f888977a19cba7c41c4b17f6b7e416405f1a16a65129566cb93fe6721a55d84c")
        #expect(first.generation == repeated.generation)
        #expect(first.generation == moved.generation)
    }

    @Test("the sealed legacy fixture remains verifiable without relabeling it as v2")
    func legacyGolden() throws {
        var bytes = Data()
        func append(_ tag: String, _ payload: String) {
            let content = Array(payload.utf8)
            bytes.append(contentsOf: "\(tag)\u{0}\(content.count)\u{0}".utf8)
            bytes.append(contentsOf: content)
        }
        append("configuration", "limits 8388608 268435456 50000 200000 128\ncollection items records format=json-v1/perFile schema=schema.json id=none\n  source file(input.json)")
        append("file\u{0}items\u{0}schema.json", objectSchema)
        append("file\u{0}items\u{0}input.json", #"{"a":1,"b":1}"#)
        let legacy = try JSONSHA256.digest(Array(bytes)).hexadecimal
        #expect(legacy == "efb1b40767041e0530697af08a933f6950d250f724c7861cf758f2543a650390")
        #expect(legacy != "f888977a19cba7c41c4b17f6b7e416405f1a16a65129566cb93fe6721a55d84c")
    }

    @Test("the historical Blog generation remains a verifiable legacy witness")
    func legacyBlogGolden() throws {
        let revision = "27d942c8b0a62d192f616e5bf3578f4b6a89e180"
        let markdown = "markdown-v1/yaml-v1/ext=31/opt=0/require=false/gfm=\(revision)"
        let legacy = """
        limits 8388608 268435456 50000 200000 128
        collection site document format=toml-v1/perFile schema=schemas/site.schema.json id=none
          source file(site.toml)
        collection posts records format=\(markdown) schema=schemas/post.schema.json id=fileStem
          source directory(posts, *.md)
          defaults {"draft":false,"tags":[]}
          reference /author -> authors
          reference /tags/* -> tags
        collection authors records format=yaml-v1/perFile schema=schemas/author.schema.json id=field(/slug)
          source directory(authors, *.yaml)
        collection tags records format=json-v1/array schema=schemas/tag.schema.json id=field(/slug)
          source file(tags/tags.json)
        view recentPosts from=posts filter=equals(/draft, false, exclude) sort=[/date descending missing=last] offset=0 limit=5 groupBy=- groupOrder=firstAppearance
        view postsByTag from=posts filter=equals(/draft, false, exclude) sort=[/date descending missing=last] offset=0 limit=- groupBy=/tags/* groupOrder=key
        """
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("Examples/Blog/content", isDirectory: true)
        let digest = GenerationDigest()
        func append(_ tag: String, _ bytes: Data) {
            digest.update(Array("\(tag)\u{0}\(bytes.count)\u{0}".utf8))
            digest.update(Array(bytes))
        }
        append("configuration", Data(legacy.utf8))
        let paths: [(String, [String])] = [
            ("site", ["schemas/site.schema.json", "site.toml"]),
            ("posts", ["schemas/post.schema.json", "posts/hello.md", "posts/release.md", "posts/views.md"]),
            ("authors", ["schemas/author.schema.json", "authors/ada.yaml", "authors/grace.yaml"]),
            ("tags", ["schemas/tag.schema.json", "tags/tags.json"]),
        ]
        for (collection, names) in paths {
            for name in names { append("file\u{0}\(collection)\u{0}\(name)", try Data(contentsOf: root.appendingPathComponent(name))) }
        }
        let result = try digest.finalize()
        #expect(result == "60a015dfd2714b0892167025cad59e39ce00b0686832db205175ede872c31296")
    }

    @Test("a constructed integer default has the same identity as its parsed spelling")
    func constructedIntegerDefaults() async throws {
        let content = try TempContent(files)
        func generation(_ number: JSONNumber) async throws -> String {
            let defaults = JSON.object(try JSONObject(members: [JSONMember("n", value: .number(number))]))
            let configuration = ContentConfiguration(collections: [
                .records("items", sources: [.file("input.json")], schema: "schema.json", defaults: defaults)])
            return try await content.load(configuration).generation.hex
        }
        // Swift-JSON 2 writes a constructed 40 as `40`, like the parsed token; Swift-JSON 1.x
        // wrote `4e1`, so this identity changed with ADR 0024 (no released version carried it).
        let constructed = try await generation(JSONNumber(integer: 40))
        #expect(constructed == (try await generation(JSONNumber(parsing: "40"))))
        #expect(constructed == "032f9e9682f1d7e8189a3176d396c2a867890cbeee39ca80d68491ef341dfc99")
        // A parsed spelling is kept as written, so `4e1` stays a different configuration.
        #expect(constructed != (try await generation(JSONNumber(parsing: "4e1"))))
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

    @Test("source options and declared ordering affect generation")
    func sourceOrder() async throws {
        let content = try TempContent(["schema.json": objectSchema, "a.json": #"{"n":1}"#, "b.json": #"{"n":2}"#])
        func config(_ sources: [ContentSource]) -> ContentConfiguration {
            .init(collections: [.records("items", sources: sources, schema: "schema.json")])
        }
        let required = try await content.load(config([.file("a.json")]))
        let optional = try await content.load(config([.file("a.json", optional: true)]))
        #expect(required.generation != optional.generation)
        let ordered = try await content.load(config([.file("a.json"), .file("b.json")]))
        let reversed = try await content.load(config([.file("b.json"), .file("a.json")]))
        #expect(try ordered.records("items")[0].value(at: "/n") == .value(1))
        #expect(try reversed.records("items")[0].value(at: "/n") == .value(2))
        #expect(ordered.generation != reversed.generation)
    }

    @Test("view filter, sort, slicing and grouping policies independently affect generation")
    func viewSensitivity() async throws {
        let content = try TempContent(files)
        let plain = try await content.load(configuration(views: [.init("selection", from: "items")]))
        let variants: [ContentViewDefinition] = [
            .init("selection", from: "items", filter: .exists("/a")),
            .init("selection", from: "items", sort: [.descending("/a")]),
            .init("selection", from: "items", offset: 1),
            .init("selection", from: "items", limit: 0),
            .init("selection", from: "items", groupBy: "/a"),
        ]
        for variant in variants {
            let changed = try await content.load(configuration(views: [variant]))
            #expect(changed.generation != plain.generation)
        }
        let first = try await content.load(configuration(views: [.init("selection", from: "items", groupBy: "/a")]))
        let key = try await content.load(configuration(views: [.init("selection", from: "items", groupBy: "/a", groupOrder: .key)]))
        #expect(first.generation != key.generation)
    }

    @Test("reference authority, nullability and declaration order affect generation")
    func referenceSensitivity() async throws {
        let content = try TempContent(["schema.json": objectSchema, "author.json": #"{"id":"a"}"#,
                                       "post.json": #"{"owner":"a","editor":"a"}"#])
        func config(_ refs: ContentReferences) -> ContentConfiguration {
            .init(collections: [
                .records("authors", sources: [.file("author.json")], schema: "schema.json", id: .field("/id")),
                .records("editors", sources: [.file("author.json")], schema: "schema.json", id: .field("/id")),
                .records("posts", sources: [.file("post.json")], schema: "schema.json", references: refs),
            ])
        }
        let base = try await content.load(config([.init("/owner", to: "authors"), .init("/editor", to: "editors")]))
        let variants: [ContentReferences] = [
            [.init("/owner", to: "editors"), .init("/editor", to: "editors")],
            [.init("/owner", to: "authors", nullable: true), .init("/editor", to: "editors")],
            [.init("/editor", to: "editors"), .init("/owner", to: "authors")],
        ]
        for variant in variants {
            let changed = try await content.load(config(variant))
            #expect(changed.generation != base.generation)
        }
    }

    @Test("each active materialization and binding ceiling affects generation")
    func materializationPolicySensitivity() async throws {
        let content = try TempContent(["schema.json": objectSchema, "author.json": #"{"id":"a"}"#,
                                       "post.json": #"{"owner":"a"}"#])
        let base: [ContentCollectionDefinition] = [
            .records("authors", sources: [.file("author.json")], schema: "schema.json", id: .field("/id")),
            .records("posts", sources: [.file("post.json")], schema: "schema.json", references: ["/owner": "authors"]),
        ]
        let definition = ContentMaterializationDefinition("prepared", from: "posts", transform: ".", schema: "schema.json",
                                                          bindings: [.reference("author", at: "/owner")], executionLimits: .init())
        func config(_ limits: ContentMaterializationLimits) -> ContentConfiguration {
            .init(collections: base, materializations: [definition], materializationLimits: limits)
        }
        let original = try await content.load(config(.init()))
        let limits: [ContentMaterializationLimits] = [
            .init(maxDefinitions: 63), .init(maxSourceBytes: (1 << 20) - 1),
            .init(maxInputRecords: 199_999), .init(maxOutputRecords: 199_999),
            .init(maxWorkUnits: 255_999_999), .init(maxRetainedOutputBytes: (256 << 20) - 1),
            .init(maxBindingsPerDefinition: 63), .init(maxBindingDeclarationBytes: (1 << 20) - 1),
            .init(maxReferenceItemsPerEntry: 9_999), .init(maxReferenceItems: 999_999),
        ]
        for policy in limits {
            let changed = try await content.load(config(policy))
            #expect(changed.generation != original.generation)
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

    @Test("distinct reference declarations with embedded line breaks must not share a generation")
    func referenceDelimiterCollision() async throws {
        let content = try TempContent(["schema.json": objectSchema, "author.json": #"{"id":"a"}"#,
                                       "post.json": #"{"a":"a","b":"a"}"#])
        func configuration(_ references: ContentReferences) -> ContentConfiguration {
            .init(collections: [
                .records("authors", sources: [.file("author.json")], schema: "schema.json", id: .field("/id")),
                .records("posts", sources: [.file("post.json")], schema: "schema.json", references: references),
            ])
        }
        let first = try await content.load(configuration([.init("/a", to: "authors"), .init("/b", to: "authors")]))
        let second = try await content.load(configuration([.init("/a -> authors\n  reference /b", to: "authors")]))
        let firstPost = try first.records("posts")[0], secondPost = try second.records("posts")[0]
        #expect(try first.resolve(firstPost, at: "/a")?.id == "a")
        #expect(throws: ContentError.self) { try second.resolve(secondPost, at: "/a") }
        #expect(first.generation != second.generation)
    }

    @Test("distinct deeply nested filter values must not collapse after writer failure")
    func nestedValueFallbackCollision() async throws {
        func nested(_ leaf: JSON) -> JSON {
            var value = leaf
            for _ in 0..<129 { value = .array([value]) }
            return value
        }
        let content = try TempContent(files)
        let first = try await content.load(configuration(views: [.init("selection", from: "items", filter: .equals("/a", nested(1), ifMissing: .exclude))]))
        let second = try await content.load(configuration(views: [.init("selection", from: "items", filter: .equals("/a", nested(2), ifMissing: .exclude))]))
        #expect(try first.view("selection").entries.isEmpty)
        #expect(try second.view("selection").entries.isEmpty)
        #expect(first.generation != second.generation)
    }

    @Test("all filter cases and nested tree boundaries have distinct identities")
    func filterCases() async throws {
        let content = try TempContent(files)
        let filters: [ContentFilter] = [
            .equals("/a", 1, ifMissing: .exclude), .notEquals("/a", 1, ifMissing: .exclude),
            .oneOf("/a", [1, 2], ifMissing: .exclude), .oneOf("/a", [1], ifMissing: .exclude),
            .exists("/a"), .missing("/a"), .all([]), .any([]),
            .all([.exists("/a"), .missing("/b")]), .any([.exists("/a"), .missing("/b")]),
            .not(.exists("/a")), .not(.not(.exists("/a"))),
        ]
        var generations: Set<String> = []
        for filter in filters {
            let snapshot = try await content.load(configuration(views: [.init("selection", from: "items", filter: filter)]))
            #expect(generations.insert(snapshot.generation.hex).inserted)
        }
    }

    @Test("JSON value spelling, key order and Unicode remain exact in configuration identity")
    func exactJSONValues() async throws {
        let content = try TempContent(files)
        let values = [try JSON.parse("0.10"), try JSON.parse("0.1"),
                      try JSON.parse(#"{"é":1,"e\u0301":2}"#), try JSON.parse(#"{"e\u0301":2,"é":1}"#)]
        var generations: Set<String> = []
        for value in values {
            let filter = ContentFilter.equals("/a", value, ifMissing: .exclude)
            let snapshot = try await content.load(configuration(views: [.init("selection", from: "items", filter: filter)]))
            #expect(generations.insert(snapshot.generation.hex).inserted)
        }
    }

    @Test("writer exhaustion fails the load rather than collapsing identities")
    func serializationFailure() async throws {
        var value: JSON = 1
        for _ in 0..<257 { value = .array([value]) }
        let content = try TempContent(files)
        let config = configuration(views: [.init("selection", from: "items", filter: .equals("/a", value, ifMissing: .exclude))])
        let failure = try #require(await content.failure(config))
        #expect(failure.codes.contains(.limitExceeded))
        #expect(failure.description.contains("configuration identity"))
    }

    @Test("configuration framing enforces its checked aggregate work ceiling")
    func configurationWorkLimit() throws {
        var encoder = ConfigurationIdentityEncoder(hasher: GenerationDigest(), maximumWork: 32)
        let error = try #require(throws: ContentError.self) { try encoder.encode(configuration()) }
        #expect(error.code == .limitExceeded)
        #expect(error.message.contains("identity"))
    }

    @Test("diagnostic error limit does not affect a successful generation")
    func diagnosticLimitExcluded() async throws {
        let content = try TempContent(files)
        let original = try await content.load(configuration())
        var limits = ContentLimits.default
        limits.maxErrors = 1
        let changed = try await content.load(configuration(limits: limits))
        #expect(original.generation == changed.generation)
    }

    @Test("inline names with embedded delimiters retain exact source identity")
    func inlineNameDelimiters() async throws {
        let content = try TempContent(["schema.json": objectSchema])
        func config(_ name: String) -> ContentConfiguration {
            .init(collections: [.records("items", sources: [.inline(name: name, bytes: Array(#"{"a":1}"#.utf8))], schema: "schema.json")])
        }
        let a = try await content.load(config("a\u{0}1\u{0}b"))
        let b = try await content.load(config("a\u{0}1\u{0}c"))
        #expect(a.generation != b.generation)
    }
}
