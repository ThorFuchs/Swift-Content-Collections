import ContentCollections
import ContentCollectionsCSV
import Foundation
import JSON
import Testing

// Tab-separated values are the CSV format with `delimiter: .tab`: the same Swift-CSV parser, the same RFC 4180
// quoting rules and the same format identity. There is no separate TSV format, alias or parser.

private let itemSchema = #"""
{
  "$schema": "https://json-schema.org/draft/2020-12/schema",
  "type": "object",
  "required": ["id", "name"],
  "properties": {
    "id": { "type": "string" },
    "name": { "type": "string" },
    "price": { "type": "number" },
    "stock": { "type": "integer" },
    "note": { "type": "string" }
  },
  "additionalProperties": false
}
"""#

/// Header and rows separated by real U+0009 bytes. Row 2 has a quoted tab and doubled quotes, row 3 non-ASCII text and
/// two empty cells, row 4 a quoted CRLF line break and an unquoted comma. Rows end in CRLF except the last (LF).
private let tsv = "id\tname\tprice\tstock\tnote\r\n"
    + "0017\t\"Tab\there\"\t9007199254740993\t3\t\"Say \"\"hi\"\"\"\r\n"
    + "0002\tGrüße aus 東京 🌍\t1.50\t\t\r\n"
    + "A-3\tWidget, large\t0.1\t0\t\"line 1\r\nline 2\"\n"

private func tsvFiles(_ data: String = tsv, manifestFormat: String = #"{"csv":{"delimiter":"tab","typing":"schema"}}"#)
    throws -> ContentMemoryFileTree {
    try ContentMemoryFileTree([
        "content.json": Array(#"""
        {"version":1,"collections":{
          "items":{"mode":"records","sources":[{"file":"data/items.tsv"}],"format":\#(manifestFormat),
                   "schema":"item.schema.json","id":{"field":"/id"}}}}
        """#.utf8),
        "item.schema.json": Array(itemSchema.utf8),
        "data/items.tsv": Array(data.utf8),
    ])
}

private func swiftConfiguration(_ format: CSVContentFormat = .csv(delimiter: .tab, typing: .schema)) -> ContentConfiguration {
    ContentConfiguration(collections: [
        .records("items", sources: [.file("data/items.tsv")], format: format, schema: "item.schema.json", id: .field("/id")),
    ])
}

private let registry = ContentFormatRegistry.standard.registeringCSV()

private func loadFailure(_ files: ContentMemoryFileTree, _ configuration: ContentConfiguration) async throws -> ContentLoadFailure {
    do { _ = try await ContentLoader(files: files, configuration: configuration).load() } catch let failure as ContentLoadFailure {
        return failure
    }
    Issue.record("expected the load to fail")
    throw CancellationError()
}

@Suite("TSV through the CSV format")
struct TSVFormatTests {
    @Test("the fixture really contains U+0009 separators and CRLF line ends")
    func fixtureBytes() {
        let bytes = Array(tsv.utf8)
        #expect(bytes.filter { $0 == 0x09 }.count == 17)          // 4 per line, plus the tab inside quotes
        #expect(bytes.filter { $0 == 0x0D }.count == 4)
    }

    @Test("Swift configuration and manifest load the same IDs, row order, exact values and locations")
    func swiftAndManifestAgree() async throws {
        let files = try tsvFiles()
        let fromSwift = try await ContentLoader(files: files, configuration: swiftConfiguration()).load().records("items")
        let manifest = try ContentConfiguration.manifest(files: files, formats: registry)
        let fromManifest = try await ContentLoader(files: files, configuration: manifest).load().records("items")

        #expect(fromSwift.map(\.id) == ["0017", "0002", "A-3"])
        #expect(fromManifest.map(\.id) == fromSwift.map(\.id))
        #expect(fromManifest.map(\.data) == fromSwift.map(\.data))
        #expect(fromManifest.map(\.location) == fromSwift.map(\.location))
        #expect(fromSwift.map(\.location) == [
            ContentLocation(file: "data/items.tsv", line: 2, index: 0),
            ContentLocation(file: "data/items.tsv", line: 3, index: 1),
            ContentLocation(file: "data/items.tsv", line: 4, index: 2),
        ])
    }

    @Test("quoted tab, doubled quotes, CRLF inside quotes, non-ASCII text and an unquoted comma stay exact strings")
    func dialect() async throws {
        let items = try await ContentLoader(files: try tsvFiles(), configuration: swiftConfiguration()).load().records("items")
        #expect(try items[0].value(at: "/name") == .value("Tab\there"))
        #expect(try items[0].value(at: "/note") == .value(#"Say "hi""#))
        #expect(try items[1].value(at: "/name") == .value("Grüße aus 東京 🌍"))
        #expect(try items[2].value(at: "/name") == .value("Widget, large"))
        #expect(try items[2].value(at: "/note") == .value("line 1\r\nline 2"))   // kept byte for byte
        guard case .object(let first) = items[0].data else { Issue.record("object"); return }
        #expect(first.members.map(\.key.string) == ["id", "name", "price", "stock", "note"])   // header order
    }

    @Test("backslash sequences are not escapes, spaces are not trimmed, and a quoted empty field is an empty cell")
    func noBackslashEscapes() async throws {
        let text = "id\tname\tnote\n0017\t a\\tb \t\"\"\n"
        let items = try await ContentLoader(files: try tsvFiles(text), configuration: swiftConfiguration()).load().records("items")
        #expect(try items[0].value(at: "/name") == .value(#" a\tb "#))   // backslash and t, surrounded by spaces
        #expect(try items[0].value(at: "/note") == .absent)              // "" is empty, so emptyCell: missing omits it
    }

    @Test("a zero-padded ID stays the string 0017; schema typing keeps numbers beyond binary64 precision exact")
    func exactValues() async throws {
        let items = try await ContentLoader(files: try tsvFiles(), configuration: swiftConfiguration()).load().records("items")
        #expect(items[id: "0017"]?.location.line == 2)
        #expect(items[id: "17"] == nil)
        #expect(try items[0].value(at: "/id") == .value("0017"))
        guard case .value(.number(let price)) = try items[0].value(at: "/price") else { Issue.record("number"); return }
        #expect(try price.numericText(style: .preserved) == "9007199254740993")   // 2^53 + 1, not representable as Double
        #expect(try items[0].value(at: "/price") != .value(9_007_199_254_740_992))
        guard case .value(.number(let decimal)) = try items[1].value(at: "/price") else { Issue.record("number"); return }
        #expect(decimal.originalLexeme == "1.50")
        #expect(try items[0].value(at: "/stock") == .value(3))
        #expect(try items[2].value(at: "/stock") == .value(0))
    }

    @Test("an empty TSV cell is omitted, null or the empty string, as configured")
    func emptyCells() async throws {
        let files = try tsvFiles()
        func row(_ policy: CSVContentFormat.EmptyCell) async throws -> ContentEntry {
            // Without schema typing, so that every policy passes validation; the policy alone is under test.
            let configuration = ContentConfiguration(collections: [
                .records("items", sources: [.file("data/items.tsv")], format: .csv(delimiter: .tab, emptyCell: policy),
                         schema: "schema.json", id: .field("/id")),
            ])
            let tree = try ContentMemoryFileTree(["schema.json": Array(anySchema.utf8),
                                                  "data/items.tsv": try files.readFile(at: ["data", "items.tsv"], maximum: 1 << 20)])
            return try #require(try await ContentLoader(files: tree, configuration: configuration).load().records("items")[id: "0002"])
        }
        let missing = try await row(.missing), null = try await row(.null), empty = try await row(.emptyString)
        #expect(try missing.value(at: "/stock") == .absent)
        #expect(try missing.value(at: "/note") == .absent)
        #expect(try null.value(at: "/stock") == .null)
        #expect(try null.value(at: "/note") == .null)
        #expect(try empty.value(at: "/stock") == .value(""))
        #expect(try empty.value(at: "/note") == .value(""))
    }

    @Test("manifest and Swift report the same option-specific identity; other delimiters are other formats")
    func identity() throws {
        #expect(CSVContentFormat.csv(delimiter: .tab, typing: .schema).identity == "csv-v1/tab/missing/schema")
        #expect(CSVContentFormat.csv(delimiter: .tab).identity != CSVContentFormat.csv().identity)
        let manifest = try ContentConfiguration.manifest(files: try tsvFiles(), formats: registry)
        #expect(manifest.collections.first?.format.identity == "csv-v1/tab/missing/schema")
    }

    @Test("ragged rows and duplicate headers are decode errors with the relative file and line")
    func structureErrors() async throws {
        let cases: [(String, Int)] = [
            ("id\tname\n0017\tA\textra\n", 2),         // one tab too many
            ("id\tname\n0017\tA\n0018\n", 3),          // one field too few
            ("id\tname\tid\n0017\tA\tB\n", 1),         // duplicate header
            ("id\tname\n0017\t\"open\n", 2),           // unterminated quote
        ]
        for (text, line) in cases {
            let failure = try await loadFailure(try tsvFiles(text), swiftConfiguration())
            #expect(failure.errors.map(\.code) == [.decode], "\(text)")
            #expect(failure.errors.first?.collection == "items", "\(text)")
            #expect(failure.errors.first?.location?.file == "data/items.tsv", "\(text)")
            #expect(failure.errors.first?.location?.line == line, "\(text)")
            #expect(failure.errors.first?.message.contains("/") == false, "no absolute path: \(text)")
        }
    }

    @Test("a locale-style decimal comma fails typed conversion, naming column, file, line and row")
    func conversionError() async throws {
        let text = "id\tname\tprice\n0017\tA\t1.50\n0018\tB\t1,50\n"
        let failure = try await loadFailure(try tsvFiles(text), swiftConfiguration())
        #expect(failure.errors.count == 1)
        let error = try #require(failure.errors.first)
        #expect(error.code == .decode)
        #expect(error.collection == "items")
        #expect(error.location == ContentLocation(file: "data/items.tsv", line: 3, index: 1))
        #expect(error.message == "cell '1,50' in column 'price' is not a valid number")
        // Without schema typing the cell stays a string, and the schema rejects it with a pointer.
        let strings = try await loadFailure(try tsvFiles(text), swiftConfiguration(.csv(delimiter: .tab)))
        #expect(strings.errors.map(\.code) == [.schemaViolation, .schemaViolation])
        #expect(strings.errors.map(\.pointer) == ["/price", "/price"])
        #expect(strings.errors.map { $0.location?.line } == [2, 3])
    }

    @Test("reading a TSV file with the default comma delimiter is a different, failing configuration")
    func commaIsNotTab() async throws {
        let failure = try await loadFailure(try tsvFiles(), swiftConfiguration(.csv(typing: .schema)))
        #expect(!failure.errors.isEmpty)
        #expect(failure.errors.allSatisfy { $0.location?.file == "data/items.tsv" })
    }

    @Test("a failed TSV reload keeps the last good snapshot; fixing the file publishes a new one")
    func failedReloadKeepsSnapshot() async throws {
        let content = try Content(["item.schema.json": itemSchema, "data/items.tsv": tsv])
        let store = ContentStore(root: content.url, configuration: swiftConfiguration())
        let first = try await store.reload()

        let file = content.url.appendingPathComponent("data/items.tsv")
        try Data((tsv + "0018\tBroken\t1,50\t\t\n").utf8).write(to: file)
        let failure = await #expect(throws: ContentLoadFailure.self) { try await store.reload() }
        #expect(failure?.errors.map(\.code) == [.decode])
        #expect(failure?.errors.first?.location?.line == 6)
        #expect(await store.current === first)
        #expect(try await store.current?.records("items").map(\.id) == ["0017", "0002", "A-3"])

        try Data((tsv + "0018\tFixed\t1.5\t\t\n").utf8).write(to: file)
        let second = try await store.reload()
        #expect(await store.current === second)
        #expect(second.generation != first.generation)
        #expect(try second.records("items").map(\.id) == ["0017", "0002", "A-3", "0018"])
    }
}
