import ContentCollections
import Foundation
import PreparedArticle
import Testing

/// `Examples/Blog/content` as text, with some files replaced or removed.
private func files(_ changes: [String: String] = [:], removing: [String] = []) throws -> [String: String] {
    var files: [String: String] = [:]
    let enumerator = FileManager.default.enumerator(atPath: BlogProject.root.path)
    while let path = enumerator?.nextObject() as? String {
        let url = BlogProject.root.appendingPathComponent(path)
        var isDirectory: ObjCBool = false
        if FileManager.default.fileExists(atPath: url.path, isDirectory: &isDirectory), !isDirectory.boolValue {
            files[path] = try String(contentsOf: url, encoding: .utf8)
        }
    }
    for path in removing { files[path] = nil }
    for (path, text) in changes { files[path] = text }
    return files
}

private func store(_ changes: [String: String] = [:], removing: [String] = []) throws -> ContentStore {
    ContentStore(files: try ContentMemoryFileTree(texts: try files(changes, removing: removing)), formats: BlogProject.formats)
}

private func failure(_ changes: [String: String]) async throws -> ContentLoadFailure? {
    do { _ = try await store(changes).reload(); Issue.record("expected the load to fail"); return nil }
    catch let failure as ContentLoadFailure { return failure }
}

private func post(_ title: String, _ date: String, author: String = "ada", rest: String = "") -> String {
    "---\ntitle: \(title)\ndate: \(date)\nauthor: \(author)\n\(rest)---\n\(title) body.\n"
}

@Suite struct PreparedArticleTests {
    @Test func baseStaysUnchanged() async throws {
        let snapshot = try await store().reload()
        var manifest = try files()["content.json"]!
        let start = try #require(manifest.range(of: "\"materializations\"")), end = try #require(manifest.range(of: "\"materializationLimits\""))
        manifest.removeSubrange(start.lowerBound..<end.lowerBound)
        manifest = manifest.replacingOccurrences(of: "\"from\": \"articles\"", with: "\"from\": \"posts\"")
        let plain = try await store(["content.json": manifest]).reload()
        #expect(!plain.collectionNames.contains("articles"))

        let posts = try snapshot.records("posts"), articles = try snapshot.records("articles")
        #expect(try posts.map(\.data) == plain.records("posts").map(\.data))
        // One article for each post, drafts included, with the post's identity, body and origin.
        #expect(articles.map(\.id) == posts.map(\.id) && articles.count == 3)
        #expect(articles.map(\.body) == posts.map(\.body) && articles.map(\.location) == posts.map(\.location))
    }

