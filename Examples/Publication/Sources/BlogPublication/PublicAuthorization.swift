import ContentCollections
import JSON
import PublicationControl

/// Which records of the editorial project may be public.
///
/// The rule is positive: a record is listed only if its flags say so exactly. A post needs `draft: false`
/// (the manifest's default supplies it), and no record may carry a `withdrawn` value other than `false`.
/// Any other value, including one of the wrong kind, keeps the record private.
public struct PublicAuthorization: PublicationAuthorization, Equatable {
    public let posts: Set<JSONKey>
    public let authors: Set<JSONKey>
    public let tags: Set<JSONKey>

    public init(posts: Set<JSONKey>, authors: Set<JSONKey>, tags: Set<JSONKey>) {
        self.posts = posts; self.authors = authors; self.tags = tags
    }

    /// Whether everything `other` contains is also allowed here.
    public func covers(_ other: PublicAuthorization) -> Bool {
        other.posts.isSubset(of: posts) && other.authors.isSubset(of: authors) && other.tags.isSubset(of: tags)
    }

    /// Reads only the flags, with the project's own sources, formats, IDs and defaults.
    ///
    /// Schemas, references, transforms and views are left out, so a mistake in one of those does not hide which
    /// records are allowed. If a file that holds a flag cannot be read or decoded, this throws: then nobody
    /// knows whether something was withdrawn.
    public static func read(_ files: any ContentFileTree, formats: ContentFormatRegistry) async throws -> PublicAuthorization {
        let project = try ContentConfiguration.manifest(files: files, formats: formats)
        let flagged = project.collections.filter { ["posts", "authors", "tags"].contains($0.name) }.map { collection in
            var collection = collection
            collection.schema = AnyObjectSchema.path
            collection.references = []
            return collection
        }
        let snapshot = try await ContentLoader(
            files: AnyObjectSchema(base: files),
            configuration: ContentConfiguration(collections: flagged, limits: project.limits)).load()
        return PublicAuthorization(posts: try ids("posts", in: snapshot) { try isFalse($0, "/draft") },
                                   authors: try ids("authors", in: snapshot), tags: try ids("tags", in: snapshot))
    }

    private static func ids(_ collection: String, in snapshot: ContentSnapshot,
                            where rule: (ContentEntry) throws -> Bool = { _ in true }) throws -> Set<JSONKey> {
        var ids = Set<JSONKey>()
        for entry in try snapshot.records(collection) {
            guard let id = entry.id, try rule(entry) else { continue }
            guard try entry.value(at: "/withdrawn") == .absent || isFalse(entry, "/withdrawn") else { continue }
            ids.insert(JSONKey(id))
        }
        return ids
    }

    private static func isFalse(_ entry: ContentEntry, _ pointer: String) throws -> Bool {
        try entry.value(at: pointer) == .value(.boolean(false))
    }
}

/// The base tree plus one schema that accepts every object, for reading flags alone.
private struct AnyObjectSchema: ContentFileTree {
    static let path = "publication-flags.schema.json"
    let base: any ContentFileTree
    func entries(inDirectory path: [String], maximumEntries: Int) throws -> [ContentFileTreeEntry] {
        try base.entries(inDirectory: path, maximumEntries: maximumEntries)
    }
    func readFile(at path: [String], maximum: Int) throws -> [UInt8] {
        if path == [Self.path] { return Array(#"{"$schema":"https://json-schema.org/draft/2020-12/schema","type":"object"}"#.utf8) }
        return try base.readFile(at: path, maximum: maximum)
    }
}
