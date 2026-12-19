import ContentCollections
import JSON
import Testing

// The ID domain of SPEC §7 and §9.1, as one table: which authored JSON values become which ID text.
// IDs are compared as exact UTF-8 text after this projection, so every lookup, duplicate check,
// reference and binding agrees with the table.

private enum Outcome: Equatable {
    case id(String)
    case error(ContentError.Code)
}

private let idCases: [(json: String, outcome: Outcome)] = [
    (#"7"#, .id("7")),
    (#""7""#, .id("7")),                                        // collides with the integer 7
    (#""007""#, .id("007")),                                    // strings are never normalized
    (#"7.0"#, .id("7")),                                        // integral numbers project to canonical decimal text
    (#"7e0"#, .id("7")),
    (#"70e-1"#, .id("7")),
    (#"1e2"#, .id("100")),
    (#"-0"#, .id("0")),
    (#"-0.0"#, .id("0")),
    (#"9223372036854775807"#, .id("9223372036854775807")),     // Int64.max
    (#"9223372036854775807.0"#, .id("9223372036854775807")),
    (#"-9223372036854775808"#, .id("-9223372036854775808")),   // Int64.min
    (#"9223372036854775808"#, .error(.invalidID)),             // Int64.max + 1
    (#"-9223372036854775809"#, .error(.invalidID)),            // Int64.min - 1
    (#"7.5"#, .error(.invalidID)),
    (#"1e400"#, .error(.invalidID)),
    (#""""#, .error(.invalidID)),
    (#"" ""#, .id(" ")),                                        // non-empty; nothing is trimmed
    (#""\u0000""#, .id("\u{0000}")),
    (#""\u00e9""#, .id("\u{00E9}")),
    (#""e\u0301""#, .id("e\u{0301}")),                          // byte-distinct from the line above
    (#"null"#, .error(.missingID)),
    (#"true"#, .error(.invalidID)),
    (#"[]"#, .error(.invalidID)),
    (#"[7]"#, .error(.invalidID)),
    (#"{}"#, .error(.invalidID)),
]

private func items(_ schema: String = "schema.json") -> ContentConfiguration {
    ContentConfiguration(collections: [
        .records("items", sources: [.directory("items")], schema: schema, id: .field("/id")),
    ])
}

@Suite("ID domain")
struct IDDomainTests {
    @Test("authored ID values project to exact text or fail with missingID or invalidID at the ID pointer")
    func domainTable() async throws {
        for (json, expected) in idCases {
            let content = try TempContent(["schema.json": objectSchema, "items/a.json": #"{"id":\#(json)}"#])
            let outcome: Outcome
            do {
                outcome = .id(try #require(try await content.load(items()).records("items").first?.id))
            } catch let failure as ContentLoadFailure {
                #expect(failure.errors.count == 1, "\(json)")
                let error = try #require(failure.errors.first)
                #expect(error.collection == "items", "\(json)")
                #expect(error.location?.file == "items/a.json", "\(json)")
                #expect(error.location?.line == 1, "\(json)")
                #expect(error.pointer == "/id", "\(json)")
                outcome = .error(error.code)
            }
            #expect(outcome == expected, "\(json)")
        }
        let missing = try TempContent(["schema.json": objectSchema, "items/a.json": #"{"other":7}"#])
        let failure = try #require(await missing.failure(items()))
        #expect(failure.codes == [.missingID])
        #expect(failure.errors.first?.pointer == "/id")
    }

    @Test("the ID is checked before the schema: an accepted ID can still violate it, a rejected one hides it")
    func idBeforeSchema() async throws {
        let stringID = #"{"$schema":"https://json-schema.org/draft/2020-12/schema","type":"object","properties":{"id":{"type":"string"}}}"#
        for (json, codes) in [("7", [ContentError.Code.schemaViolation]), ("7.5", [.invalidID]), ("null", [.missingID]), ("true", [.invalidID])] {
            let content = try TempContent(["string-id.json": stringID, "items/a.json": #"{"id":\#(json)}"#])
            let failure = try #require(await content.failure(items("string-id.json")))
            #expect(failure.codes == codes, "\(json)")
            #expect(failure.errors.map(\.pointer) == ["/id"], "\(json)")
        }
    }

    @Test("equal projections are duplicate IDs naming the first location; distinct text is not")
    func duplicates() async throws {
        let collisions = [("7", "7.0"), ("7e0", "70e-1"), ("-0", "0"), ("9223372036854775807", "9223372036854775807.0"), ("100", #""100""#)]
        for (first, second) in collisions {
            let content = try TempContent(["schema.json": objectSchema, "items/a.json": #"{"id":\#(first)}"#, "items/b.json": #"{"id":\#(second)}"#])
            let failure = try #require(await content.failure(items()))
            #expect(failure.codes == [.duplicateID], "\(first) \(second)")
            #expect(failure.errors.first?.location?.file == "items/b.json")
            #expect(failure.errors.first?.message.contains("items/a.json") == true)
        }
        for (first, second) in [(#""7""#, #""007""#), (#""a""#, #""a ""#), (#""A""#, #""a""#), ("7", "-7")] {
            let content = try TempContent(["schema.json": objectSchema, "items/a.json": #"{"id":\#(first)}"#, "items/b.json": #"{"id":\#(second)}"#])
            #expect(try await content.load(items()).records("items").count == 2, "\(first) \(second)")
        }
    }

    @Test("lookups take the projected text only; there is no numeric or normalized lookup")
    func lookup() async throws {
        let content = try TempContent(["schema.json": objectSchema, "items/a.json": #"{"id":7.0}"#, "items/b.json": #"{"id":"007"}"#])
        let snapshot = try await content.load(items())
        let records = try snapshot.records("items")
        #expect(records[id: "7"]?.location.file == "items/a.json")
        #expect(try records[id: "7"]?.value(at: "/id") == .value(try JSON.parse("7.0")))   // the data keeps its spelling
        #expect(records[id: "7.0"] == nil)
        #expect(records[id: "07"] == nil)
        #expect(try snapshot.entry("items", id: "007")?.location.file == "items/b.json")
        #expect(try snapshot.entry("items", id: "7 ") == nil)

        // There is no ID length limit of its own; only the file and string limits apply.
        let long = String(repeating: "x", count: 5_000)
        let longContent = try TempContent(["schema.json": objectSchema, "items/a.json": #"{"id":"\#(long)"}"#])
        #expect(try await longContent.load(items()).records("items")[id: long] != nil)
    }
}

// Targets for references: the authored spellings 7.0, "007" and Int64.max.
private let targetFiles = [
    "schema.json": objectSchema,
    "items.json": #"[{"id":7.0,"n":"seven"},{"id":"007","n":"padded"},{"id":9223372036854775807,"n":"max"}]"#,
]

private func referencing(_ materializations: [ContentMaterializationDefinition] = []) -> ContentConfiguration {
    ContentConfiguration(collections: [
        .records("items", sources: [.file("items.json")], format: .json(layout: .array), schema: "schema.json", id: .field("/id")),
        .records("posts", sources: [.file("posts.json")], format: .json(layout: .array), schema: "schema.json", id: .field("/p"),
                 references: [ContentReference("/ref", to: "items"), ContentReference("/refs/*", to: "items")]),
    ], materializations: materializations)
}

@Suite("ID domain in references")
struct ReferenceIDDomainTests {
    @Test("references use the same projection: 7, \"7\", 7.0 and 70e-1 resolve to the entry authored as 7.0")
    func resolving() async throws {
        let posts = #"[{"p":"a","ref":7},{"p":"b","ref":"7"},{"p":"c","ref":70e-1},{"p":"d","ref":"007"},"#
            + #"{"p":"e","ref":9223372036854775807.0},{"p":"f"},{"p":"g","refs":[7,"7","007"]}]"#
        let content = try TempContent(targetFiles.merging(["posts.json": posts]) { $1 })
        let snapshot = try await content.load(referencing())
        let resolved = try snapshot.records("posts").map { try snapshot.resolve($0, at: "/ref").flatMap { try $0.value(at: "/n") } }
        #expect(resolved == [.value("seven"), .value("seven"), .value("seven"), .value("padded"), .value("max"), nil, nil])
        let g = try #require(try snapshot.entry("posts", id: "g"))
        #expect(try snapshot.resolveAll(g, at: "/refs/*").map { try $0.value(at: "/n") } == [.value("seven"), .value("seven"), .value("padded")])
    }

    @Test("values outside the domain are invalidReference, unknown IDs are danglingReference, each with its pointer")
    func rejecting() async throws {
        let posts = #"[{"p":"a","ref":7.5},{"p":"b","ref":""},{"p":"c","ref":true},{"p":"d","ref":null},"#
            + #"{"p":"e","ref":9223372036854775808},{"p":"f","ref":[7]},{"p":"g","ref":"07"},{"p":"h","ref":"7.0"},"#
            + #"{"p":"i","refs":[7,"x",{}]}]"#
        let content = try TempContent(targetFiles.merging(["posts.json": posts]) { $1 })
        let failure = try #require(await content.failure(referencing()))
        #expect(failure.errors.map { "\($0.code) \($0.location?.index ?? -1) \($0.pointer ?? "")" } == [
            "invalidReference 0 /ref", "invalidReference 1 /ref", "invalidReference 2 /ref", "invalidReference 3 /ref",
            "invalidReference 4 /ref", "invalidReference 5 /ref", "danglingReference 6 /ref", "danglingReference 7 /ref",
            "danglingReference 8 /refs/1", "invalidReference 8 /refs/2",
        ])
        #expect(failure.errors.allSatisfy { $0.collection == "posts" && $0.location?.file == "posts.json" })
        #expect(failure.errors[6].message == "no entry with ID '07' in collection 'items'")
    }

    @Test("a prepared record binds the same target and keeps the source ID for lookup")
    func preparedRecord() async throws {
        let posts = #"[{"p":"a","ref":70e-1},{"p":"b","ref":"007"}]"#
        let content = try TempContent(targetFiles.merging(["posts.json": posts]) { $1 })
        let prepared = ContentMaterializationDefinition("prepared", from: "posts", transform: "{p: .p, item: $item}", schema: "schema.json",
                                                        bindings: [.reference("item", at: "/ref")], executionLimits: .init())
        let snapshot = try await content.load(referencing([prepared]))
        #expect(try snapshot.records("prepared").map(\.id) == ["a", "b"])
        let a = try #require(try snapshot.entry("prepared", id: "a"))
        #expect(try a.value(at: "/item") == .value(try json(#"{"id":7.0,"n":"seven"}"#)))
        #expect(try snapshot.entry("prepared", id: "b")?.value(at: "/item/n") == .value("padded"))
    }
}
