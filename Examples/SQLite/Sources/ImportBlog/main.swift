import BlogImport
import ContentDatabase
import EditorialFixture
import Foundation

// Writes Examples/Blog/content into a new database, for the Website example.
// Usage: swift run ImportBlog <new-database-file>
guard CommandLine.arguments.count == 2, !FileManager.default.fileExists(atPath: CommandLine.arguments[1]) else {
    FileHandle.standardError.write(Data("usage: ImportBlog <new-database-file>\n".utf8))
    exit(2)
}
let database = try await ContentDatabase.open(path: CommandLine.arguments[1])
try await BlogImport.commit(try EditorialFixture.blogFiles(), revision: "blog-1", to: database, formats: EditorialFixture.formats)
await database.close()
print("imported blog-1")
