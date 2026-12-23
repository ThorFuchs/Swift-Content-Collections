import ContentCollections
import Foundation
import JSON

// A file that keeps its records under their IDs: {"ann": {...}, "bo": {...}}. The library reads arrays and one record
// per file. Turning keys into records is a decision about the content, so it is a small format of the host.

/// One record per member of the root object. The key is written into `field`, where `id: .field(...)` finds it.
///
/// A record that already has `field` is an error, even if the value is equal to the key. Nothing is overwritten, and the
/// file has one place that decides the ID.
struct KeyedObjectFormat: ContentFormat {
    let field: String
    /// The field is part of the identity: another field gives other records.
    var identity: String { "example-keyed-object-v1/\(field)" }

    func decode(_ bytes: [UInt8], context: ContentFormatContext) throws -> [ContentDecodedItem] {
        // The library's own JSON format parses: duplicate keys, trailing data and the load's limits are handled there.
        guard let file = try JSONContentFormat().decode(bytes, context: context).first, case .object(let root) = file.data else {
            throw ContentError(.decode, "expected an object whose keys are IDs")
        }
        return try root.members.enumerated().map { index, member in
            let line = file.lines?.line(for: [.key(member.key)])
            let location = ContentLocation(file: context.file, line: line, index: index)
            guard case .object(let record) = member.value else {
                throw ContentError(.recordNotObject, "the value of '\(member.key.string)' is not an object", location: location)
            }
            guard record.members.allSatisfy({ $0.key != JSONKey(field) }) else {
                throw ContentError(.invalidID, "'\(member.key.string)' has a field '\(field)' of its own; the key is the ID", location: location)
            }
            let id = JSONMember(JSONKey(field), value: .string(member.key.string))
            return ContentDecodedItem(data: .object(try JSONObject(members: [id] + record.members)), line: line, index: index)
        }
    }
}

let schema = #"{"$schema":"https://json-schema.org/draft/2020-12/schema","type":"object"}"#
let authorSchema = #"""
{"$schema":"https://json-schema.org/draft/2020-12/schema","type":"object","required":["slug","name"],
 "properties":{"slug":{"type":"string"},"name":{"type":"string"}},"additionalProperties":false}
"""#
let configuration = ContentConfiguration(collections: [
    .records("authors", sources: [.file("authors.json")], format: KeyedObjectFormat(field: "slug"), schema: "author.json", id: .field("/slug")),
    .records("posts", sources: [.file("posts.json")], format: .json(layout: .array), schema: "any.json", id: .field("/id"),
             references: ["/author": "authors"]),
])
func load(_ authors: String) async throws -> ContentSnapshot {
    let files = try ContentMemoryFileTree(texts: [
        "authors.json": authors, "author.json": authorSchema, "any.json": schema,
        "posts.json": #"[{"id":"p1","author":"ann"},{"id":"p2","author":"007"}]"#,
    ])
    return try await ContentLoader(files: files, configuration: configuration).load()
}

struct Author: Decodable { let slug, name: String }

let snapshot = try await load(#"""
{
  "ann": {"name": "Ann Example"},
  "007": {"name": "Bo Sample"}
}
"""#)
for entry in try snapshot.records("authors") {
    print("author \(entry.id ?? "-"): \(try entry.decode(Author.self).name), \(entry.location)")
}
for post in try snapshot.records("posts") {
    print("post \(post.id ?? "-") by \(try snapshot.resolve(post, at: "/author")?.decode(Author.self).name ?? "nobody")")
}

/// Loads a file that must be refused, and prints why.
func refused(_ label: String, _ authors: String) async throws {
    do { _ = try await load(authors) } catch let failure as ContentLoadFailure {
        print("\(label): \(failure.errors.map(\.description).joined(separator: "; "))")
        return
    }
    FileHandle.standardError.write(Data("\(label) unexpectedly loaded\n".utf8))
    exit(1)
}
try await refused("other ID inside", "{\n  \"ann\": {\"name\": \"Ann Example\"},\n  \"007\": {\"slug\": \"bo\", \"name\": \"Bo Sample\"}\n}")
try await refused("same ID inside ", "{\n  \"ann\": {\"slug\": \"ann\", \"name\": \"Ann Example\"},\n  \"007\": {\"name\": \"Bo Sample\"}\n}")
try await refused("repeated key   ", "{\n  \"ann\": {\"name\": \"Ann Example\"},\n  \"ann\": {\"name\": \"Bo Sample\"}\n}")
