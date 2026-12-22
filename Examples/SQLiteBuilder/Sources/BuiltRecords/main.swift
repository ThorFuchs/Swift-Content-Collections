import BlogRecords
import BuiltBlogRecords
import ContentCollections
import ContentDatabase
import Foundation
import SQLiteContent

// Loads the same database once with built and once with handwritten queries.
let scratch = FileManager.default.temporaryDirectory.appendingPathComponent("content-built-\(UUID().uuidString)")
try FileManager.default.createDirectory(at: scratch, withIntermediateDirectories: true)
defer { try? FileManager.default.removeItem(at: scratch) }

let editor = try await ContentDatabase.open(path: scratch.appendingPathComponent("blog.sqlite").path)
try await editor.commit(revision: "r1", files: BlogRecords.files, changes: [
    .author("ada", "Ada Lovelace"), .author("grace", "Grace Hopper"), .tag("swift", "Swift"),
    .post("hello", "Hello, collections", date: "2026-11-01", author: "ada", tags: #"["swift"]"#),
    .post("views", "Views", date: "2026-11-15", author: "grace"),
])

func load(_ queries: [RecordQuery]) async throws -> ContentSnapshot {
    let files = try await ContentCapture(queries: queries).capture(from: editor.database).files
    return try await ContentLoader(files: files, configuration: .manifest(files: files, formats: .standard)).load()
}

let posts = try BuiltBlogRecords.posts(from: "0000-01-01", until: "2026-12-31")
print(posts.sql)
print("bindings: \(posts.bindings.count)")
let built = try await load([try BuiltBlogRecords.authors(), BlogRecords.tags, posts])
let handwritten = try await load([BlogRecords.authors, BlogRecords.tags, BlogRecords.posts(until: "2026-12-31")])
print("posts: \(try built.records("posts").compactMap(\.id))")
print("same generation: \(built.generation == handwritten.generation)")
await editor.close()
exit(built.generation == handwritten.generation ? 0 : 1)
