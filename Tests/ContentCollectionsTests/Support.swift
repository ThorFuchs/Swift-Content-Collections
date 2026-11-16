import ContentCollections
import Foundation
import JSON
import Testing

/// A temporary content root populated with files for one test.
final class TempContent {
    let url: URL

    init(_ files: [String: String] = [:]) throws {
        url = FileManager.default.temporaryDirectory
            .appendingPathComponent("scc-tests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        for (path, text) in files { try write(path, text) }
    }

    deinit { try? FileManager.default.removeItem(at: url) }

    func write(_ path: String, _ text: String) throws {
        let file = url.appendingPathComponent(path)
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(text.utf8).write(to: file)
    }

    func remove(_ path: String) throws { try FileManager.default.removeItem(at: url.appendingPathComponent(path)) }

    func load(_ configuration: ContentConfiguration) async throws -> ContentSnapshot {
        try await ContentLoader(root: url, configuration: configuration).load()
    }

    /// Loads and expects a `ContentLoadFailure`; returns its errors.
    func failure(_ configuration: ContentConfiguration, sourceLocation: SourceLocation = #_sourceLocation) async -> ContentLoadFailure? {
        do {
            _ = try await load(configuration)
            Issue.record("expected the load to fail", sourceLocation: sourceLocation)
            return nil
        } catch let failure as ContentLoadFailure {
            return failure
        } catch {
            Issue.record("unexpected error \(error)", sourceLocation: sourceLocation)
            return nil
        }
    }
}

/// A permissive schema for records, and one for any document.
let objectSchema = #"{"$schema":"https://json-schema.org/draft/2020-12/schema","type":"object"}"#
let anySchema = #"{"$schema":"https://json-schema.org/draft/2020-12/schema"}"#

let authorSchema = #"""
{
  "$schema": "https://json-schema.org/draft/2020-12/schema",
  "type": "object",
  "required": ["slug", "name"],
  "properties": {
    "slug": { "type": "string" },
    "name": { "type": "string" },
    "born": { "type": "integer" }
  },
  "additionalProperties": false
}
"""#

extension ContentLoadFailure {
    var codes: [ContentError.Code] { errors.map(\.code) }
    func first(_ code: ContentError.Code) -> ContentError? { errors.first { $0.code == code } }
}

func json(_ text: String) throws -> JSON { try JSON.parse(text) }

/// A JSON object literal for tests, in the given key order.
func object(_ members: KeyValuePairs<String, JSON>) -> JSON {
    // Test-only construction of a tiny object; cannot exceed JSON limits.
    .object(try! JSONObject(members: members.map { JSONMember($0.key, value: $0.value) }))
}