    /// Swift and Liquid read the same record. A missing website and an explicit null differ in `authors` and become
    /// the same null in `articles`, because the transform reads `$author.website`.
    @Test func typedAndRendered() async throws {
        let snapshot = try await store([
            "schemas/author.schema.json": try files()["schemas/author.schema.json"]!
                .replacingOccurrences(of: "\"website\": { \"type\": \"string\" }", with: "\"website\": { \"type\": [\"string\", \"null\"] }"),
            "authors/null.yaml": "slug: nobody\nname: No Website\nwebsite: null\n",
            "posts/hello.md": post("Many", "2026-11-04", author: "grace", rest: "tags: [content, swift]\n"),
            "posts/views.md": post("Missing", "2026-11-03", rest: "tags: []\n"),
            "posts/release.md": post("Explicit", "2026-11-02", author: "nobody"),
        ]).reload()
        #expect(try snapshot.entry("authors", id: "ada")?.value(at: "/website") == .absent)
        #expect(try snapshot.entry("authors", id: "nobody")?.value(at: "/website") == .null)
        for id in ["views", "release"] { #expect(try snapshot.entry("articles", id: id)?.value(at: "/authorURL") == .null) }

        let articles = try snapshot.view("publishedArticles").entries.map { try $0.decode(Article.self) }
        #expect(articles == [
            Article(headline: "Many", date: "2026-11-04", authorName: "Grace Hopper", authorURL: "https://example.org/grace", tagLabels: ["Content", "Swift"], draft: false, tagCount: 2),
            Article(headline: "Missing", date: "2026-11-03", authorName: "Ada Lovelace", authorURL: nil, tagLabels: [], draft: false, tagCount: 0),
            Article(headline: "Explicit", date: "2026-11-02", authorName: "No Website", authorURL: nil, tagLabels: [], draft: false, tagCount: 0),
        ])
        let html = try await ArticleCards.render(snapshot)
        let lines = html.split(separator: "\n").filter { $0.hasPrefix("<p>Prepared headline;") }
        #expect(lines == [
            "<p>Prepared headline; 2026-11-04; by Grace Hopper (<a href=\"https://example.org/grace\">site</a>); tags=Content, Swift; count=2</p>",
            "<p>Prepared headline; 2026-11-03; by Ada Lovelace; tags=; count=0</p>",
            "<p>Prepared headline; 2026-11-02; by No Website; tags=; count=0</p>",
        ])
    }

    @Test func annotationsWithoutRecords() async throws {
        let empty = try await store(["content.json": try files()["content.json"]!.replacingOccurrences(
                                        of: "{ \"directory\": \"posts\", \"matching\": \"*.md\" }", with: "{ \"directory\": \"posts\", \"matching\": \"*.md\", \"optional\": true }")],
                                    removing: ["posts/hello.md", "posts/release.md", "posts/views.md"]).reload()
        #expect(try empty.records("articles").isEmpty)
        #expect(try empty.annotations(in: "articles")["headline"]?.title == "Prepared headline")
        #expect(try empty.annotations(in: "articles")["title"]?.title == nil)
        #expect(try await ArticleCards.render(empty).isEmpty)
    }

    /// Views run on prepared records that passed their schema, so they can use fields no post has.
    @Test func viewsOverPreparedRecords() async throws {
        let manifest = try files()["content.json"]!.replacingOccurrences(of: "\"views\": {", with: """
            "views": {
              "byLabel": { "from": "articles", "groupBy": "/tagLabels/*", "groupOrder": "key",
                "filter": { "equals": { "pointer": "/draft", "value": false, "ifMissing": "exclude" } },
                "sort": [{ "pointer": "/tagCount", "order": "descending" }, { "pointer": "/headline", "order": "ascending" }] },
            """)
        let view = try await store(["content.json": manifest]).reload().view("byLabel")
        #expect(view.entries.map(\.id) == ["hello", "views"])
        #expect(view.groups?.map(\.key) == ["Content", "Swift"])
        #expect(view.groups?.map { $0.entries.map(\.id) } == [["hello", "views"], ["hello"]])
    }

    @Test func baseErrorsComeFirst() async throws {
        // This transform would hide both mistakes: it ignores the author and never fails.
        let hiding = "{headline:.title, date:.date, authorName:\"?\", authorURL:null, tagLabels:[], draft:.draft, tagCount:0}"
        let missing = try #require(try await failure(["transforms/article.jq": hiding, "posts/hello.md": post("X", "2026-11-01", author: "nobody")]))
        #expect(missing.errors.map(\.code) == [.danglingReference] && missing.errors[0].pointer == "/author")
        #expect(missing.errors[0].collection == "posts" && missing.errors[0].location?.file == "posts/hello.md")
        let duplicate = try #require(try await failure(["transforms/article.jq": hiding, "authors/copy.yaml": "slug: ada\nname: Copy\n"]))
        #expect(duplicate.errors.contains { $0.code == .duplicateID } && duplicate.errors.allSatisfy { $0.collection != "articles" })
    }

    @Test func malformedResultIsNotPublished() async throws {
        let live = try store(), first = try await live.reload()
        let broken = try files()["transforms/article.jq"]!.replacingOccurrences(of: "draft:.draft", with: "draft:(if .draft then \"yes\" else false end)")
        do {
            _ = try await live.reload(files: try ContentMemoryFileTree(texts: try files(["transforms/article.jq": broken])))
            Issue.record("the output does not match its schema")
        } catch let failure as ContentLoadFailure {
            let error = try #require(failure.errors.first)
            #expect(error.collection == "articles" && error.pointer == "/draft" && error.schemaLocation == "/properties/draft/type")
            #expect(error.location?.file == "posts/release.md" && error.message.contains("prepared from 'posts' entry 'release'"))
        }
        #expect(await live.current === first)
    }
}
