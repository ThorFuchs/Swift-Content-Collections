import Foundation
import SQLiteSwift

/// Generated passages with an author each. The same count always gives the same bytes.
///
/// The JSON text is written here by hand, not by the library or by the capture. So equal generations of the files and
/// of the rows mean that both sides agree on every byte.
public struct Dataset: Sendable {
    public struct Author: Sendable { public let id: String, name: String }
    public struct Passage: Sendable {
        public let position: Int, author: String, title: String, weight: String, serial: Int64, body: String
        public var id: String { "p" + Dataset.padded(position) }
    }

    public let count: Int
    /// The records of one file. Nil puts all of them into one.
    public let shardSize: Int?

    public init(count: Int, shardSize: Int? = nil) { self.count = count; self.shardSize = shardSize }

    private static let titles = ["Lantern", "Hafenmühle", "Cafe\u{301} at dawn", "灯台守", "المنارة", "A \"quoted\" \\ title", "🕯️ Candle"]
    private static let words = ["harbour", "Nebel", "bell", "Möwe", "ledger", "潮", "stairs", "Öl", "winter", "signal", "rope", "Ufer"]

    static func padded(_ number: Int) -> String {
        let digits = String(number)
        return String(repeating: "0", count: max(0, 6 - digits.count)) + digits
    }

    public var authors: [Author] {
        (1...max(1, count / 50)).map { Author(id: "a" + Self.padded($0), name: "Author \($0) Ångström") }
    }

    public func passage(_ position: Int) -> Passage {
        // A small linear congruential generator, seeded by the position: a passage does not depend on the count.
        var state = UInt64(position) &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
        func next(_ bound: Int) -> Int {
            state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            return Int((state >> 33) % UInt64(bound))
        }
        let title = "\(Self.titles[next(Self.titles.count)]) \(position)"
        let body = (0..<(30 + next(30))).map { _ in Self.words[next(Self.words.count)] }.joined(separator: " ")
        return Passage(position: position, author: "a" + Self.padded(1 + next(authorCount)), title: title,
                       weight: "\(next(100)).\(next(10))0", serial: 9_007_199_254_740_993 + Int64(position), body: body)
    }
    private var authorCount: Int { max(1, count / 50) }

    /// The positions of each file, in order.
    public var shards: [ClosedRange<Int>] {
        let size = shardSize ?? count
        return stride(from: 1, through: count, by: size).map { $0...min($0 + size - 1, count) }
    }
    public func file(ofShard index: Int) -> String { "passages/" + Self.padded(index + 1) + ".json" }

    // MARK: Files

    private static func quoted(_ text: String) -> String {
        "\"" + text.replacing("\\", with: "\\\\").replacing("\"", with: "\\\"") + "\""
    }
    private static func array(_ lines: [String]) -> [UInt8] { Array("[\n\(lines.joined(separator: ",\n"))\n]\n".utf8) }

