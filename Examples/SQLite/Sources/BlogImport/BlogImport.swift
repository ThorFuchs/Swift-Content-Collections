import BlogRecords
import ContentCollections
import ContentDatabase
import JSON
import SQLiteContent

/// The file-based Blog project moved into a database: authors and tags as rows, every other file as a resource.
///
/// One capture returns both from the same revision. Posts stay Markdown files, because their text is not relational.
public enum BlogImport {
    /// Reads authors and tags from the database; the posts are among the resources.
    public static let capture = ContentCapture(queries: [BlogRecords.authors, BlogRecords.tags])

    /// Writes a Blog project as one revision.
    ///
    /// - Parameters:
    ///   - files: The project's files, as in `Examples/Blog/content`.
    ///   - formats: The formats its manifest names.
    public static func commit(_ files: [String: String], revision: String, to database: ContentDatabase,
                              formats: ContentFormatRegistry) async throws {
        let tree = try ContentMemoryFileTree(texts: files)
        let snapshot = try await ContentLoader(files: tree, configuration: .manifest(files: tree, formats: formats)).load()
        try await database.commit(revision: revision, files: try resources(files), changes: try authorsAndTags(snapshot))
    }

    /// The project's files without the authors and tags, and with a manifest that expects those from the queries.
    static func resources(_ files: [String: String]) throws -> [String: [UInt8]] {
        var resources = files.filter { !$0.key.hasPrefix("authors/") && !$0.key.hasPrefix("tags/") }.mapValues { Array($0.utf8) }
        for schema in ["schemas/author.schema.json", "schemas/tag.schema.json"] { resources[schema] = BlogRecords.files[schema] }
        guard case .object(let manifest)? = try files["content.json"].map({ try JSON.parse($0) }),
              case .object(var collections)? = manifest["collections"] else {
            throw ContentError(.configuration, "the project has no manifest with collections")
        }
        for query in capture.queries {
            guard case .object(let collection)? = collections[query.name] else {
                throw ContentError(.configuration, "the manifest has no collection '\(query.name)'")
            }
            collections = try replacing(query.name, in: collections, with: .object(try replacing(
                "format", in: try replacing("sources", in: collection, with: try JSON.parse(#"[{"file":"\#(query.file)"}]"#)),
                with: try JSON.parse(#"{"json":{"layout":"array"}}"#))))
        }
        resources["content.json"] = Array(try JSONWriter().write(.object(try replacing("collections", in: manifest, with: .object(collections)))))
        return resources
    }

    private static func replacing(_ key: String, in object: JSONObject, with value: JSON) throws -> JSONObject {
        try JSONObject(members: object.members.map { $0.key == JSONKey(key) ? JSONMember(key, value: value) : $0 })
    }

    /// Rows for the authors and tags of a loaded project.
    public static func authorsAndTags(_ snapshot: ContentSnapshot) throws -> [ContentDatabase.Change] {
        try snapshot.records("authors").map { author in
            .author(author.id ?? "", try string(author, "/name") ?? "", website: try string(author, "/website"),
                    email: try string(author, "/email"), withdrawn: try isTrue(author, "/withdrawn"))
        } + snapshot.records("tags").map { tag in
            .tag(tag.id ?? "", try string(tag, "/label") ?? "", withdrawn: try isTrue(tag, "/withdrawn"))
        }
    }

    /// Rows for the posts, without their bodies, for projects that keep posts in a table as well.
    public static func posts(_ snapshot: ContentSnapshot) throws -> [ContentDatabase.Change] {
        try snapshot.records("posts").map { post in
            guard case .value(let tags) = try post.value(at: "/tags") else { throw ContentError(.wrongKind, "a post needs tags") }
            return .post(post.id ?? "", try string(post, "/title") ?? "", date: try string(post, "/date") ?? "",
                         author: try string(post, "/author") ?? "", tags: try JSONWriter().writeString(tags),
                         draft: try isTrue(post, "/draft"), withdrawn: try isTrue(post, "/withdrawn"), editorNote: try string(post, "/editorNote"))
        }
    }

    private static func string(_ entry: ContentEntry, _ pointer: String) throws -> String? {
        if case .value(.string(let value)) = try entry.value(at: pointer) { value } else { nil }
    }

    private static func isTrue(_ entry: ContentEntry, _ pointer: String) throws -> Bool {
        try entry.value(at: pointer) == .value(.boolean(true))
    }
}
