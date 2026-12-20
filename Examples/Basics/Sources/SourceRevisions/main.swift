import ContentCollections
import Foundation
import Synchronization

// Why atomic publication alone does not give a consistent source view, and how a host provides one.
// Usage: swift run SourceRevisions
let manifest = #"""
{"version":1,
 "collections":{"items":{"mode":"records","sources":[{"directory":"items"}],"schema":"item.schema.json","id":{"field":"/id"}}},
 "materializations":{"cards":{"from":"items","transform":"card.jq","schema":"card.schema.json"}}}
"""#
let revisionA = [
    "content.json": manifest,
    "item.schema.json": #"{"$schema":"https://json-schema.org/draft/2020-12/schema","type":"object","required":["id","price"]}"#,
    "card.schema.json": #"{"$schema":"https://json-schema.org/draft/2020-12/schema","type":"object","required":["id","price"]}"#,
    "card.jq": #"{id: .id, price: .price}"#,
    "items/a.json": #"{"id":"a","price":10}"#,
    "items/b.json": #"{"id":"b","price":20}"#,
]
let revisionB = revisionA.merging([
    "card.schema.json": #"{"$schema":"https://json-schema.org/draft/2020-12/schema","type":"object","required":["id","price","currency"]}"#,
    "card.jq": #"{id: .id, price: .price, currency: "EUR"}"#,
    "items/a.json": #"{"id":"a","price":1200}"#,
    "items/b.json": #"{"id":"b","price":900}"#,
]) { $1 }

/// The host's live source. Here it lives in memory; in practice a directory, a repository or a database.
final class LiveSource: Sendable {
    private let files: Mutex<[String: String]>
    init(_ files: [String: String]) { self.files = Mutex(files) }
    func replace(with revision: [String: String]) { files.withLock { $0 = revision } }
    /// Reads straight from the live state: a later read may see a newer revision.
    func read(_ path: [String]) throws -> [UInt8] {
        guard let text = files.withLock({ $0[path.joined(separator: "/")] }) else {
            throw ContentError(.fileNotFound, "no such file")
        }
        return Array(text.utf8)
    }
    /// An immutable copy: one load, one revision.
    func capture() throws -> ContentMemoryFileTree { try ContentMemoryFileTree(texts: files.withLock { $0 }) }
}

/// A tree that reads the live source directly, like a mutable directory, and lets the source move to
/// revision B right after the first item was read.
struct LiveTree: ContentFileTree {
    let live: LiveSource
    func entries(inDirectory path: [String], maximumEntries: Int) throws -> [ContentFileTreeEntry] {
        try live.capture().entries(inDirectory: path, maximumEntries: maximumEntries)
    }
    func readFile(at path: [String], maximum: Int) throws -> [UInt8] {
        let bytes = try live.read(path)
        if path == ["items", "a.json"] { live.replace(with: revisionB) }   // an update lands mid-load
        return bytes
    }
}

func describe(_ label: String, _ snapshot: ContentSnapshot) throws {
    let cards = try snapshot.records("cards").map { card in
        "\(card.id ?? "-")=\(try card.decode(Card.self))"
    }
    print("\(label): \(cards.joined(separator: ", "))")
}
struct Card: Decodable, CustomStringConvertible {
    let price: Int; let currency: String?
    var description: String { "\(price)\(currency.map { " \($0)" } ?? "")" }
}

let a = try await ContentStore(files: try ContentMemoryFileTree(texts: revisionA)).reload()
let b = try await ContentStore(files: try ContentMemoryFileTree(texts: revisionB)).reload()
try describe("revision A", a)
try describe("revision B", b)

// 1. Reading a live source: the load succeeds and is published, but it mixes A's item a with B's transform.
let live = LiveSource(revisionA)
let mixed = try await ContentStore(files: LiveTree(live: live)).reload()
try describe("live read  ", mixed)
print("  matches A: \(mixed.generation == a.generation), matches B: \(mixed.generation == b.generation)")

// 2. Capturing first: the same update during the load no longer reaches it.
live.replace(with: revisionA)
let captured = try live.capture()
live.replace(with: revisionB)   // the source changes after the capture, before and during the load
let frozen = try await ContentStore(files: captured).reload()
try describe("captured   ", frozen)
print("  matches A: \(frozen.generation == a.generation)")
