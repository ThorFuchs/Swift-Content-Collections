import BookCatalog
import ContentCollections
import Foundation
import Synchronization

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

// The app's data. In practice a database, a download or a directory; the host copies one revision per refresh.
let source = Mutex(try CatalogContent.revision1())
let host = try CatalogHost { source.withLock { $0 } }

// Revision 1: a valid generation.
let first = try await host.refresh()
show("revision 1", try CatalogPage(first))

// Revision 2: a book refers to an author that does not exist. Nothing is published.
let broken = try CatalogContent.revision2()
source.withLock { $0 = broken }
do {
    _ = try await host.refresh()
    fail("revision 2 unexpectedly loaded")
} catch let failure as ContentLoadFailure {
    print("revision 2 rejected:")
    for error in failure.errors { print("  \(error)") }
}
guard await host.store.current === first else { fail("the failed reload replaced the current snapshot") }
print("current generation unchanged after the failed reload: true")

// Revision 3: the author exists. A new generation is published; the old snapshot stays readable.
let repaired = try CatalogContent.revision3()
source.withLock { $0 = repaired }
let third = try await host.refresh()
guard await host.store.current === third, third.generation != first.generation else { fail("revision 3 was not published") }
show("revision 3", try CatalogPage(third))
show("revision 1, still readable", try CatalogPage(first))
