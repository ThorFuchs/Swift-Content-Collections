import ContentCollections
import Foundation
import PreparedArticle

let root = CommandLine.arguments.count > 1 ? URL(fileURLWithPath: CommandLine.arguments[1]) : BlogProject.root
let snapshot = try await ContentStore(root: root, formats: BlogProject.formats).reload()
print(try await ArticleCards.render(snapshot), terminator: "")
