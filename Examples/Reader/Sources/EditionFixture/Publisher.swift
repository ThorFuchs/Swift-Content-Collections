import Foundation

/// The publishing side of the example: exports, the announcement and the permission, as files.
///
/// Order of a publication: write a new export, commit the rows with their release label in one transaction, and replace
/// `publication.json` last. Between the last two steps a reader finds parts that do not match, and keeps what it has.
public struct Publisher: Sendable {
    public let root: URL
    public init(root: URL) { self.root = root }

    /// The files of the synthetic project that do not come from the database, with another title.
    public static func files(of project: URL, title: String) throws -> [String: [UInt8]] {
        var files: [String: [UInt8]] = [:]
        for path in ["content.json", "schemas/work.schema.json", "schemas/person.schema.json", "schemas/passage-en.schema.json",
                     "schemas/passage-de.schema.json"] {
            files[path] = Array(try Data(contentsOf: project.appendingPathComponent(path)))
        }
        files["work.json"] = Array(#"{"title":"\#(title)","editions":["en","de"],"source":"https://example.org/harrow-quay/"}"#.utf8)
        return files
    }

    public func export(_ name: String, _ files: [String: [UInt8]]) throws {
        for (path, bytes) in files {
            let url = root.appendingPathComponent("exports").appendingPathComponent(name).appendingPathComponent(path)
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data(bytes).write(to: url)
        }
    }

    public func announce(_ descriptor: some Encodable) throws { try replace("publication.json", descriptor) }
    public func permit(_ editions: [String]) throws { try replace("permission.json", ["editions": editions]) }

    private func replace(_ name: String, _ value: some Encodable) throws {
        try JSONEncoder().encode(value).write(to: root.appendingPathComponent(name), options: .atomic)
    }
}
