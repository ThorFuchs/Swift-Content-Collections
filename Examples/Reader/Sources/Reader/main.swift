import ContentCollections
import EditionFixture
import EditionReader
import Foundation

// Reads a small work in two editions, then follows one bad and one corrected revision of its files.
//
//   Reader                  the synthetic project next to this package
//   Reader --project DIR    only the files of DIR

func fail(_ message: String) -> Never { FileHandle.standardError.write(Data((message + "\n").utf8)); exit(1) }

func show(_ label: String, _ reader: EditionReader) throws {
    print("\(label): \(reader.title)")
    for edition in reader.editions {
        print("  \(edition): \(try reader.passages(in: edition).map(\.id).joined(separator: " "))")
    }
}

let arguments = Array(CommandLine.arguments.dropFirst())
if !arguments.isEmpty {
    guard arguments.count == 2, arguments[0] == "--project" else { fail("usage: Reader [--project DIR]") }
    try show("files", try EditionReader(try await ContentStore(root: URL(fileURLWithPath: arguments[1], isDirectory: true)).reload()))
    exit(0)
}

let project = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    .appendingPathComponent("project")
// Each revision is a complete set of files in memory.
let one = try Publisher.files(of: project, title: "The Lamp at Harrow Quay")
let store = ContentStore(files: try ContentMemoryFileTree(one))
let first = try EditionReader(try await store.reload())
try show("R1", first)

for edition in first.editions {
    guard let passage = try first.passage("lamp", in: edition), let person = passage.person else { fail("lamp is missing") }
    print("\(edition)/\(passage.id): \(passage.text)\n  \(passage.source)\n  \(person.name), \(person.source)")
}
do { _ = try first.passage("lamp") } catch { print("without an edition: \(error)") }

func people(_ others: String) -> [UInt8] {
    Array(#"[{"id":"ilse","name":"Ilse Varn","source":"https://example.org/harrow-quay/people/#ilse"}\#(others)]"#.utf8)
}
var two = one
two["people.json"] = people("")
do {
    _ = try await store.reload(files: try ContentMemoryFileTree(two))
    fail("R2 was accepted")
} catch let failure as ContentLoadFailure {
    for error in failure.errors { print("R2 rejected: \(error)") }
}
print("still R1: \(await store.current === first.snapshot)")

var three = one
three["people.json"] = people(#",{"id":"tomas","name":"Tomás Reed-Varn","source":"https://example.org/harrow-quay/people/#tomas"}"#)
let third = try EditionReader(try await store.reload(files: try ContentMemoryFileTree(three)))
print("R3: \(try third.passage("answer", in: "en")?.person?.name ?? "-")")
print("R1, kept by a reader: \(try first.passage("answer", in: "en")?.person?.name ?? "-")")
