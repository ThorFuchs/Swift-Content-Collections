import BookCatalog
import ContentCollections
import Foundation

// A native Swift client: typed reads from immutable snapshots, no template engine, no server.
// Usage: swift run Catalog
func show(_ label: String, _ page: CatalogPage) {
    print("\(label): \(page.title), \(page.authors.count) authors")
    for line in page.booksByYear { print("  \(line)") }
    print("  \(page.lookup)")
}

func fail(_ message: String) -> Never {
    FileHandle.standardError.write(Data((message + "\n").utf8))
    exit(1)
}

let source = RevisionedSource(try CatalogContent.revision1())
let store = ContentStore(files: source)

// Revision 1: a valid generation.
let first = try await store.reload()
show("revision 1", try CatalogPage(first))

// Revision 2: a book refers to an author that does not exist. Nothing is published.
source.publish(try CatalogContent.revision2())
do {
    _ = try await store.reload()
    fail("revision 2 unexpectedly loaded")
} catch let failure as ContentLoadFailure {
    print("revision 2 rejected:")
    for error in failure.errors { print("  \(error)") }
}
guard await store.current === first else { fail("the failed reload replaced the current snapshot") }
print("current generation unchanged after the failed reload: true")

// Revision 3: the author exists. A new generation is published; the old snapshot stays readable.
source.publish(try CatalogContent.revision3())
let third = try await store.reload()
guard await store.current === third, third.generation != first.generation else { fail("revision 3 was not published") }
show("revision 3", try CatalogPage(third))
show("revision 1, still readable", try CatalogPage(first))
