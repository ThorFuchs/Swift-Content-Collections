import ContentCollections
import SQLiteContent

/// Reads the records of the project from the tables `release`, `person` and `passage`.
///
/// The database holds no files. The manifest, the schemas and `work.json` come from the host, and the queries write
/// the record files at the paths where the manifest expects them.
public enum EditionRecords {
    public static let layout = CaptureLayout(revisionSQL: "SELECT label FROM release", tables: ["release"])

    public static let people = RecordQuery(
        "people", file: "people.json",
        sql: "SELECT person_id AS id, display_name AS name, canonical_url AS source FROM person ORDER BY person_id",
        columns: [.init("id", .text), .init("name", .text), .init("source", .text)], tables: ["person"])

    /// The passages of one edition. A missing person has to be absent in the record, not `null`.
    public static func passages(in edition: String) -> RecordQuery {
        RecordQuery(
            "passages-\(edition)", file: "editions/\(edition).json",
            sql: """
                SELECT passage_id AS id, edition_code AS edition, ordinal AS position, body AS text, person_id AS person,
                       canonical_url AS source
                FROM passage WHERE edition_code = ? ORDER BY ordinal, passage_id
                """,
            bindings: [.text(Array(edition.utf8))],
            columns: [.init("id", .text), .init("edition", .text), .init("position", .integer), .init("text", .text),
                      .init("person", .text, ifNull: .omit), .init("source", .text)],
            tables: ["passage"])
    }

    /// The files of the project that are not in the database.
    public static let hostFiles = ["content.json", "work.json", "schemas/work.schema.json", "schemas/person.schema.json",
                                   "schemas/passage-en.schema.json", "schemas/passage-de.schema.json"]

    /// A capture that combines the rows with the host files of `project`.
    public static func capture(project: some ContentFileTree, limits: CaptureLimits = CaptureLimits()) throws -> ContentCapture {
        var files: [String: [UInt8]] = [:]
        for path in hostFiles {
            files[path] = try project.readFile(at: path.split(separator: "/").map(String.init), maximum: limits.maxFileBytes)
        }
        return ContentCapture(limits: limits, layout: layout, files: files,
                              queries: [people, passages(in: "en"), passages(in: "de")])
    }
}
