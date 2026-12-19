import ContentCollections
import Synchronization

/// Typed models a native client decodes from validated entries. The schemas guarantee the shapes.
public struct Book: Decodable, Sendable, Equatable {
    public let id: String
    public let title: String
    public let author: String
    public let year: Int
}

public struct Author: Decodable, Sendable, Equatable {
    public let slug: String
    public let name: String
}

/// One consistent read of the catalog. Every value comes from the same immutable snapshot,
/// so a reload that happens meanwhile cannot mix two generations into one answer.
public struct CatalogPage: Sendable, Equatable {
    public let title: String
    public let authors: [Author]
    /// Book title and the resolved author's name, ordered by the `byYear` view.
    public let booksByYear: [String]
    /// The book `b2`, found by ID, with its author resolved through the declared reference.
    public let lookup: String

    public init(_ snapshot: ContentSnapshot) throws {
        guard case .value(.string(let title)) = try snapshot.document("site").value(at: "/title") else {
            throw ContentError(.wrongKind, "site title is not a string")
        }
        self.title = title
        authors = try snapshot.records("authors").map { try $0.decode(Author.self) }
        booksByYear = try snapshot.view("byYear").entries.map { entry in
            let book = try entry.decode(Book.self)
            let author = try snapshot.resolve(entry, at: "/author")?.decode(Author.self)
            return "\(book.year) \(book.title) (\(author?.name ?? "?"))"
        }
        guard let entry = try snapshot.entry("books", id: "b2"),
              let author = try snapshot.resolve(entry, at: "/author") else {
            throw ContentError(.danglingReference, "book b2 or its author is missing")
        }
        lookup = "b2: \(try entry.decode(Book.self).title) by \(try author.decode(Author.self).name)"
    }
}

/// A host-side source whose current revision can be replaced between reloads.
///
/// The tree is swapped as a whole, never file by file. This stands in for a host that owns the persistent
/// data (a directory, a database, a download) and decides when a new revision is complete. Publish only
/// between reloads: a load reads many files, and a swap in the middle of one could mix two revisions.
public final class RevisionedSource: ContentFileTree {
    private let current: Mutex<ContentMemoryFileTree>

    public init(_ tree: ContentMemoryFileTree) { current = Mutex(tree) }

    public func publish(_ tree: ContentMemoryFileTree) { current.withLock { $0 = tree } }

    public func entries(inDirectory path: [String], maximumEntries: Int) throws -> [ContentFileTreeEntry] {
        try current.withLock { $0 }.entries(inDirectory: path, maximumEntries: maximumEntries)
    }

    public func readFile(at path: [String], maximum: Int) throws -> [UInt8] {
        try current.withLock { $0 }.readFile(at: path, maximum: maximum)
    }
}
