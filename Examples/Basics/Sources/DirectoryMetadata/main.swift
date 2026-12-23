import ContentCollections
import ContentCollectionsMarkdown
import ContentCollectionsYAML
import Foundation
import JSON

// Directory metadata as host code: `_meta.json` files supply fields for the posts below them. The nearest directory
// wins, and the post's own frontmatter wins over every directory. The library knows nothing about this.

/// Decodes a post and adds the fields it inherits from its directories.
struct DirectoryMetadataFormat: ContentFormat {
    let base: any ContentFormat
    /// Fields of each `_meta.json`, by directory path.
    let metadata: [String: JSONObject]
    let identity: String

    /// Reads all metadata files from the tree that the load will use. Their content is part of the format's identity,
    /// because the loader only hashes the files it reads itself.
    init(base: any ContentFormat, files: ContentMemoryFileTree, below root: String) throws {
        var found: [String: JSONObject] = [:], pending = [[root]], identity = "directory-metadata-v1(\(base.identity))"
        while let path = pending.popLast() {
            for entry in try files.entries(inDirectory: path, maximumEntries: 10_000).sorted(by: { $0.name < $1.name }) {
                let child = path + [entry.name]
                if entry.kind == .directory { pending.append(child) } else if entry.name == "_meta.json" {
                    let bytes = try files.readFile(at: child, maximum: 1 << 16), directory = path.joined(separator: "/")
                    guard case .object(let object) = try JSONParser().parse(Data(bytes)) else {
                        throw ContentError(.decode, "directory metadata must be an object", location: ContentLocation(file: directory + "/_meta.json"))
                    }
                    found[directory] = object
                    identity += "|\(directory.utf8.count):\(directory)=\(bytes.count):\(String(decoding: bytes, as: UTF8.self))"
                }
            }
        }
        self.base = base; metadata = found; self.identity = identity
    }

    func decode(_ bytes: [UInt8], context: ContentFormatContext) throws -> [ContentDecodedItem] {
        try base.decode(bytes, context: context).map { item in
            guard case .object(let own) = item.data else { return item }
            var members = own.members
            var directory = context.file.split(separator: "/").dropLast()
            while !directory.isEmpty {   // nearest first, so a field that is already there has precedence
                for inherited in metadata[directory.joined(separator: "/")]?.members ?? [] where !members.contains(where: { $0.key == inherited.key }) {
                    members.append(inherited)
                }
                directory.removeLast()
            }
            var item = item
            item.data = .object(try JSONObject(members: members))
            return item
        }
    }
}

func load(_ files: [String: String]) async throws -> ContentSnapshot {
    let tree = try ContentMemoryFileTree(texts: files)
    let format = try DirectoryMetadataFormat(base: .markdown(frontmatter: .yaml), files: tree, below: "posts")
    return try await ContentLoader(files: tree, configuration: ContentConfiguration(collections: [
        .records("posts", sources: [.directory("posts", matching: "**/*.md")], format: format, schema: "post.schema.json", id: .field("/title")),
    ])).load()
}

func show(_ label: String, _ snapshot: ContentSnapshot) throws {
    print(label)
    for post in try snapshot.records("posts") {
        print("  \(post.location.file): \(try JSONWriter().writeString(post.data))")
    }
}

var files = [
    "post.schema.json": """
        {"$schema":"https://json-schema.org/draft/2020-12/schema","type":"object","required":["title","section","layout"],
         "properties":{"title":{"type":"string"},"section":{"type":"string"},"layout":{"type":["string","null"]}},"additionalProperties":false}
        """,
    "posts/_meta.json": #"{"section":"blog","layout":"wide"}"#,
    "posts/first.md": "---\ntitle: First\n---\nText.\n",
    "posts/guides/_meta.json": #"{"section":"guides"}"#,
    "posts/guides/start.md": "---\ntitle: Start\n---\nText.\n",
    "posts/guides/own.md": "---\ntitle: Own\nsection: special\nlayout: null\n---\nText.\n",
    "posts/news/2026/today.md": "---\ntitle: Today\n---\nText.\n",
]
let first = try await load(files)
try show("parent, nearer directory, frontmatter:", first)

// No file existed here before, so nothing could have watched it. A full reload finds it.
files["posts/news/_meta.json"] = #"{"section":"news"}"#
let second = try await load(files)
try show("after adding posts/news/_meta.json:", second)
print("generation changed: \(first.generation != second.generation)")

files["posts/news/_meta.json"] = #"{"section":7}"#
do { _ = try await load(files); exit(1) } catch let failure as ContentLoadFailure { print("rejected: \(failure.errors[0])") }
