import BlogPublication
import ContentCollections
import EditorialFixture
import PublicationControl
import Foundation
import Synchronization

// The public read model of a small editorial project, and what a failed refresh does to it.
// Usage: swift run PublicBlog [--export]
let editorial = try EditorialFixture.files()
let live = Mutex(editorial)
let store = PublicationStore(formats: EditorialFixture.formats) { try ContentMemoryFileTree(texts: live.withLock { $0 }) }

await store.refresh()
let (output, failure) = await store.state()
guard let blog = output else {
    FileHandle.standardError.write(Data("\(failure ?? "nothing loaded")\n".utf8))
    exit(1)
}
if CommandLine.arguments.contains("--export") {
    print(try blog.export(), terminator: "")
    exit(0)
}

func ids(_ entries: [ContentEntry]) -> String { entries.compactMap(\.id).joined(separator: ", ") }
func show(_ label: String) async { print("\(label): \(await store.current.map { "serving \($0.served.posts.count) posts" } ?? "nothing is served")") }

let full = try await ContentLoader(files: ContentMemoryFileTree(texts: editorial),
                                   configuration: .manifest(files: ContentMemoryFileTree(texts: editorial), formats: EditorialFixture.formats)).load()
print("editorial posts : \(ids(Array(try full.records("posts"))))")
print("public posts    : \(ids(Array(try blog.snapshot.records("posts"))))")
print("recent (limit 5): \(ids(try blog.snapshot.view("recentPosts").entries))")
print("older, by ID    : \(try blog.snapshot.entry("posts", id: "archive")?.decode(Title.self).title ?? "missing")")
print("draft, by ID    : \(try blog.snapshot.entry("posts", id: "release") == nil ? "no entry" : "LEAKED")")
print("tags of archive : editorial \(ids(try full.resolveAll(full.entry("posts", id: "archive")!, at: "/tags/*"))); public \(ids(try blog.snapshot.resolveAll(blog.snapshot.entry("posts", id: "archive")!, at: "/tags/*")))")

// A broken schema says nothing about permissions: the last good output stays.
live.withLock { $0["schemas/post.schema.json"] = "{" }
await store.refresh()
await show("broken schema, same authorization")

// The same broken schema, and a post is withdrawn: the output that still contains it must go.
live.withLock { $0["posts/archive.md"] = EditorialFixture.post("From the archive", "2026-01-15", extra: "withdrawn: true\n") }
await store.refresh()
await show("broken schema, one withdrawal    ")

live.withLock { $0["schemas/post.schema.json"] = editorial["schemas/post.schema.json"] }
await store.refresh()
await show("schema repaired                  ")

struct Title: Decodable { let title: String }
