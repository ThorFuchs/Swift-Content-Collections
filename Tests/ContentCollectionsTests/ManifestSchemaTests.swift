import ContentCollections
import Foundation
import JSON
import JSONSchema
import Testing

/// `Schemas/content.schema.json` describes the manifest grammar for editors and other tools;
/// the loader stays the authority. These tests keep both in step.
@Suite("Manifest JSON Schema")
struct ManifestSchemaTests {
    static let repository = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
        .deletingLastPathComponent().deletingLastPathComponent()

    static func schema() throws -> CompiledJSONSchema {
        let bytes = try Data(contentsOf: repository.appendingPathComponent("Schemas/content.schema.json"))
        return try JSONSchemaCompiler().compile(JSONSchemaDocument(JSON.parse(Array(bytes))))
    }

    /// The core test target links no format extensions; their names only need to resolve here.
    static let allFormatNames = ["markdown", "yaml", "toml", "csv"].reduce(ContentFormatRegistry.standard) {
        $0.registering($1) { _ in JSONContentFormat() }
    }

    static func isValid(_ text: String) throws -> Bool {
        try schema().validate(JSON.parse(Array(text.utf8))).isValid
    }

    @Test("Every committed manifest and the test manifest satisfy the schema and the loader")
    func committedManifestsAreValid() throws {
        let schema = try Self.schema()
        for path in ["Examples/Blog/content/content.json", "Examples/Blog/content/legacy-content.json",
                     "Examples/Website/content/content.json"] {
            let bytes = Array(try Data(contentsOf: Self.repository.appendingPathComponent(path)))
            #expect(try schema.validate(JSON.parse(bytes)).isValid, "\(path)")
            _ = try ContentConfiguration(manifest: bytes, file: path, formats: Self.allFormatNames)
        }
        #expect(try Self.isValid(blogManifest))
    }

    @Test("Manifests the loader rejects for their shape are rejected by the schema too")
    func structuralMistakesAreInvalid() throws {
        let collection = #""posts": {"mode": "records", "sources": [{"directory": "posts"}], "schema": "s.json"}"#
        for text in [
            #"{"collections": {\#(collection)}}"#,                                           // version missing
            #"{"version": 2, "collections": {\#(collection)}}"#,                             // wrong version
            #"{"version": 1, "collections": {\#(collection)}, "extra": true}"#,              // unknown key
            #"{"version": 1, "collections": {"posts": {"mode": "list", "sources": [{"file": "a.json"}], "schema": "s.json"}}}"#,
            #"{"version": 1, "collections": {"posts": {"mode": "records", "sources": [{"file": "a", "directory": "b"}], "schema": "s.json"}}}"#,
            #"{"version": 1, "collections": {\#(collection)}, "views": {"v": {"from": "posts", "filter": {"like": "/a"}}}}"#,
            #"{"version": 1, "collections": {\#(collection)}, "views": {"v": {"from": "posts", "filter": {"equals": {"pointer": "/a", "value": 1}}}}}"#,
            #"{"version": 1, "collections": {\#(collection)}, "formatAssertion": "yes"}"#,
        ] {
            #expect(try !Self.isValid(text), "\(text)")
            #expect(throws: ContentLoadFailure.self) { try ContentConfiguration(manifest: Array(text.utf8)) }
        }
    }

    @Test("$schema and formatAssertion are accepted by both")
    func editorKeysAreAccepted() throws {
        let text = #"""
        {"$schema": "../Schemas/content.schema.json", "version": 1, "formatAssertion": true,
         "collections": {"posts": {"mode": "records", "sources": [{"directory": "posts"}], "schema": "s.json"}}}
        """#
        #expect(try Self.isValid(text))
        let configuration = try ContentConfiguration(manifest: Array(text.utf8))
        #expect(configuration.formatAssertion)
        #expect(try !ContentConfiguration(manifest: Array(blogManifest.utf8)).formatAssertion)
    }
}

@Suite("Format assertion")
struct FormatAssertionTests {
    let schema = #"""
    {"$schema": "https://json-schema.org/draft/2020-12/schema", "type": "object",
     "properties": {"published": {"type": "string", "format": "date"}, "kind": {"type": "string", "format": "x-house-style"}}}
    """#

    func configuration(_ formatAssertion: Bool? = nil) -> ContentConfiguration {
        let collections: [ContentCollectionDefinition] = [
            .records("posts", sources: [.directory("posts", matching: "*.json")], schema: "schema.json", id: .fileStem),
        ]
        guard let formatAssertion else { return ContentConfiguration(collections: collections) }
        return ContentConfiguration(collections: collections, formatAssertion: formatAssertion)
    }

    @Test("Off by default: formats are annotations, and an explicit false keeps the generation")
    func offByDefault() async throws {
        let content = try TempContent(["schema.json": schema, "posts/a.json": #"{"published": "19.12.2026", "kind": "?"}"#])
        let implicit = try await content.load(configuration())
        let explicit = try await content.load(configuration(false))
        #expect(implicit.generation == explicit.generation)
    }

    @Test("On: a known format mismatch is a schemaViolation at its pointer; unknown formats stay annotations")
    func onAssertsKnownFormats() async throws {
        let content = try TempContent(["schema.json": schema, "posts/a.json": #"{"published": "19.12.2026", "kind": "?"}"#])
        let failure = try #require(await content.failure(configuration(true)))
        #expect(failure.errors.count == 1)
        let error = try #require(failure.errors.first)
        #expect(error.code == .schemaViolation && error.pointer == "/published")
        #expect(error.schemaLocation == "/properties/published/format")

        try content.write("posts/a.json", #"{"published": "2026-12-19", "kind": "?"}"#)
        let asserted = try await content.load(configuration(true))
        let annotated = try await content.load(configuration(false))
        #expect(asserted.generation != annotated.generation)
    }
}
