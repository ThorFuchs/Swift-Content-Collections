import ContentCollections
import Foundation

// Usage: swift run Basics [content-root]
let root = CommandLine.arguments.count > 1
    ? URL(fileURLWithPath: CommandLine.arguments[1])
    : URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("../../content").standardizedFileURL

let configuration = ContentConfiguration(collections: [
    .records("authors", sources: [.directory("authors", matching: "*.json")],
             schema: "schemas/author.schema.json", id: .field("/slug")),
    .document("site", sources: [.file("site.json")], schema: "schemas/site.schema.json"),
], limits: ContentLimits(maxVisitedEntries: 200_000, maxVisitedDirectories: 50_000,
                         maxTraversalDepth: 128))

let store = ContentStore(root: root, configuration: configuration)
do {
    let snapshot = try await store.reload()
    let site = try snapshot.document("site")
    if case .value(.string(let title)) = try site.value(at: "/title") { print("# \(title)") }
    switch try site.value(at: "/tagline") {
    case .absent: print("(no tagline field)")
    case .null: print("(tagline explicitly null)")
    case .value(let tagline): print("tagline: \(tagline)")
    }
    print("generation \(snapshot.generation.hex.prefix(12))")
    for author in try snapshot.records("authors") {
        guard case .value(.string(let name)) = try author.value(at: "/name") else { continue }  // schema guarantees a string
        let website = try author.value(at: "/website")
        print("- \(author.id ?? "?"): \(name)\(website == .absent ? "" : " (has website)")  [\(author.location)]")
    }
    let cancelledReload = Task {
        withUnsafeCurrentTask { $0?.cancel() }
        return try await store.reload()
    }
    do {
        _ = try await cancelledReload.value
        FileHandle.standardError.write(Data("cancelled reload unexpectedly succeeded\n".utf8))
        exit(1)
    } catch is CancellationError {
        guard await store.current === snapshot else {
            FileHandle.standardError.write(Data("cancelled reload replaced the snapshot\n".utf8))
            exit(1)
        }
        print("cancelled reload retained the previous snapshot")
    }
} catch let failure as ContentLoadFailure {
    FileHandle.standardError.write(Data((failure.description + "\n").utf8))
    exit(1)
}
