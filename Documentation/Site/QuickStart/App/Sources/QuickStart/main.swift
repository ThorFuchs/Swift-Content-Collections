import ContentCollections

let files = try ContentMemoryFileTree(texts: [
    "note.schema.json": #"""
        {"$schema": "https://json-schema.org/draft/2020-12/schema",
         "type": "object", "required": ["title"]}
        """#,
    "notes/hello.json": #"{"title": "Hello, snapshot"}"#,
])
let configuration = ContentConfiguration(collections: [
    .records("notes", sources: [.directory("notes")],
             schema: "note.schema.json", id: .fileStem),
])

let snapshot = try await ContentLoader(files: files, configuration: configuration).load()
for note in try snapshot.records("notes") {
    if case .value(.string(let title)) = try note.value(at: "/title") {
        print("\(note.id ?? "-"): \(title)")
    }
}
