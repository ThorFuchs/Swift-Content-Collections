import BlogPublication
import ContentCollections
import ContentCollectionsMarkdown
import ContentCollectionsTOML
import ContentCollectionsYAML
import DirectoryCapture
import Foundation

/// A synthetic editorial project: the shared `Examples/Blog/content` plus everything that must stay private.
///
/// Every private value contains `marker`, so a test can search a whole output for it.
public enum EditorialFixture {
    public static let marker = "PRIVATE"

    /// The formats of the Blog manifest.
    public static var formats: ContentFormatRegistry {
        .standard.registeringYAML().registeringTOML().registeringMarkdown(frontmatter: ["yaml": .yaml])
    }

    /// The unchanged public Blog content.
    public static let blogDirectory = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
        .appendingPathComponent("../../../Blog/content").standardizedFileURL

    /// Adds to the Blog: private fields, four newer posts and one older (so the page limit of five cuts off two
    /// published posts), a withdrawn post, an author and a tag that only private posts use, and a withdrawn tag.
    public static func files() throws -> [String: String] {
        var files = try blogFiles()
        files["schemas/post.schema.json"] = files["schemas/post.schema.json"]!.replacingOccurrences(
            of: "\"draft\": { \"type\": \"boolean\" },",
            with: "\"draft\": { \"type\": \"boolean\" }, \"withdrawn\": { \"type\": \"boolean\" }, \"editorNote\": { \"type\": \"string\", \"title\": \"PRIVATE annotation\" },")
        files["schemas/author.schema.json"] = files["schemas/author.schema.json"]!.replacingOccurrences(
            of: "\"born\": { \"type\": \"integer\" },",
            with: "\"born\": { \"type\": \"integer\" }, \"withdrawn\": { \"type\": \"boolean\" }, \"email\": { \"type\": \"string\" },")
        files["schemas/tag.schema.json"] = files["schemas/tag.schema.json"]!.replacingOccurrences(
            of: "\"label\": { \"type\": \"string\" } }",
            with: "\"label\": { \"type\": \"string\" }, \"withdrawn\": { \"type\": \"boolean\" } }")
        files["tags/tags.json"] = """
            [{"slug":"swift","label":"Swift"},{"slug":"content","label":"Content"},
             {"slug":"release","label":"PRIVATE release plans"},
             {"slug":"internal","label":"PRIVATE internal","withdrawn":true}]
            """
        files["authors/ada.yaml"]! += "email: PRIVATE-ada@example.org\n"
        files["authors/eve.yaml"] = "slug: eve\nname: PRIVATE Eve\n"
        files["posts/hello.md"] = files["posts/hello.md"]!.replacingOccurrences(of: "author: ada", with: "author: ada\neditorNote: PRIVATE note")
        files["posts/release.md"] = files["posts/release.md"]!.replacingOccurrences(of: "This draft", with: "PRIVATE draft")
        files["posts/archive.md"] = post("From the archive", "2026-01-15", tags: "swift, internal")
        files["posts/withdrawn.md"] = post("PRIVATE withdrawn", "2026-11-30", author: "eve", extra: "withdrawn: true\n")
        for day in 21...24 { files["posts/note-\(day).md"] = post("Note \(day)", "2026-11-\(day)", author: "grace", tags: "content") }
        return files
    }

    /// The Blog content as text, by relative path.
    public static func blogFiles() throws -> [String: String] {
        let tree = try ContentMemoryFileTree.capture(blogDirectory)
        var files: [String: String] = [:]
        var pending: [[String]] = [[]]
        while let path = pending.popLast() {
            for entry in try tree.entries(inDirectory: path, maximumEntries: .max) {
                let child = path + [entry.name]
                if entry.kind == .directory { pending.append(child) }
                else { files[child.joined(separator: "/")] = String(decoding: try tree.readFile(at: child, maximum: .max), as: UTF8.self) }
            }
        }
        return files
    }

    public static func post(_ title: String, _ date: String, author: String = "ada", tags: String = "", extra: String = "") -> String {
        "---\ntitle: \"\(title)\"\ndate: \(date)\nauthor: \(author)\ntags: [\(tags)]\n\(extra)---\n\(title) body.\n"
    }
}
