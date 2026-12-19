import ContentCollections
import Foundation

// Loads the Basics content with nothing but the core product: no Liquid, no CLI.
// Usage: swift run CoreOnly [content-root]
let root = CommandLine.arguments.count > 1
    ? URL(fileURLWithPath: CommandLine.arguments[1])
    : URL(fileURLWithPath: #filePath).deletingLastPathComponent()
        .appendingPathComponent("../../../Basics/content").standardizedFileURL

let configuration = ContentConfiguration(collections: [
    .records("authors", sources: [.directory("authors", matching: "*.json")],
             schema: "schemas/author.schema.json", id: .field("/slug")),
    .document("site", sources: [.file("site.json")], schema: "schemas/site.schema.json"),
])

do {
    let snapshot = try await ContentLoader(root: root, configuration: configuration).load()
    let authors = try snapshot.records("authors")
    print("\(authors.count) authors, generation \(snapshot.generation.hex.prefix(12))")
} catch {
    FileHandle.standardError.write(Data("\(error)\n".utf8))
    exit(1)
}
