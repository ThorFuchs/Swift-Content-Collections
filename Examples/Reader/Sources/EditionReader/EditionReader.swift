import ContentCollections

/// A person a passage refers to.
public struct Person: Decodable, Sendable, Equatable {
    public let id: String
    public let name: String
    public let source: String
}

/// One passage as one edition prints it.
///
/// `id` names the logical passage and is the same in every edition. `position` only orders the passages of one edition;
/// it is not an identity and can differ between editions.
public struct Passage: Sendable, Equatable {
    public let edition: String
    public let id: String
    public let position: Int
    public let text: String
    /// The public address of this passage in this edition.
    public let source: String
    public let person: Person?
}

public enum ReaderError: Error, Equatable, CustomStringConvertible {
    case unknownEdition(String)
    /// The passage exists in several editions, and their texts differ. The caller has to choose one.
    case ambiguousPassage(id: String, editions: [String])

    public var description: String {
        switch self {
        case .unknownEdition(let edition): "there is no edition '\(edition)'"
        case .ambiguousPassage(let id, let editions):
            "passage '\(id)' is in several editions (\(editions.joined(separator: ", "))); name one"
        }
    }
}

/// Reads passages from one immutable snapshot. It does not know whether files or a database supplied the content.
public struct EditionReader: Sendable {
    public let snapshot: ContentSnapshot
    public let title: String
    /// The editions of the work, in the order the work lists them.
    public let editions: [String]

    private struct Work: Decodable { let title: String, editions: [String] }
    private struct Row: Decodable { let id: String, edition: String, position: Int, text: String, source: String }

    /// Throws if the work names an edition that the project does not declare.
    public init(_ snapshot: ContentSnapshot) throws {
        let work = try snapshot.document("work").decode(Work.self)
        self.snapshot = snapshot; title = work.title; editions = work.editions
        for edition in editions { _ = try snapshot.records("passages-\(edition)") }
    }

    /// All passages of an edition in reading order.
    public func passages(in edition: String) throws -> [Passage] {
        try check(edition)
        return try snapshot.view("reading-\(edition)").entries.map(passage)
    }

    /// One passage of one edition, or nil if that edition does not have it.
    public func passage(_ id: String, in edition: String) throws -> Passage? {
        try check(edition)
        return try snapshot.entry("passages-\(edition)", id: id).map(passage)
    }

    /// A passage by its ID alone. This has an answer only while a single edition contains it.
    public func passage(_ id: String) throws -> Passage? {
        let found = try editions.compactMap { try passage(id, in: $0) }
        guard found.count <= 1 else { throw ReaderError.ambiguousPassage(id: id, editions: found.map(\.edition)) }
        return found.first
    }

    private func check(_ edition: String) throws(ReaderError) {
        guard editions.contains(edition) else { throw .unknownEdition(edition) }
    }

    private func passage(_ entry: ContentEntry) throws -> Passage {
        let row = try entry.decode(Row.self)
        return Passage(edition: row.edition, id: row.id, position: row.position, text: row.text, source: row.source,
                       person: try snapshot.resolve(entry, at: "/person")?.decode(Person.self))
    }
}
