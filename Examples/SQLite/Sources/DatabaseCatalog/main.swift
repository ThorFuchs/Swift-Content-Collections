import BookCatalog
import CatalogRecords
import ContentCollections
import ContentDatabase
import Foundation
import SQLiteContent

// The native catalog client of Examples/CoreOnly, unchanged, on top of a database. No template engine, no server.
let scratch = FileManager.default.temporaryDirectory.appendingPathComponent("catalog-\(UUID().uuidString)")
try FileManager.default.createDirectory(at: scratch, withIntermediateDirectories: true)
defer { try? FileManager.default.removeItem(at: scratch) }
let path = scratch.appendingPathComponent("catalog.sqlite").path, sealed = scratch.appendingPathComponent("r1.sqlite").path

func show(_ label: String, _ snapshot: ContentSnapshot) throws {
    let page = try CatalogPage(snapshot)
    print("\(label): \(page.title), \(page.authors.count) authors, \(page.booksByYear)")
}

let editor = try await ContentDatabase.open(path: path)
try await editor.commit(revision: "r1", files: CatalogRecords.files, changes: [
    .author("ann", "Ann Example", email: "private@example.org"), .author("bo", "Bo Sample"),
    .book("b1", "Tables and Trees", author: "ann", year: 2021, shelfNote: "private"),
    .book("b2", "Small Snapshots", author: "bo", year: 2019), .book("b3", "Atomic Updates", author: "ann", year: 2019),
])
try await editor.seal(into: sealed)
let host = try CatalogHost { try await CatalogRecords.capture.capture(contentsOf: path, mode: .live).files }

let first = try await host.refresh()
try show("r1", first)

try await editor.commit(revision: "r2", changes: [.book("b4", "Recovering Gracefully", author: "cy", year: 2020)])
do {
    _ = try await host.refresh()
    exit(1)
} catch let failure as ContentLoadFailure { print("r2 rejected: \(failure.errors[0])") }
print("still r1: \(await host.store.current === first)")

try await editor.commit(revision: "r3", changes: [.author("cy", "Cy Placeholder")])
let third = try await host.refresh()
await editor.close()
try show("r3", third)
try show("r1, kept by a reader", first)

// The sealed copy of r1 loads to the same generation as r1 did.
let again = try await ContentStore(files: try await CatalogRecords.capture.capture(contentsOf: sealed, mode: .immutable).files).reload()
print("r1, from its sealed file: same generation \(again.generation == first.generation)")
let output = try third.records("authors").map { "\($0.data)" } + third.records("books").map { "\($0.data)" }
print("private values in the output: \(output.contains { $0.contains("private") })")
