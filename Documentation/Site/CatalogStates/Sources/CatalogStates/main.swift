// Records the three states of the book catalog as JSON for the documentation site.
//
// Scripts/Docs/results.py compiles this file together with Examples/CoreOnly/Sources/BookCatalog of the
// documented checkout. It drives the same calls as the `Catalog` program of that example and writes what the
// library returned: source files, diagnostics, generations and the pages read from each snapshot.
// Usage: CatalogStates OUTPUT.json SOURCES-DIRECTORY   (also writes each revision's files below the directory)
import BookCatalog
import ContentCollections
import Foundation
import Synchronization

struct SourceFile: Encodable { let path: String; let text: String }
struct Diagnostic: Encodable {
    let code: String, message: String, description: String
    let collection: String?, file: String?, pointer: String?
    let line: Int?, index: Int?
}
struct Page: Encodable {
    let generation: String, title: String, lookup: String
    let authors: [String], books: [String]
}
struct State: Encodable {
    let revision: Int
    let published: Bool
    let files: [SourceFile]
    let diagnostics: [Diagnostic]
    /// What `ContentStore.current` answers after this reload.
    let current: Page
    /// What the snapshot obtained from revision 1 still answers after this reload.
    let held: Page
    let currentIsHeld: Bool
}

/// The current revision, replaced as a whole between reloads. It is defined here, not taken from the example, so that
/// this package also builds against the sources of an older release.
final class CurrentRevision: ContentFileTree {
    private let tree: Mutex<ContentMemoryFileTree>
    init(_ tree: ContentMemoryFileTree) { self.tree = Mutex(tree) }
    func publish(_ next: ContentMemoryFileTree) { tree.withLock { $0 = next } }
    func entries(inDirectory path: [String], maximumEntries: Int) throws -> [ContentFileTreeEntry] {
        try tree.withLock { $0 }.entries(inDirectory: path, maximumEntries: maximumEntries)
    }
    func readFile(at path: [String], maximum: Int) throws -> [UInt8] {
        try tree.withLock { $0 }.readFile(at: path, maximum: maximum)
    }
}

func fail(_ message: String) -> Never {
    FileHandle.standardError.write(Data((message + "\n").utf8))
    exit(1)
}

func files(of tree: some ContentFileTree, in directory: [String] = []) throws -> [SourceFile] {
    try tree.entries(inDirectory: directory, maximumEntries: 1_000).flatMap { entry in
        let path = directory + [entry.name]
        guard entry.kind != .directory else { return try files(of: tree, in: path) }
        let bytes = try tree.readFile(at: path, maximum: 1 << 20)
        return [SourceFile(path: path.joined(separator: "/"), text: String(decoding: bytes, as: UTF8.self))]
    }.sorted { $0.path < $1.path }
}

func page(_ snapshot: ContentSnapshot) throws -> Page {
    let page = try CatalogPage(snapshot)
    return Page(generation: snapshot.generation.hex, title: page.title, lookup: page.lookup,
                authors: page.authors.map(\.name), books: page.booksByYear)
}

guard CommandLine.arguments.count == 3 else { fail("usage: CatalogStates OUTPUT.json SOURCES-DIRECTORY") }
let revisions = [try CatalogContent.revision1(), try CatalogContent.revision2(), try CatalogContent.revision3()]
let source = CurrentRevision(revisions[0])
let store = ContentStore(files: source)
var first: ContentSnapshot?
var states: [State] = []

for (offset, tree) in revisions.enumerated() {
    source.publish(tree)
    var diagnostics: [Diagnostic] = []
    var published = false
    do {
        let snapshot = try await store.reload()
        if first == nil { first = snapshot }
        published = true
    } catch let failure as ContentLoadFailure {
        diagnostics = failure.errors.map {
            Diagnostic(code: $0.code.rawValue, message: $0.message, description: $0.description,
                       collection: $0.collection, file: $0.location?.file, pointer: $0.pointer,
                       line: $0.location?.line, index: $0.location?.index)
        }
    }
    guard let held = first, let current = await store.current else { fail("revision 1 did not load") }
    let sources = try files(of: tree)
    states.append(State(revision: offset + 1, published: published, files: sources, diagnostics: diagnostics,
                        current: try page(current), held: try page(held), currentIsHeld: current === held))
    let root = URL(fileURLWithPath: CommandLine.arguments[2]).appendingPathComponent("revision-\(offset + 1)")
    for file in sources {
        let target = root.appendingPathComponent(file.path)
        try FileManager.default.createDirectory(at: target.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(file.text.utf8).write(to: target)
    }
}

let encoder = JSONEncoder()
encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
try (encoder.encode(states) + Data("\n".utf8)).write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
