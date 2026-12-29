import Foundation

/// The publishing side of the example: exports, the announcement and the permission, as files.
///
/// Order of a publication: write a new export, then replace `publication.json`. Until then a reader keeps what it has.
public struct Publisher: Sendable {
    public let root: URL
    public init(root: URL) { self.root = root }

    /// The files of the synthetic project with another title. `text` can replace the text of a passage, by edition and ID.
    public static func files(of project: URL, title: String, text: (String, String) -> String? = { _, _ in nil }) throws -> [String: [UInt8]] {
        var files: [String: [UInt8]] = [:]
        for path in ["content.json", "people.json", "schemas/work.schema.json", "schemas/person.schema.json",
                     "schemas/passage-en.schema.json", "schemas/passage-de.schema.json"] {
            files[path] = Array(try Data(contentsOf: project.appendingPathComponent(path)))
        }
        for edition in ["en", "de"] {
            files["editions/\(edition).json"] = try passages(in: edition, of: project) { passages in
                for index in passages.indices { passages[index].text = text(edition, passages[index].id) ?? passages[index].text }
            }
        }
        files["work.json"] = Array(#"{"title":"\#(title)","editions":["en","de"],"source":"https://example.org/harrow-quay/"}"#.utf8)
        return files
    }

    /// A passage as its file has it, decoded with Foundation and not with the library under test.
    public struct Passage: Codable, Sendable {
        public var id: String, edition: String, position: Int, text: String, person: String?, source: String
        public init(id: String, edition: String, position: Int, text: String, person: String? = nil, source: String) {
            self.id = id; self.edition = edition; self.position = position; self.text = text; self.person = person; self.source = source
        }
    }

    /// The record file of an edition after a change.
    public static func passages(in edition: String, of project: URL, _ change: (inout [Passage]) -> Void) throws -> [UInt8] {
        var passages = try JSONDecoder().decode([Passage].self, from: Data(contentsOf: project.appendingPathComponent("editions/\(edition).json")))
        change(&passages)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        return Array(try encoder.encode(passages))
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
