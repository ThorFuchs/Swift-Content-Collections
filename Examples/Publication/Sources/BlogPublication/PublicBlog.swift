import ContentCollections
import JSON
import PublicationControl

/// The public read model: a second, complete snapshot that holds nothing but permitted records and fields.
///
/// Lists, groups, detail pages, ID lookups, references, Liquid and exports all read `snapshot`. There is no path
/// back to the editorial snapshot, because the public one was loaded from files that never contained the rest.
public struct PublicBlog: PublishedOutput {
    public typealias Source = any ContentFileTree

    public let snapshot: ContentSnapshot
    public let served: PublicAuthorization

    /// Selects from `editorial` what `authorization` allows and loads it as its own content project.
    ///
    /// - A post's author is required. If the author is not allowed, the public load fails with
    ///   `danglingReference`; the post is not published without its author.
    /// - A post's tags are optional. A tag that is not allowed is left out of the post.
    /// - An author or a tag that no public post uses stays private.
    public init(_ editorial: ContentSnapshot, authorization: PublicAuthorization) async throws {
        let posts = try editorial.records("posts").filter { $0.id.map { authorization.posts.contains(JSONKey($0)) } ?? false }
        var publicPosts: [JSON] = []
        var usedAuthors = Set<JSONKey>(), usedTags = Set<JSONKey>()
        for post in posts {
            if let author = try editorial.resolve(post, at: "/author")?.id { usedAuthors.insert(JSONKey(author)) }
            let tags = try editorial.resolveAll(post, at: "/tags/*").compactMap(\.id).filter { authorization.tags.contains(JSONKey($0)) }
            usedTags.formUnion(tags.map { JSONKey($0) })
            publicPosts.append(try PublicEntryFormat.item(post, fields: ["title", "date", "author"],
                                                          adding: [("tags", .array(tags.map { .string($0) }))]))
        }
        func related(_ collection: String, used: Set<JSONKey>, allowed: Set<JSONKey>, fields: [String]) throws -> [JSON] {
            try editorial.records(collection)
                .filter { $0.id.map { used.contains(JSONKey($0)) && allowed.contains(JSONKey($0)) } ?? false }
                .map { try PublicEntryFormat.item($0, fields: fields) }
        }
        var files = Self.schemas.mapValues { Array($0.utf8) }
        let writer = JSONWriter(options: JSONWritingOptions(numberStyle: .preserved))
        files["posts.json"] = Array(try writer.write(.array(publicPosts)))
        files["authors.json"] = Array(try writer.write(.array(
            try related("authors", used: usedAuthors, allowed: authorization.authors, fields: ["name", "website"]))))
        files["tags.json"] = Array(try writer.write(.array(
            try related("tags", used: usedTags, allowed: authorization.tags, fields: ["label"]))))
        snapshot = try await ContentLoader(files: ContentMemoryFileTree(files), configuration: Self.configuration).load()
        served = PublicAuthorization(posts: Set(try snapshot.records("posts").compactMap { $0.id.map { JSONKey($0) } }),
                                     authors: Set(try snapshot.records("authors").compactMap { $0.id.map { JSONKey($0) } }),
                                     tags: Set(try snapshot.records("tags").compactMap { $0.id.map { JSONKey($0) } }))
    }

    /// Loads the editorial project from one captured tree and derives the public blog from it.
    public static func load(_ files: any ContentFileTree, authorization: PublicAuthorization,
                            formats: ContentFormatRegistry) async throws -> PublicBlog {
        let editorial = try await ContentLoader(files: files, configuration: .manifest(files: files, formats: formats)).load()
        return try await PublicBlog(editorial, authorization: authorization)
    }

    /// Every public collection and view as one deterministic JSON document.
    ///
    /// `source` is the logical public file (`posts.json`), not the editorial path. Line and item numbers,
    /// diagnostics and the editorial generation are not exported.
    public func export() throws -> String {
        func entry(_ entry: ContentEntry) throws -> JSON {
            var members = [JSONMember("id", value: entry.id.map { .string($0) } ?? .null),
                           JSONMember("source", value: .string(entry.location.file)),
                           JSONMember("data", value: entry.data)]
            if let body = entry.body { members.append(JSONMember("html", value: .string(body.html))) }
            return .object(try JSONObject(members: members))
        }
        func ids(_ entries: [ContentEntry]) -> JSON { .array(entries.compactMap(\.id).map { .string($0) }) }
        let collections = try snapshot.collectionNames.map { name in
            JSONMember(name, value: .array(try snapshot.records(name).map(entry)))
        }
        let views = try snapshot.viewNames.map { name -> JSONMember in
            let view = try snapshot.view(name)
            guard let groups = view.groups else { return JSONMember(name, value: ids(view.entries)) }
            return JSONMember(name, value: .array(try groups.map {
                .object(try JSONObject(members: [JSONMember("key", value: $0.key), JSONMember("entries", value: ids($0.entries))]))
            }))
        }
        let document = JSON.object(try JSONObject(members: [
            JSONMember("generation", value: .string(snapshot.generation.hex)),
            JSONMember("collections", value: .object(try JSONObject(members: collections))),
            JSONMember("views", value: .object(try JSONObject(members: views))),
        ]))
        return try JSONWriter(options: JSONWritingOptions(numberStyle: .preserved)).writeString(document) + "\n"
    }

