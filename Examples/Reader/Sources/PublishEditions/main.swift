import ContentCollections
import EditionFixture
import EditionPublication
import EditionReader
import Foundation
import PublicationControl

// Publishes A, then B step by step. A reader never sees an export that is not the announced one.
let example = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
let project = example.appendingPathComponent("project")
let root = FileManager.default.temporaryDirectory.appendingPathComponent("editions-\(UUID().uuidString)")
try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
defer { try? FileManager.default.removeItem(at: root) }

let publisher = Publisher(root: root)
let store = PublicationStore<PublishedEditions>(.directory(root))
let cache = PageCache()

func refresh(_ step: String) async throws {
    await store.refresh()
    let (output, failure) = await store.state()
    let text = try output?.passage("lamp", in: "en")?.text ?? "nothing"
    print("\(step)\n  serves \(output?.descriptor.publication ?? "-"): \(output?.internalReader.title ?? "-") / \(text)")
    if let failure { print("  refused: \(failure)") }
    _ = try await cache.page("lamp", in: "en", from: store)
}

let filesA = try Publisher.files(of: project, title: "The Lamp at Harrow Quay")
let filesB = try Publisher.files(of: project, title: "The Lamp at Harrow Quay, revised") {
    $0 == "en" && $1 == "lamp" ? "Ilse lit it at noon, to teach it the hour." : nil
}
let a = try PublicationDescriptor(publication: "A", export: "files-a", contents: filesA)
let b = try PublicationDescriptor(publication: "B", export: "files-b", contents: filesB)

try publisher.permit(["en", "de"])
try publisher.export("files-a", filesA)
try publisher.announce(a)
try await refresh("A is announced")

try publisher.export("files-b", filesB)
try await refresh("B: the export is written, the descriptor is still A")

try publisher.announce(b)
try await refresh("B is announced")

// C is announced with an export that still holds one file of A. Every schema and reference in it is valid.
var mixed = filesB
mixed["editions/en.json"] = filesA["editions/en.json"]
try publisher.export("files-c", mixed)
try publisher.announce(PublicationDescriptor(publication: "C", export: "files-c", files: b.files))
// A failed refresh keeps B only while its editions are still permitted.
try await refresh("C is announced with a file of A, the permission is unchanged")
try publisher.permit(["en"])
try await refresh("C: the German edition is withdrawn as well")
print("  pages in the cache: \(await cache.count), served: \(try await cache.page("lamp", in: "en", from: store) == nil ? "none" : "some")")

// An export is never repaired in place: the complete one gets a name of its own.
try publisher.export("files-c2", filesB)
try publisher.announce(PublicationDescriptor(publication: "C", export: "files-c2", files: b.files))
try await refresh("C is announced with a complete export")
let output = await store.current
print("  German edition: \(try output?.passage("lamp", in: "de")?.text ?? "not served")")
