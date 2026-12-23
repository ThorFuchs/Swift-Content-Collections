import ContentCollections
import DirectoryCapture
import EditionFixture
import EditionReader
import EditionRecords
import Foundation

// Reads the same small work from files and from a database, then follows one bad and one corrected release.
//
//   Reader                                 the synthetic project next to this package and a temporary database
//   Reader --project DIR                   only the files of DIR
//   Reader --project DIR --database FILE   the files of DIR, with people and passages from FILE (opened read-only)

func fail(_ message: String) -> Never { FileHandle.standardError.write(Data((message + "\n").utf8)); exit(1) }

func show(_ label: String, _ reader: EditionReader) throws {
    print("\(label): \(reader.title)")
    for edition in reader.editions {
        print("  \(edition): \(try reader.passages(in: edition).map(\.id).joined(separator: " "))")
    }
}

func same(_ left: EditionReader, _ right: EditionReader) throws -> Bool {
    try left.editions == right.editions && left.editions.allSatisfy { try left.passages(in: $0) == right.passages(in: $0) }
}

var options: [String: String] = [:]
var arguments = CommandLine.arguments.dropFirst()
while let name = arguments.popFirst() {
    guard ["--project", "--database"].contains(name), let value = arguments.popFirst() else {
        fail("usage: Reader [--project DIR [--database FILE]]")
    }
    options[name] = value
}
guard options["--database"] == nil || options["--project"] != nil else { fail("--database needs --project") }

let example = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
let project = options["--project"].map { URL(fileURLWithPath: $0, isDirectory: true) } ?? example.appendingPathComponent("project")
let captured = try ContentMemoryFileTree.capture(project)
let store = ContentStore(files: captured)
let fromFiles = try EditionReader(try await store.reload())
try show("files", fromFiles)

if options["--project"] != nil {
    if let path = options["--database"] {
        let files = try await EditionRecords.capture(project: captured).capture(contentsOf: path, mode: .live).files
        let fromRows = try EditionReader(try await store.reload(files: files))
        try show("database", fromRows)
        print("same passages: \(try same(fromFiles, fromRows))")
    }
    exit(0)
}

let scratch = FileManager.default.temporaryDirectory.appendingPathComponent("reader-\(UUID().uuidString)")
try FileManager.default.createDirectory(at: scratch, withIntermediateDirectories: true)
defer { try? FileManager.default.removeItem(at: scratch) }
let path = scratch.appendingPathComponent("editions.sqlite").path
let capture = try EditionRecords.capture(project: captured)
/// The database is closed again before the captured files are loaded.
func refresh() async throws -> ContentSnapshot {
    try await store.reload(files: try await capture.capture(contentsOf: path, mode: .live).files)
}

let producer = try await EditionDatabase.open(path: path)
try await producer.commit(release: "R1", try EditionDatabase.rows(of: project))
let first = try EditionReader(try await refresh())
try show("database R1", first)
print("same passages as files: \(try same(fromFiles, first))")

for edition in first.editions {
    guard let passage = try first.passage("lamp", in: edition), let person = passage.person else { fail("lamp is missing") }
    print("\(edition)/\(passage.id): \(passage.text)\n  \(passage.source)\n  \(person.name), \(person.source)")
}
do { _ = try first.passage("lamp") } catch { print("without an edition: \(error)") }

try await producer.commit(release: "R2", [.init("DELETE FROM person WHERE person_id = 'tomas'")])
do {
    _ = try await refresh()
    fail("R2 was accepted")
} catch let failure as ContentLoadFailure {
    for error in failure.errors { print("R2 rejected: \(error)") }
}
print("still R1: \(await store.current === first.snapshot)")

try await producer.commit(release: "R3", [.person("tomas", "Tomás Reed-Varn", source: "https://example.org/harrow-quay/people/#tomas")])
let third = try EditionReader(try await refresh())
await producer.close()
print("R3: \(try third.passage("answer", in: "en")?.person?.name ?? "-")")
print("R1, kept by a reader: \(try first.passage("answer", in: "en")?.person?.name ?? "-")")
