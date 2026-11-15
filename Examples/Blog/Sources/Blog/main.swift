import ContentCollections
import ContentCollectionsMarkdown
import ContentCollectionsTOML
import ContentCollectionsYAML
import Foundation

// Usage: swift run Blog [content-root]   (the root must contain content.json)
let root = CommandLine.arguments.count > 1
    ? URL(fileURLWithPath: CommandLine.arguments[1])
    : URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("../../content").standardizedFileURL

func text(_ entry: ContentEntry, _ pointer: String) throws -> String {
    if case .value(.string(let value)) = try entry.value(at: pointer) { return value }
    return "?"
}

// content.json may use the json, yaml, toml and markdown (with yaml frontmatter) formats.
let formats = ContentFormatRegistry.standard.registeringYAML().registeringTOML()
    .registeringMarkdown(frontmatter: ["yaml": .yaml])
let store = ContentStore(root: root, formats: formats)   // configuration from content.json, re-read on every reload
do {
    let snapshot = try await store.reload()
    print("# \(try text(try snapshot.document("site"), "/title"))")
    print("Recent posts:")
    for post in try snapshot.view("recentPosts").entries {
        let author = try snapshot.resolve(post, at: "/author").map { try text($0, "/name") } ?? "?"
        let tags = try snapshot.resolveAll(post, at: "/tags/*").map { try text($0, "/label") }
        print("  \(try text(post, "/date"))  \(try text(post, "/title")) — \(author) [\(tags.joined(separator: ", "))]")
        print("    \(post.body?.html.split(separator: "\n").first ?? "")")
    }
    print("By tag:")
    for group in try snapshot.view("postsByTag").groups ?? [] {
        guard case .string(let tag) = group.key else { continue }
        print("  \(tag): \(group.entries.compactMap(\.id).joined(separator: ", "))")
    }
} catch let failure as ContentLoadFailure {
    FileHandle.standardError.write(Data((failure.description + "\n").utf8))
    exit(1)
}
