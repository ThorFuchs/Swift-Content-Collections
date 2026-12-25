import ContentCollections
import ContentSearch
import Foundation
import JSON
import SQLiteSwift
import SQLiteSwiftSearch
import Testing

/// Entries with the given data, and the IDs that each filter selects as a view.
private func load(_ items: String, views: [ContentFilter] = []) async throws -> ContentSnapshot {
    let schema = #"{"$schema":"https://json-schema.org/draft/2020-12/schema","type":"object"}"#
    let configuration = ContentConfiguration(
        collections: [.records("items", sources: [.file("items.json")], format: .json(layout: .array), schema: "schema.json", id: .field("/id"))],
        views: views.enumerated().map { ContentViewDefinition("v\($0.offset)", from: "items", filter: $0.element) })
    return try await ContentLoader(
        files: ContentMemoryFileTree(["items.json": Array(items.utf8), "schema.json": Array(schema.utf8)]),
        configuration: configuration).load()
}

private let title = [ContentSearch.Field.text("/title")]

@Suite struct ContentSearchTests {
    @Test("a filter selects in SQL what it selects in a view")
    func sameSelection() async throws {
        // Every kind of value at /v, in the spellings that JSON allows, and values one step deeper.
        let values = [
            "null", "true", "false", "0", "-0.0", "1", "1.0", "10e-1", "2", "1000", "1e3", "1.5", "0.1",
            "9007199254740993", "9007199254740993.0", "9007199254740992", "9223372036854775807", "9223372036854775808",
            "1.00000000000000000001", "-9223372036854775809", "\"1\"", "\"\"", "\"true\"", "\"null\"", "\"\\u00e9\"", "\"e\\u0301\"",
            "\"a'b\\\"c\\\\d\\n\"", "[]", "[1]", "[[1], \"x\"]", "{}", "{\"0\":1}", "{\"0\":{\"0\":1}}", "{\"a b/~\":1}", "{\"publish-date\":\"x\"}",
        ]
        let items = ["{\"id\":\"none\",\"title\":\"word\"}"] + values.enumerated().map {
            "{\"id\":\"i\($0.offset)\",\"title\":\"word\",\"v\":\($0.element)}"
        }
        let compared: [JSON] = [
            .null, .boolean(true), .boolean(false), .number(0), .number(1), .number(1000), .number(9007199254740993),
            .number(9223372036854775807), .number(try JSONNumber(parsing: "1.0")), .number(-9223372036854775807),
            .string("1"), .string(""), .string("true"), .string("null"), .string("\u{E9}"), .string("e\u{301}"), .string("a'b\"c\\d\n"),
        ]
        var filters: [ContentFilter] = [.exists("/v"), .missing("/v"), .all([]), .any([]), .exists("")]
        for missing in [ContentMissingPolicy.include, .exclude] {
            for value in compared {
                filters += [.equals("/v", value, ifMissing: missing), .notEquals("/v", value, ifMissing: missing),
                            .not(.equals("/v", value, ifMissing: missing))]
            }
            filters += [.oneOf("/v", compared, ifMissing: missing), .oneOf("/v", [], ifMissing: missing)]
        }
        filters.append(.all([.exists("/v"), .any([.equals("/v", .null, ifMissing: .exclude), .not(.oneOf("/v", compared, ifMissing: .include))])]))
        let snapshot = try await load("[\(items.joined(separator: ","))]", views: filters)
        let search = try await ContentSearch(try snapshot.records("items"), fields: title)
        for (number, filter) in filters.enumerated() {
            let expected = try snapshot.view("v\(number)").entries.compactMap(\.id)
            let found = try await search(SQLiteSearchRequest("word", limit: 1000), filter: filter).compactMap(\.item.id)
            #expect(found == expected, "\(filter)")
        }
        await search.close()
    }

