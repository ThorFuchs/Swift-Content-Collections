import ContentCollections
import EditionFixture
import EditionPublication
import EditionReader
import Foundation
import PublicationControl

// Publishes A, then B step by step. A reader never sees the files of one with the rows of the other.
let example = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
let project = example.appendingPathComponent("project")
let root = FileManager.default.temporaryDirectory.appendingPathComponent("editions-\(UUID().uuidString)")
try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
defer { try? FileManager.default.removeItem(at: root) }
let path = root.appendingPathComponent("editions.sqlite").path

let publisher = Publisher(root: root), producer = try await EditionDatabase.open(path: path)
let store = PublicationStore<PublishedEditions>(.directory(root, database: path))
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
let filesB = try Publisher.files(of: project, title: "The Lamp at Harrow Quay, revised")
let a = try PublicationDescriptor(publication: "A", export: "files-a", databaseRevision: "rows-a", contents: filesA)
let b = try PublicationDescriptor(publication: "B", export: "files-b", databaseRevision: "rows-b", contents: filesB)

try publisher.permit(["en", "de"])
try publisher.export("files-a", filesA)
try await producer.commit(release: "rows-a", try EditionDatabase.rows(of: project))
try publisher.announce(a)
try await refresh("A is announced")

try publisher.export("files-b", filesB)
try await producer.commit(release: "rows-b", [
    .init("UPDATE passage SET body = 'Ilse lit it at noon, to teach it the hour.' WHERE edition_code = 'en' AND passage_id = 'lamp'")])
try await refresh("B: the rows are committed, the descriptor is still A")

try publisher.announce(b)
try await refresh("B is announced")

// A failed refresh keeps B only while its editions are still permitted.
try await producer.commit(release: "rows-c", [])
try await refresh("C: the rows are committed, the permission is unchanged")
try publisher.permit(["en"])
try await refresh("C: the German edition is withdrawn as well")
print("  pages in the cache: \(await cache.count), served: \(try await cache.page("lamp", in: "en", from: store) == nil ? "none" : "some")")

try publisher.announce(PublicationDescriptor(publication: "C", export: "files-b", databaseRevision: "rows-c", files: b.files))
try await refresh("C is announced")
let output = await store.current
print("  German edition: \(try output?.passage("lamp", in: "de")?.text ?? "not served")")
await producer.close()