    // MARK: The public project

    /// The public collections, their references and views. The views need no draft filter: no draft reaches them.
    static let configuration = ContentConfiguration(
        collections: [
            .records("posts", sources: [.file("posts.json")], format: PublicEntryFormat(), schema: "post.schema.json",
                     id: .field("/slug"), references: ["/author": "authors", "/tags/*": "tags"]),
            .records("authors", sources: [.file("authors.json")], format: PublicEntryFormat(), schema: "author.schema.json",
                     id: .field("/slug")),
            .records("tags", sources: [.file("tags.json")], format: PublicEntryFormat(), schema: "tag.schema.json",
                     id: .field("/slug")),
        ],
        materializations: [
            .init("articles", from: "posts", transform: """
                {headline:.title, date:.date, authorName:$author.name, authorURL:$author.website,
                 tagLabels:($tags | map(.label)), tagCount:($tags | length)}
                """, schema: "article.schema.json",
                bindings: [.reference("author", at: "/author"), .reference("tags", at: "/tags/*")], executionLimits: .init()),
        ],
        views: [
            .init("publishedArticles", from: "articles", sort: [.descending("/date")]),
            .init("recentPosts", from: "posts", sort: [.descending("/date")], limit: 5),
            .init("postsByTag", from: "posts", sort: [.descending("/date")], groupBy: "/tags/*", groupOrder: .key),
        ])

    /// The schemas list every public field and refuse all others. A field that slips through the selection
    /// fails the load instead of reaching a page, and field annotations describe public fields only.
    static let schemas = [
        "post.schema.json": """
            {"$schema":"https://json-schema.org/draft/2020-12/schema","type":"object",
             "required":["slug","title","date","author","tags"],"additionalProperties":false,
             "properties":{"slug":{"type":"string"},"title":{"type":"string","title":"Article title"},
              "date":{"type":"string","pattern":"^\\\\d{4}-\\\\d{2}-\\\\d{2}$"},"author":{"type":"string"},
              "tags":{"type":"array","items":{"type":"string"},"uniqueItems":true}}}
            """,
        "author.schema.json": """
            {"$schema":"https://json-schema.org/draft/2020-12/schema","type":"object",
             "required":["slug","name"],"additionalProperties":false,
             "properties":{"slug":{"type":"string"},"name":{"type":"string"},"website":{"type":"string"}}}
            """,
        "tag.schema.json": """
            {"$schema":"https://json-schema.org/draft/2020-12/schema","type":"object",
             "required":["slug","label"],"additionalProperties":false,
             "properties":{"slug":{"type":"string"},"label":{"type":"string"}}}
            """,
        "article.schema.json": """
            {"$schema":"https://json-schema.org/draft/2020-12/schema","type":"object",
             "required":["headline","date","authorName","authorURL","tagLabels","tagCount"],"additionalProperties":false,
             "properties":{"headline":{"type":"string","title":"Prepared headline"},"date":{"type":"string"},
              "authorName":{"type":"string"},"authorURL":{"type":["string","null"]},
              "tagLabels":{"type":"array","items":{"type":"string"}},"tagCount":{"type":"integer","minimum":0}}}
            """,
    ]
}

/// The interchange between the two loads: an array of `{data, markdown, html}`.
///
/// It carries the body that the editorial load already rendered, so the public HTML is the same bytes under the
/// same Markdown options.
struct PublicEntryFormat: ContentFormat {
    let identity = "blog-publication-entry-v1"

    /// `slug` is the entry's ID; of the authored fields only those listed are copied, exactly as authored.
    static func item(_ entry: ContentEntry, fields: [String], adding extra: [(String, JSON)] = []) throws -> JSON {
        var data = [JSONMember("slug", value: .string(entry.id ?? ""))]
        for field in fields {
            if case .value(let value) = try entry.value(at: "/\(field)") { data.append(JSONMember(field, value: value)) }
            else if case .null = try entry.value(at: "/\(field)") { data.append(JSONMember(field, value: .null)) }
        }
        data += extra.map { JSONMember($0.0, value: $0.1) }
        var members = [JSONMember("data", value: .object(try JSONObject(members: data)))]
        if let body = entry.body {
            members += [JSONMember("markdown", value: .string(body.markdown)), JSONMember("html", value: .string(body.html))]
        }
        return .object(try JSONObject(members: members))
    }

    func decode(_ bytes: [UInt8], context: ContentFormatContext) throws -> [ContentDecodedItem] {
        try JSONContentFormat(layout: .array).decode(bytes, context: context).map { item in
            guard case .object(let object) = item.data, let data = object["data"] else {
                throw ContentError(.decode, "expected an entry with data", location: ContentLocation(file: context.file, index: item.index))
            }
            var body: ContentBody?
            if case .string(let markdown)? = object["markdown"], case .string(let html)? = object["html"] {
                body = ContentBody(markdown: markdown, html: html)
            }
            return ContentDecodedItem(data: data, body: body, index: item.index)
        }
    }
}