    @Test("pointers reach members with any name and array positions", arguments: [
        (#"[{"id":"a","title":"word","v":[[1],"x"]}, {"id":"b","title":"word","v":{"0":{"0":1},"1":"y"}}, {"id":"c","title":"word","v":[]}]"#,
         [ContentFilter.equals("/v/0/0", 1, ifMissing: .include), .equals("/v/0/0", 1, ifMissing: .exclude),
          .notEquals("/v/1", "x", ifMissing: .exclude), .exists("/v/1"), .missing("/v/0/0")]),
        (#"[{"id":"a","title":"word","v":{"a b/~":1}}, {"id":"b","title":"word","v":{"publish-date":null,"01":1}}]"#,
         [.exists("/v/a b~1~0"), .missing("/v/publish-date"), .equals("/v/publish-date", .null, ifMissing: .exclude), .exists("/v/01")]),
    ])
    func pointers(items: String, filters: [ContentFilter]) async throws {
        let snapshot = try await load(items, views: filters)
        let search = try await ContentSearch(try snapshot.records("items"), fields: title)
        for (number, filter) in filters.enumerated() {
            let expected = try snapshot.view("v\(number)").entries.compactMap(\.id)
            let found = try await search("word", filter: filter).compactMap(\.item.id)
            #expect(found == expected, "\(filter)")
        }
        // A view refuses to look inside a scalar; here there is nothing.
        let inside = try await search("word", filter: .exists("/title/x"))
        #expect(inside.isEmpty)
        await search.close()
    }

    @Test("a comparison that SQLite could decide differently is refused", arguments: [
        ContentFilter.equals("/v", [1], ifMissing: .exclude), .equals("/v", .object(try! JSONObject()), ifMissing: .exclude),
        .equals("/v", .number(try! JSONNumber(parsing: "0.1")), ifMissing: .exclude),
        .equals("/v", .number(try! JSONNumber(parsing: "9223372036854775808")), ifMissing: .exclude),
        .equals("/v", .number(try! JSONNumber(parsing: "-9223372036854775808")), ifMissing: .exclude),
        .equals("/v", "a\0", ifMissing: .exclude), .exists("v"), .exists("/a\"b"), .exists("/a\\b"), .exists("/0/1/2/3"),
    ])
    func refused(filter: ContentFilter) throws {
        #expect(throws: SQLiteError.self) { _ = try SQLitePredicate(filter, column: "data").render() }
    }

    @Test("typing errors, spellings, weights and missing texts")
    func texts() async throws {
        let snapshot = try await load(#"""
            [{"id":"body","title":"Notes","tags":["Datenbank","Suche"]}, {"id":"title","title":"Datenbank"},
             {"id":"none","title":null}, {"id":"name","title":"Müller"}]
            """#)
        let search = try await ContentSearch(
            try snapshot.records("items"), fields: [.text("/title", weight: 5), .text("/tags"), .body], folding: .german)
        #expect(try await search("datenbnak").compactMap(\.item.id) == ["title", "body"])
        #expect(try await search("mueller").compactMap(\.item.id) == ["name"])
        await search.close()
        await #expect(throws: SQLiteError.self) { try await search("mueller") }
    }

    @Test("a field that is not text, and a text with NUL, stop the build and leave no file")
    func invalid() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("content-search-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false)
        defer { try? FileManager.default.removeItem(at: directory) }
        let number = try await load(#"[{"id":"a","title":1}]"#).records("items")
        await #expect { _ = try await ContentSearch(number, fields: title, in: directory) } throws: {
            ($0 as? ContentError)?.code == .wrongKind && ($0 as? ContentError)?.pointer == "/title"
        }
        let nul = try await load(#"[{"id":"a","title":"a\u0000b"}]"#).records("items")
        await #expect(throws: SQLiteError.self) { _ = try await ContentSearch(nul, fields: title, in: directory) }
        let text = try await load(#"[{"id":"a","title":"a"}]"#).records("items")
        await #expect(throws: SQLiteError.self) { _ = try await ContentSearch(text, fields: [], in: directory) }
        let search = try await ContentSearch(text, fields: title, in: directory)
        #expect(try FileManager.default.contentsOfDirectory(atPath: directory.path).isEmpty == false)
        await search.close()
        #expect(try FileManager.default.contentsOfDirectory(atPath: directory.path).isEmpty)
    }
}
