import BlogPublication
import BlogRecords
import ContentCollections
import ContentDatabase
import Foundation
import SQLiteContent
import SQLiteSwift

// Authors, tags and posts from tables. Shows the mistake an inner join would hide.
let scratch = FileManager.default.temporaryDirectory.appendingPathComponent("content-records-\(UUID().uuidString)")
try FileManager.default.createDirectory(at: scratch, withIntermediateDirectories: true)
defer { try? FileManager.default.removeItem(at: scratch) }

let editor = try await ContentDatabase.open(path: scratch.appendingPathComponent("blog.sqlite").path)
try await editor.commit(revision: "r1", files: BlogRecords.files, changes: [
    .author("ada", "Ada Lovelace", website: "https://example.org/ada", email: "private@example.org"),
    .tag("swift", "Swift"),
    .post("0042", "An ID with leading zeros", date: "2026-11-02", author: "ada", tags: #"["swift"]"#, viewCount: 9_007_199_254_740_993),
    .post("hello", "Hello, collections", date: "2026-11-01", author: "ada"),
    .post("release", "Release plans", date: "2026-12-01", author: "ada", draft: true, editorNote: "private"),
])

let store = ContentStore(files: try ContentMemoryFileTree([:]))
func refresh() async throws {
    let captured = try await BlogRecords.capture().capture(from: editor.database)
    do {
        let snapshot = try await store.reload(files: captured.files)
        print("loaded \(captured.revision): posts \(try snapshot.records("posts").compactMap(\.id))")
    } catch let failure as ContentLoadFailure {
        print("rejected \(captured.revision): \(failure.errors[0])")
    }
}

try await refresh()
if let post = try await store.current?.entry("posts", id: "0042") { print("0042 was read \(try post.value(at: "/viewCount")) times") }

// Only the public read model may be shown to readers.
let files = try await BlogRecords.capture().capture(from: editor.database).files
let blog = try await PublicBlog.load(files, authorization: .read(files, formats: .standard), formats: .standard)
print("public posts: \(try blog.snapshot.records("posts").compactMap(\.id))")
print("private values in the public export: \(try blog.export().contains("private"))")

try await editor.commit(revision: "r2", changes: [.post("engines", "Engines", date: "2026-11-20", author: "charles")])
let joined = try await editor.database.read { (tx) throws(SQLiteError) in
    try tx.queryRaw("SELECT p.slug FROM posts p JOIN authors a ON a.slug = p.author ORDER BY p.slug").count
}
print("r2 has 4 posts; an inner join with authors finds \(joined)")
try await refresh()
print("still serving \(try await store.current?.records("posts").count ?? 0) posts")

try await editor.commit(revision: "r3", changes: [.author("charles", "Charles Babbage")])
try await refresh()
await editor.close()
