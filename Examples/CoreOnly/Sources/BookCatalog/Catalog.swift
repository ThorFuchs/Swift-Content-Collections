import ContentCollections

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

/// Owns the catalog's snapshots: captures the source, reloads, and does both strictly one after the other.
///
/// `capture` returns an immutable copy of one source revision. It may suspend, for example to read a database. The
/// place in the queue is taken before the first suspension, and a refresh starts to capture only when the one before it
/// has published or failed. An older capture can therefore never reach the store after a newer one. The actor alone
/// would not ensure that: while one `refresh` awaits, another can enter.
public actor CatalogHost {
    public typealias Capture = @Sendable () async throws -> ContentMemoryFileTree

    /// The current snapshot, its history of publications and the rules for failed reloads.
    public nonisolated let store: ContentStore
    private let capture: Capture
    private var last: Task<Void, Never>?

    public init(capture: @escaping Capture) throws {
        // Every reload brings its own files, so the store's own tree stays empty.
        store = ContentStore(files: try ContentMemoryFileTree([:]))
        self.capture = capture
    }

    /// Captures one revision and publishes it. A failure or cancellation keeps the current snapshot.
    @discardableResult
    public func refresh() async throws -> ContentSnapshot {
        let previous = last
        let refresh = Task { [store, capture] in
            await previous?.value
            try Task.checkCancellation()
            return try await store.reload(files: try await capture())
        }
        last = Task { _ = await refresh.result }
        return try await withTaskCancellationHandler { try await refresh.value } onCancel: { refresh.cancel() }
    }
}
