import ContentCollections
import ContentDatabase
import EditorialFixture
import Foundation
import SQLiteContent

// The files of Examples/Blog, stored in a database, captured from there and loaded by the unchanged loader.
let scratch = FileManager.default.temporaryDirectory.appendingPathComponent("content-sqlite-\(UUID().uuidString)")
try FileManager.default.createDirectory(at: scratch, withIntermediateDirectories: true)
defer { try? FileManager.default.removeItem(at: scratch) }
let path = scratch.appendingPathComponent("content.sqlite").path

let editor = try await ContentDatabase.open(path: path)
try await editor.commit(revision: "r1", files: try EditorialFixture.blogFiles().mapValues { Array($0.utf8) })
try await editor.commit(revision: "r1", files: ["posts/unpublished.md": Array("not authorized".utf8)], published: false)

let capture = ContentCapture()
let store = ContentStore(files: try ContentMemoryFileTree([:]), formats: EditorialFixture.formats)

func refresh(from file: String = path, mode live: Bool = true) async {
    do {
        let captured = try await capture.capture(contentsOf: file, mode: live ? .live : .immutable)
        // From here on, the database is closed. Loading and rendering work on memory.
        let snapshot = try await store.reload(files: captured.files)
        print("loaded \(captured.revision): posts \(try snapshot.records("posts").compactMap(\.id))")
    } catch {
        print("rejected: \(error)")
    }
}

await refresh()
let directory = try await ContentStore(root: EditorialFixture.blogDirectory, formats: EditorialFixture.formats).reload()
print("same generation as the directory: \(await store.current?.generation == directory.generation)")

let post = EditorialFixture.post("From the database", "2026-12-01")
try await editor.commit(revision: "r2", files: ["posts/database.md": Array(post.utf8)], removing: ["posts/release.md"])
await refresh()
let active = await store.current?.generation

// `posts` is a directory, so a file of that name makes the whole revision unusable.
try await editor.commit(revision: "r3", files: ["posts": Array("conflict".utf8)])
await refresh()
print("still serving r2: \(await store.current?.generation == active)")

try await editor.commit(revision: "r4", removing: ["posts"])
let sealed = scratch.appendingPathComponent("sealed.sqlite").path
try await editor.seal(into: sealed)
await editor.close()
await refresh(from: sealed, mode: false)
