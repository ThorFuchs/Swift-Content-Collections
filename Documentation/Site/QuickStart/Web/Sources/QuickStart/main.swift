import ContentCollections
import ContentCollectionsLiquid

let files = try ContentMemoryFileTree(texts: [
    "note.schema.json": #"""
        {"$schema": "https://json-schema.org/draft/2020-12/schema",
         "type": "object", "required": ["title"]}
        """#,
    "notes/hello.json": #"{"title": "Hello, <snapshot>"}"#,
])
let configuration = ContentConfiguration(collections: [
    .records("notes", sources: [.directory("notes")],
             schema: "note.schema.json", id: .fileStem),
])

let snapshot = try await ContentLoader(files: files, configuration: configuration).load()
let liquid = try ContentLiquid(snapshot: snapshot)
let template = "{% for note in collections.notes %}<h1>{{ note.title | escape }}</h1>{% endfor %}"
print(try await liquid.engine().render(template: template, context: liquid.context))
