import BlogPublication
import ContentCollections
import EditorialFixture
import JSON
import Testing

private func editorial(_ files: [String: String]) async throws -> ContentSnapshot {
    let tree = try ContentMemoryFileTree(texts: files)
    return try await ContentLoader(files: tree, configuration: .manifest(files: tree, formats: EditorialFixture.formats)).load()
}
private func publicBlog(_ files: [String: String]) async throws -> PublicBlog {
    let tree = try ContentMemoryFileTree(texts: files)
    return try await .load(tree, authorization: .read(tree, formats: EditorialFixture.formats), formats: EditorialFixture.formats)
}

@Suite("Public read model")
struct PublicBlogTests {
    @Test("lists, groups, IDs, references and prepared articles hold only permitted records")
    func selection() async throws {
        let blog = try await publicBlog(try EditorialFixture.files()).snapshot
        #expect(try blog.records("posts").map(\.id) == ["archive", "hello", "note-21", "note-22", "note-23", "note-24", "views"])
        #expect(try blog.view("recentPosts").entries.map(\.id) == ["note-24", "note-23", "note-22", "note-21", "views"])
        #expect(try blog.view("publishedArticles").entries.count == 7)
        // Outside the page limit, but published: reachable by ID.
        let archive = try #require(try blog.entry("posts", id: "archive"))
        #expect(try blog.entry("articles", id: "hello") != nil)
        for hidden in ["release", "withdrawn"] {
            #expect(try blog.entry("posts", id: hidden) == nil)
            #expect(try blog.entry("articles", id: hidden) == nil)
        }
        // The withdrawn tag is omitted from the post; author eve and tag release belong to private posts only.
        #expect(try blog.resolveAll(archive, at: "/tags/*").map(\.id) == ["swift"])
        #expect(try blog.resolve(archive, at: "/author")?.id == "ada")
        #expect(try blog.records("authors").map(\.id) == ["ada", "grace"])
        #expect(try blog.records("tags").map(\.id) == ["swift", "content"])
        #expect(try blog.view("postsByTag").groups?.map(\.key) == [.string("content"), .string("swift")])
        #expect(blog.collectionNames == ["posts", "authors", "tags", "articles"])
    }

    @Test("private fields, annotations, bodies and editorial paths are in the editorial snapshot and in no public output")
    func noPrivateValue() async throws {
        let files = try EditorialFixture.files()
        let full = try await editorial(files), blog = try await publicBlog(files)
        // The trusted native caller still sees everything.
        #expect(try full.records("posts").count == 9)
        #expect(try full.entry("posts", id: "hello")?.value(at: "/editorNote") == .value("PRIVATE note"))
        #expect(try full.annotations(in: "posts")["editorNote"]?.title == "PRIVATE annotation")
        #expect(try full.entry("posts", id: "release")?.body?.markdown.contains(EditorialFixture.marker) == true)

        let export = try blog.export()
        #expect(!export.contains(EditorialFixture.marker))
        #expect(!export.contains("posts/"))
        #expect(!export.contains(full.generation.hex))
        for name in blog.snapshot.collectionNames {
            #expect(try blog.snapshot.annotations(in: name).values.allSatisfy { $0.title?.contains(EditorialFixture.marker) != true })
            for entry in try blog.snapshot.records(name) {
                #expect(!String(describing: entry.data).contains(EditorialFixture.marker))
                #expect(entry.body?.markdown.contains(EditorialFixture.marker) != true)
                #expect(["posts.json", "authors.json", "tags.json"].contains(entry.location.file))
            }
        }
        // Bodies are the editorial bytes, not a second rendering.
        #expect(try blog.snapshot.entry("articles", id: "hello")?.body == full.entry("posts", id: "hello")?.body)
    }

    @Test("a post needs draft == false, and any other withdrawn value than false keeps a record private", arguments: [
        ("draft: false\n", true), ("draft: true\n", false), ("draft: \"false\"\n", false), ("draft: null\n", false),
        ("withdrawn: false\n", true), ("withdrawn: true\n", false), ("withdrawn: \"no\"\n", false), ("withdrawn: null\n", false),
    ])
    func positiveRule(flag: String, isPublic: Bool) async throws {
        var files = try EditorialFixture.blogFiles()
        files["posts/flag.md"] = EditorialFixture.post("Flag", "2026-10-01", extra: flag)
        let authorization = try await PublicAuthorization.read(try ContentMemoryFileTree(texts: files), formats: EditorialFixture.formats)
        #expect(authorization.posts.contains("flag") == isPublic)
    }

    @Test("a withdrawn required author rejects the public generation; the post is not published without it")
    func requiredRelation() async throws {
        var files = try EditorialFixture.files()
        files["authors/ada.yaml"]! += "withdrawn: true\n"
        let failure = await #expect(throws: ContentLoadFailure.self) { try await publicBlog(files) }
        #expect(failure?.errors.allSatisfy { $0.code == .danglingReference && $0.pointer == "/author" } == true)
        #expect(try await editorial(files).entry("authors", id: "ada") != nil)
    }

    @Test("equal input gives an equal public generation; a change to a private value gives the same one")
    func generation() async throws {
        var files = try EditorialFixture.files()
        let first = try await publicBlog(files)
        #expect(try await publicBlog(files).snapshot.generation == first.snapshot.generation)
        files["posts/hello.md"] = files["posts/hello.md"]!.replacingOccurrences(of: "PRIVATE note", with: "PRIVATE other note")
        let second = try await publicBlog(files)
        #expect(second.snapshot.generation == first.snapshot.generation)
        #expect(try second.export() == first.export())
    }

    @Test("author values keep absent apart from null, and exact text")
    func exactFields() async throws {
        let blog = try await publicBlog(try EditorialFixture.files()).snapshot
        #expect(try blog.entry("authors", id: "ada")?.value(at: "/website") == .absent)
        #expect(try blog.entry("authors", id: "grace")?.value(at: "/website") == .value("https://example.org/grace"))
        #expect(try blog.entry("authors", id: "ada")?.value(at: "/born") == .absent)
    }
}
