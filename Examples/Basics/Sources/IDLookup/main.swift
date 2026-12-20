import ContentCollections
import Foundation

// How authored ID values become lookup keys (SPEC §7) and how references use the same rule (SPEC §9.1).
// The content lives in memory; run with: swift run IDLookup
let files = try ContentMemoryFileTree(texts: [
    "schema.json": #"{"$schema":"https://json-schema.org/draft/2020-12/schema","type":"object"}"#,
    "tags.json": #"[{"id":7.0,"label":"seven"},{"id":"007","label":"padded"},{"id":"e\u0301","label":"decomposed"}]"#,
    "posts.json": #"[{"slug":"a","tag":7},{"slug":"b","tag":"7"},{"slug":"c","tag":"007"},{"slug":"d","tag":"e\u0301"}]"#,
])
let configuration = ContentConfiguration(collections: [
    .records("tags", sources: [.file("tags.json")], format: .json(layout: .array), schema: "schema.json", id: .field("/id")),
    .records("posts", sources: [.file("posts.json")], format: .json(layout: .array), schema: "schema.json", id: .field("/slug"),
             references: ["/tag": "tags"]),
])
let snapshot = try await ContentLoader(files: files, configuration: configuration).load()
let tags = try snapshot.records("tags")
struct Tag: Decodable { let label: String }

/// Shows an ID with non-ASCII scalars escaped, so byte-distinct spellings are visible.
func shown(_ id: String?) -> String {
    guard let id else { return "-" }
    return "\"" + id.unicodeScalars.map { $0.isASCII ? String($0) : "\\u{\(String($0.value, radix: 16))}" }.joined() + "\""
}

print("tag IDs:", tags.map { shown($0.id) }.joined(separator: ", "))
for key in ["7", "7.0", "007", "07", "\u{00E9}", "e\u{0301}"] {
    let label = try tags[id: key].map { try $0.decode(Tag.self).label }
    print("lookup \(shown(key)) -> \(label ?? "no entry")")
}
for post in try snapshot.records("posts") {
    print("post \(shown(post.id)) /tag resolves to \(shown(try snapshot.resolve(post, at: "/tag")?.id))")
}

// 7 and "7" are the same ID, so two tags spelled that way are a duplicate, not two entries.
let clash = try ContentMemoryFileTree(texts: [
    "schema.json": #"{"$schema":"https://json-schema.org/draft/2020-12/schema","type":"object"}"#,
    "tags.json": #"[{"id":7},{"id":"7"}]"#,
])
do {
    _ = try await ContentLoader(files: clash, configuration: ContentConfiguration(collections: [configuration.collections[0]])).load()
    FileHandle.standardError.write(Data("7 and \"7\" unexpectedly coexisted\n".utf8))
    exit(1)
} catch let failure as ContentLoadFailure {
    print(failure.errors.map(\.description).joined(separator: "\n"))
}