    public func recordFiles() -> [String: [UInt8]] {
        var files = ["authors.json": Self.array(authors.map { #"{"id":"\#($0.id)","name":\#(Self.quoted($0.name))}"# })]
        for (index, shard) in shards.enumerated() {
            files[file(ofShard: index)] = Self.array(shard.map {
                let passage = passage($0)
                return #"{"id":"\#(passage.id)","position":\#(passage.position),"author":"\#(passage.author)","title":\#(Self.quoted(passage.title)),"#
                    + #""weight":\#(passage.weight),"serial":\#(passage.serial),"body":\#(Self.quoted(passage.body))}"#
            })
        }
        return files
    }

    /// What a project contains besides the plain load of its records.
    public struct Options: Sendable {
        /// Checks every record. Without it, any object is accepted.
        public var validates = true
        /// Adds a prepared record for each passage, with the name of its author.
        public var prepares = false
        /// Larger limits for files, for a single file with many records.
        public var raisesLimits = false
        public init(validates: Bool = true, prepares: Bool = false, raisesLimits: Bool = false) {
            self.validates = validates; self.prepares = prepares; self.raisesLimits = raisesLimits
        }
    }

    /// The manifest, the schemas and the transform. They never come from the tables.
    public func projectFiles(_ options: Options = Options()) -> [String: [UInt8]] {
        let sources = shards.indices.map { #"{"file":"\#(file(ofShard: $0))"}"# }.joined(separator: ",")
        let format = #""format":{"json":{"layout":"array"}},"id":{"field":"/id"}"#
        let prepared = #","materializations":{"articles":{"from":"passages","transform":"article.jq","schema":"schemas/article.json","bindings":{"author":{"reference":"/author"}}}}"#
        let limits = #","limits":{"maxFileBytes":\#(Self.raisedBytes)},"materializationLimits":{"maxWorkUnits":4000000000,"maxInputRecords":1000000,"maxOutputRecords":1000000,"maxRetainedOutputBytes":2147483648}"#
        let dialect = #""$schema":"https://json-schema.org/draft/2020-12/schema","type":"object""#
        let passage = options.validates ? #"""
            ,"additionalProperties":false,"required":["id","position","author","title","weight","serial","body"],"properties":{"id":{"type":"string","pattern":"^p[0-9]{6}$"},
            "position":{"type":"integer","minimum":1},"author":{"type":"string"},"title":{"type":"string","minLength":1},"weight":{"type":"number","minimum":0},
            "serial":{"type":"integer"},"body":{"type":"string"}}
            """# : ""
        let author = options.validates ? #","additionalProperties":false,"required":["id","name"],"properties":{"id":{"type":"string"},"name":{"type":"string"}}"# : ""
        var files = [
            "content.json": #"""
                {"version":1,"collections":{
                "authors":{"mode":"records","sources":[{"file":"authors.json"}],"schema":"schemas/author.json",\#(format)},
                "passages":{"mode":"records","sources":[\#(sources)],"schema":"schemas/passage.json",\#(format),"references":{"/author":"authors"}}}\#(options.prepares ? prepared : "")\#(options.raisesLimits ? limits : "")}
                """#,
            "schemas/author.json": "{\(dialect)\(author)}",
            "schemas/passage.json": "{\(dialect)\(passage)}",
        ]
        if options.prepares {
            files["article.jq"] = "{headline: .title, by: $author.name, weight: .weight, position: .position}"
            files["schemas/article.json"] = #"{\#(dialect),"required":["headline","by","weight","position"],"properties":{"headline":{"type":"string"},"by":{"type":"string"}}}"#
        }
        return files.mapValues { Array($0.utf8) }
    }
    static let raisedBytes = 256 << 20

    // MARK: Database

    static let migrations = [SQLiteMigration(version: 1, name: "load", sql: """
        CREATE TABLE meta (key TEXT PRIMARY KEY, value TEXT NOT NULL) STRICT;
        CREATE TABLE resources (path TEXT PRIMARY KEY, bytes BLOB NOT NULL, published INTEGER NOT NULL) STRICT;
        CREATE TABLE author (id TEXT PRIMARY KEY, name TEXT NOT NULL) STRICT;
        CREATE TABLE passage (
            position INTEGER PRIMARY KEY, id TEXT NOT NULL UNIQUE, author TEXT NOT NULL, title TEXT NOT NULL,
            weight TEXT NOT NULL, serial INTEGER NOT NULL, body TEXT NOT NULL
        ) STRICT;
        """)]

    /// Writes the record files below `directory/content` and a sealed database with the same files as resources and the
    /// same records as rows. The rows are inserted in reverse, so that a query without an order would show.
    public func write(to directory: URL) async throws {
        let files = recordFiles(), content = directory.appendingPathComponent("content")
        for (path, bytes) in files {
            let url = content.appendingPathComponent(path)
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data(bytes).write(to: url)
        }
        let working = directory.appendingPathComponent("writing.sqlite").path
        let database = try await SQLiteDatabase.open(SQLiteConfiguration(path: working), migrations: Self.migrations)
        try await database.write { (tx) throws(SQLiteError) in
            try tx.execute("INSERT INTO meta VALUES ('revision', 'R1')")
            for (path, bytes) in files { try tx.execute("INSERT INTO resources VALUES (?, ?, 1)", [.text(path), .blob(bytes)]) }
            for author in authors.reversed() { try tx.execute("INSERT INTO author VALUES (?, ?)", [.text(author.id), .text(author.name)]) }
            for position in (1...count).reversed() {
                let passage = passage(position)
                try tx.execute("INSERT INTO passage VALUES (?, ?, ?, ?, ?, ?, ?)", [
                    .integer(Int64(position)), .text(passage.id), .text(passage.author), .text(passage.title), .text(passage.weight),
                    .integer(passage.serial), .text(passage.body)])
            }
        }
        try await database.vacuum(into: directory.appendingPathComponent("content.sqlite").path)
        await database.close()
        for suffix in ["", "-wal", "-shm"] { try? FileManager.default.removeItem(atPath: working + suffix) }
    }
}
