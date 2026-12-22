import ContentCollections
import Foundation
import PreparedArticle

// One post on its way to a reader: validated record, prepared article, view. Then a transform that breaks its schema.
let store = ContentStore(root: BlogProject.root, formats: BlogProject.formats)
let snapshot = try await store.reload()

guard let post = try snapshot.entry("posts", id: "hello"), let article = try snapshot.entry("articles", id: "hello") else { exit(1) }
print("validated : author \(try post.value(at: "/author")), tags \(try post.value(at: "/tags"))")
let typed = try article.decode(Article.self)
print("prepared  : \(typed.headline) by \(typed.authorName), tags \(typed.tagLabels), website \(typed.authorURL ?? "none")")
print("unchanged : same ID \(article.id == post.id), same body \(article.body == post.body), same source \(article.location == post.location)")
print("annotation: posts.title is '\(try snapshot.annotations(in: "posts")["title"]?.title ?? "-")', articles.headline is '\(try snapshot.annotations(in: "articles")["headline"]?.title ?? "-")'")
print("articles  : \(try snapshot.records("articles").compactMap(\.id)) (drafts included)")
print("view      : \(try snapshot.view("publishedArticles").entries.compactMap(\.id)) (published, newest first)")

let copy = FileManager.default.temporaryDirectory.appendingPathComponent("prepared-articles-\(UUID().uuidString)")
defer { try? FileManager.default.removeItem(at: copy) }
try FileManager.default.copyItem(at: BlogProject.root, to: copy)
let editing = ContentStore(root: copy, formats: BlogProject.formats)
let good = try await editing.reload()
let transform = copy.appendingPathComponent("transforms/article.jq")
let broken = try String(contentsOf: transform, encoding: .utf8).replacingOccurrences(of: "tagCount:($tags | length)", with: "tagCount:(if .draft then \"none\" else 0 end)")
try broken.write(to: transform, atomically: true, encoding: .utf8)
do {
    _ = try await editing.reload()
    exit(1)
} catch let failure as ContentLoadFailure {
    print("rejected  : \(failure.errors[0])")
    print("active    : still the previous generation: \(await editing.current?.generation == good.generation)")
}
