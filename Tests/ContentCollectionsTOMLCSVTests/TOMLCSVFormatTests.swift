import ContentCollections
import ContentCollectionsCSV
import ContentCollectionsTOML
import Foundation
import JSON
import Testing

final class Content {
    let url = FileManager.default.temporaryDirectory.appendingPathComponent("scc-tomlcsv-\(UUID().uuidString)")
    init(_ files: [String: String]) throws {
        for (path, text) in files {
            let file = url.appendingPathComponent(path)
            try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data(text.utf8).write(to: file)
        }
    }
    deinit { try? FileManager.default.removeItem(at: url) }
    func load(_ configuration: ContentConfiguration) async throws -> ContentSnapshot {
        try await ContentLoader(root: url, configuration: configuration).load()
    }
    func failure(_ configuration: ContentConfiguration) async throws -> ContentLoadFailure {
        do { _ = try await load(configuration) } catch let failure as ContentLoadFailure { return failure }
        Issue.record("expected the load to fail")
        throw CancellationError()
    }
}

let anySchema = #"{"$schema":"https://json-schema.org/draft/2020-12/schema"}"#
let productSchema = #"""
{
  "$schema": "https://json-schema.org/draft/2020-12/schema",
  "type": "object",
  "required": ["sku", "name", "price"],
  "properties": {
    "sku": { "type": "string" },
    "name": { "type": "string" },
    "price": { "type": "number" },
    "stock": { "type": "integer" },
    "active": { "type": "boolean" },
    "code": { "type": ["string", "integer"] }
  },
  "additionalProperties": false
}
"""#

func catalog(_ format: CSVContentFormat) -> ContentConfiguration {
    ContentConfiguration(collections: [
        .records("products", sources: [.file("products.csv")], format: format, schema: "product.schema.json", id: .field("/sku")),
    ])
}

@Suite("CSV format")
struct CSVFormatTests {
    let csv = "sku,name,price,stock,active,code\r\nA-1,\"Widget, large\",19.90,3,true,007\r\nB-2,Gadget,5,,false,\r\n"

    @Test("schema typing converts by column type, keeps exact numbers, leaves ambiguous columns as strings")
    func typing() async throws {
        let content = try Content(["product.schema.json": productSchema, "products.csv": csv])
        let products = try await content.load(catalog(.csv(typing: .schema))).records("products")
        #expect(products.map(\.id) == ["A-1", "B-2"])
        let a = products[0]
        #expect(try a.value(at: "/name") == .value("Widget, large"))
        guard case .value(.number(let price)) = try a.value(at: "/price") else { Issue.record("number"); return }
        #expect(price.originalLexeme == "19.90")
        #expect(try a.value(at: "/stock") == .value(3))
        #expect(try a.value(at: "/active") == .value(true))
        #expect(try a.value(at: "/code") == .value("007"))           // ["string","integer"] is ambiguous: stays a string
        #expect(try products[1].value(at: "/stock") == .absent)       // empty cell, emptyCell: missing
        #expect(products[1].location == ContentLocation(file: "products.csv", line: 3, index: 1))
    }

    @Test("without typing every cell is a string, so a numeric schema rejects it")
    func strings() async throws {
        let content = try Content(["product.schema.json": productSchema, "products.csv": csv])
        let failure = try await content.failure(catalog(.csv()))
        #expect(failure.errors.allSatisfy { $0.code == .schemaViolation })
        #expect(failure.errors.contains { $0.pointer == "/price" && $0.location?.line == 2 })
    }

    @Test("emptyCell null and emptyString")
    func emptyCells() async throws {
        let content = try Content(["schema.json": anySchema, "t.csv": "a,b\n1,\n"])
        func value(_ policy: CSVContentFormat.EmptyCell) async throws -> JSONPresence<JSON> {
            try await content.load(ContentConfiguration(collections: [
                .records("t", sources: [.file("t.csv")], format: .csv(emptyCell: policy), schema: "schema.json"),
            ])).records("t")[0].value(at: "/b")
        }
        #expect(try await value(.missing) == .absent)
        #expect(try await value(.null) == .null)
        #expect(try await value(.emptyString) == .value(""))
    }

    @Test("a cell that does not convert is a decode error naming the column; no fallback to string")
    func conversionErrors() async throws {
        let content = try Content([
            "product.schema.json": productSchema,
            "products.csv": "sku,name,price,stock,active\nA,x,1.5e,2,yes\nB,y,+3,1.0,true\n",
        ])
        let failure = try await content.failure(catalog(.csv(typing: .schema)))
        #expect(failure.errors.map { "\($0.code.rawValue) \($0.location?.line ?? 0) \($0.message)" } == [
            "decode 2 cell '1.5e' in column 'price' is not a valid number",
        ])
        // Conversion stops at the first bad cell of the file; fix it and the next file-level problem shows.
        try FileManager.default.removeItem(at: content.url.appendingPathComponent("products.csv"))
        try Data("sku,name,price,stock,active\nB,y,3,1.5,true\n".utf8).write(to: content.url.appendingPathComponent("products.csv"))
        let integer = try await content.failure(catalog(.csv(typing: .schema)))
        #expect(integer.errors.first?.message == "cell '1.5' in column 'stock' is not a valid integer")
    }

    @Test("CSV syntax errors, duplicate headers and ragged rows are decode errors with line")
    func syntax() async throws {
        for (text, line) in [("a,a\n1,2\n", 1), ("a,b\n1\n", 2), ("a,b\n\"x,1\n", 2), ("a,b\nx\"y,1\n", 2)] {
            let content = try Content(["schema.json": anySchema, "t.csv": text])
            let failure = try await content.failure(ContentConfiguration(collections: [
                .records("t", sources: [.file("t.csv")], format: .csv(), schema: "schema.json"),
            ]))
            #expect(failure.errors.map(\.code) == [.decode], "\(text)")
            #expect(failure.errors.first?.location?.line == line, "\(text)")
        }
    }

    @Test("documents are rejected; the entry limit applies to rows")
    func modeAndLimits() async throws {
        let content = try Content(["schema.json": anySchema, "t.csv": "a\n1\n2\n3\n"])
        let document = try await content.failure(ContentConfiguration(collections: [
            .document("t", sources: [.file("t.csv")], format: .csv(), schema: "schema.json"),
        ]))
        #expect(document.errors.map(\.code) == [.configuration])
        let limited = try await content.failure(ContentConfiguration(collections: [
            .records("t", sources: [.file("t.csv")], format: .csv(), schema: "schema.json"),
        ], limits: ContentLimits(maxEntries: 2)))
        #expect(limited.errors.map(\.code) == [.limitExceeded])
    }
}

@Suite("Rows and settings as they were written")
struct AuthoredTextTests {
    @Test("CSV rows without an ID: text columns keep 00123 and true, and equal rows stay separate records without an ID", arguments: [CSVContentFormat.csv(typing: .schema), .csv()])
    func anonymousRows(format: CSVContentFormat) async throws {
        let schema = #"{"type":"object","properties":{"code":{"type":"string"},"flag":{"type":"string"}},"additionalProperties":false}"#
        let content = try Content(["schema.json": schema, "rows.csv": "code,flag\n00123,true\n00123,true\n"])
        let rows = try await content.load(ContentConfiguration(collections: [
            .records("rows", sources: [.file("rows.csv")], format: format, schema: "schema.json", id: .none),
        ])).records("rows")
        #expect(rows.count == 2)
        for row in rows {
            #expect(try row.value(at: "/code") == .value("00123"))
            #expect(try row.value(at: "/flag") == .value("true"))
            #expect(row.id == nil)
        }
        #expect(rows.map(\.location.index) == [0, 1])            // a position for messages, not an identity
        #expect(rows[id: "0"] == nil && rows[id: "1"] == nil)
    }

    @Test("TOML local dates and times keep their text: no time zone is added")
    func localTimes() async throws {
        let files = try ContentMemoryFileTree(texts: ["schema.json": anySchema, "site.toml": """
            opens = 07:32:00
            day = 2026-12-23
            launch = 2026-12-23T07:32:00
            """])
        let site = try await ContentLoader(files: files, configuration: ContentConfiguration(collections: [
            .document("site", sources: [.file("site.toml")], format: .toml, schema: "schema.json"),
        ])).load().document("site")
        #expect(try site.value(at: "/opens") == .value("07:32:00"))
        #expect(try site.value(at: "/day") == .value("2026-12-23"))
        #expect(try site.value(at: "/launch") == .value("2026-12-23T07:32:00"))
    }
}

@Suite("TOML format")
struct TOMLFormatTests {
    @Test("a TOML document keeps exact numbers, date-time text and table order")
    func document() async throws {
        let content = try Content(["schema.json": anySchema, "site.toml": """
        title = "My Site"
        version = 0x10
        ratio = 1.50
        launched = 2026-11-15T10:00:00+01:00

        [author]
        name = "Ada"
        links = ["a", "b"]

        [build]
        drafts = false
        """])
        let site = try await content.load(ContentConfiguration(collections: [
            .document("site", sources: [.file("site.toml")], format: .toml, schema: "schema.json"),
        ])).document("site")
        #expect(try site.value(at: "/version") == .value(16))
        guard case .value(.number(let ratio)) = try site.value(at: "/ratio") else { Issue.record("number"); return }
        #expect(try ratio.numericText(style: .preserved) == "1.50")
        #expect(try site.value(at: "/launched") == .value("2026-11-15T10:00:00+01:00"))
        guard case .object(let root) = site.data else { Issue.record("object"); return }
        #expect(root.members.map(\.key.string) == ["title", "version", "ratio", "launched", "author", "build"])
    }

    @Test("records: one table per file, or an array of tables")
    func records() async throws {
        let content = try Content([
            "schema.json": anySchema,
            "people/a.toml": "id = \"a\"\n",
            "people/b.toml": "id = \"b\"\n",
            "catalog.toml": "[[products]]\nsku = \"x\"\n\n[[products]]\nsku = \"y\"\n",
        ])
        let snapshot = try await content.load(ContentConfiguration(collections: [
            .records("people", sources: [.directory("people", matching: "*.toml")], format: .toml, schema: "schema.json", id: .field("/id")),
            .records("products", sources: [.file("catalog.toml")], format: .toml(arrayKey: "products"), schema: "schema.json", id: .field("/sku")),
        ]))
        #expect(try snapshot.records("people").map(\.id) == ["a", "b"])
        #expect(try snapshot.records("products").map(\.id) == ["x", "y"])
        #expect(try snapshot.records("products")[1].location.index == 1)
    }

    @Test("TOML errors: duplicate keys, table redefinition, nan, missing array key, depth limit")
    func errors() async throws {
        let content = try Content([
            "schema.json": anySchema,
            "t/1.toml": "a = 1\na = 2\n",
            "t/2.toml": "[x]\n[x]\n",
            "t/3.toml": "a = nan\n",
            "t/4.toml": "a = [[[[[1]]]]]\n",
        ])
        let failure = try await content.failure(ContentConfiguration(collections: [
            .records("t", sources: [.directory("t", matching: "*.toml")], format: .toml, schema: "schema.json"),
        ], limits: ContentLimits(maxDepth: 4)))
        #expect(failure.errors.map { "\($0.code.rawValue) \($0.location?.file ?? ""):\($0.location?.line ?? 0)" } == [
            "decode t/1.toml:2", "decode t/2.toml:2", "decode t/3.toml:1", "limitExceeded t/4.toml:1",
        ])
        let missing = try await content.failure(ContentConfiguration(collections: [
            .records("p", sources: [.file("t/1.toml")], format: .toml(arrayKey: "products"), schema: "schema.json"),
        ]))
        #expect(missing.errors.map(\.code) == [.decode])
    }

    @Test("manifest: toml and csv formats with options; bad options are configuration errors")
    func manifest() async throws {
        let registry = ContentFormatRegistry.standard.registeringTOML().registeringCSV()
        func manifest(_ csvFormat: String) -> [UInt8] {
            Array(#"""
            {"version":1,"collections":{
              "site":{"mode":"document","sources":[{"file":"site.toml"}],"format":"toml","schema":"schema.json"},
              "products":{"mode":"records","sources":[{"file":"p.csv"}],"format":\#(csvFormat),"schema":"schema.json","id":{"field":"/sku"}}}}
            """#.utf8)
        }
        let content = try Content(["schema.json": anySchema, "site.toml": "title = \"S\"\n", "p.csv": "sku;n\nx;\n"])
        let snapshot = try await content.load(try ContentConfiguration(manifest: manifest(#"{"csv":{"delimiter":"semicolon","emptyCell":"null"}}"#), formats: registry))
        #expect(try snapshot.document("site").value(at: "/title") == .value("S"))
        #expect(try snapshot.records("products")[0].value(at: "/n") == .null)

        for bad in [#"{"csv":{"delimiter":";"}}"#, #"{"csv":{"typing":"auto"}}"#, #"{"csv":{"header":"none"}}"#] {
            let failure = try #require(throws: ContentLoadFailure.self) { try ContentConfiguration(manifest: manifest(bad), formats: registry) }
            #expect(failure.errors.map(\.pointer) == ["/collections/products/format"], "\(bad)")
        }
    }
}
