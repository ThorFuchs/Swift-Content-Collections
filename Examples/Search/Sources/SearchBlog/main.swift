import ContentCollections
import ContentCollectionsMarkdown
import ContentCollectionsTOML
import ContentCollectionsYAML
import ContentSearch
import Foundation
import SQLiteSwiftSearch

// Searches the posts of ../Blog. Usage: swift run SearchBlog
let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
    .appendingPathComponent("../../../Blog/content").standardizedFileURL
let formats = ContentFormatRegistry.standard.registeringYAML().registeringTOML()
    .registeringMarkdown(frontmatter: ["yaml": .yaml])
let snapshot = try await ContentStore(root: root, formats: formats).reload()

// Only published posts get into the index, so that no word of a draft can be suggested.
let posts = try snapshot.view("recentPosts").entries
let search = try await ContentSearch(posts, fields: [.text("/title", weight: 5), .text("/tags"), .body])

func show(_ text: String, filter: ContentFilter? = nil) async throws {
    var request = SQLiteSearchRequest(text)
    request.snippetLength = 6
    request.suggestionLimit = 2
    let results = try await search(request, filter: filter)
    print("\(text)\(filter.map { " where \($0)" } ?? "")")
    for hit in results {
        var snippet = (hit.snippet?.text ?? "").replacing("\n", with: " ")
        if snippet.isEmpty { snippet = "-" }
        print("  \(hit.item.id ?? "?") (\(hit.match)): \(snippet)")
    }
    for suggestion in results.suggestions { print("  \(suggestion.kind): \(suggestion.text)") }
}

try await show("collections")
try await show("frontmater")
try await show("group")
try await show("content", filter: .equals("/author", "grace", ifMissing: .exclude))
try await show("draft")
await search.close()
