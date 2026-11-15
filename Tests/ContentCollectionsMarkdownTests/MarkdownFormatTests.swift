import ContentCollections
import ContentCollectionsMarkdown
import Foundation
import JSON
import Testing

/// Test-only frontmatter decoder: the block between the fences is JSON. The real one comes from Swift-YAML.
struct JSONFrontmatter: ContentFrontmatterDecoder {
    var identity: String { "test-json" }
    func decode(_ text: String, firstLine: Int, context: ContentFormatContext) throws -> JSON {
        do { return try JSON.parse(text) } catch {
            throw ContentError(.decode, "frontmatter is not valid JSON", location: ContentLocation(file: context.file, line: firstLine))
        }
    }
}

/// A temporary content root for one test.
final class Content {
    let url = FileManager.default.temporaryDirectory.appendingPathComponent("scc-md-\(UUID().uuidString)")
    init(_ files: [String: [UInt8]]) throws {
        for (path, bytes) in files {
            let file = url.appendingPathComponent(path)
            try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data(bytes).write(to: file)
        }
    }
    convenience init(text files: [String: String]) throws { try self.init(files.mapValues { Array($0.utf8) }) }
    deinit { try? FileManager.default.removeItem(at: url) }

    func load(_ configuration: ContentConfiguration) async throws -> ContentSnapshot {
        try await ContentLoader(root: url, configuration: configuration).load()
    }
    func failure(_ configuration: ContentConfiguration) async throws -> ContentLoadFailure {
        do { _ = try await load(configuration) } catch let failure as ContentLoadFailure { return failure }
        Issue.record("expected the load to fail")
        throw CancellationError()
    }
}

let postSchema = #"""
{"$schema":"https://json-schema.org/draft/2020-12/schema","type":"object","required":["title"],
 "properties":{"title":{"type":"string"}}}
"""#
let objectSchema = #"{"$schema":"https://json-schema.org/draft/2020-12/schema","type":"object"}"#

func posts(_ format: MarkdownContentFormat = .markdown(frontmatter: JSONFrontmatter()), schema: String = "post.schema.json") -> ContentConfiguration {
    ContentConfiguration(collections: [
        .records("posts", sources: [.directory("posts", matching: "*.md")], format: format, schema: schema, id: .fileStem),
    ])
}

@Suite("Markdown format")
struct MarkdownFormatTests {
    @Test("frontmatter becomes validated data; the body is kept exactly and rendered by Swift-GFM")
    func basics() async throws {
        let content = try Content(text: [
            "post.schema.json": postSchema,
            "posts/hello.md": "---\n{\"title\": \"Hello\", \"n\": 1.50}\n---\n# Hello *world*\n\n| a | b |\n|---|---|\n| 1 | 2 |\n",
        ])
        let entry = try await content.load(posts()).records("posts")[0]
        #expect(entry.id == "hello")
        #expect(try entry.value(at: "/title") == .value("Hello"))
        guard case .value(.number(let n)) = try entry.value(at: "/n") else { Issue.record("expected number"); return }
        #expect(n.originalLexeme == "1.50")
        let body = try #require(entry.body)
        #expect(body.markdown == "# Hello *world*\n\n| a | b |\n|---|---|\n| 1 | 2 |\n")
        #expect(body.html.contains("<h1>Hello <em>world</em></h1>"))
        #expect(body.html.contains("<table>"))
    }

    @Test("files without frontmatter have empty data; requireFrontmatter rejects them")
    func noFrontmatter() async throws {
        let content = try Content(text: ["schema.json": objectSchema, "posts/plain.md": "Just text.\n", "posts/empty.md": "---\n\n---\nBody\n"])
        let entries = try await content.load(posts(schema: "schema.json")).records("posts")
        #expect(entries.map(\.id) == ["empty", "plain"])
        #expect(entries.allSatisfy { $0.data == .object(try! JSONObject()) })
        #expect(entries[1].body?.html == "<p>Just text.</p>\n")

        let failure = try await content.failure(posts(.markdown(frontmatter: JSONFrontmatter(), requireFrontmatter: true), schema: "schema.json"))
        #expect(failure.errors.map(\.code) == [.decode])
        #expect(failure.errors[0].location == ContentLocation(file: "posts/plain.md", line: 1))
    }

    @Test("fences: BOM, CRLF, trailing spaces and '...' close; unclosed frontmatter is a decode error")
    func fences() async throws {
        let bom: [UInt8] = [0xEF, 0xBB, 0xBF] + Array("---  \r\n{\"title\":\"BOM\"}\r\n...\r\nText\r\n".utf8)
        let content = try Content([
            "post.schema.json": Array(postSchema.utf8),
            "posts/a.md": bom,
            "posts/b.md": Array("---\n{\"title\":\"Open\"}\nno closing fence\n".utf8),
            "posts/c.md": Array("text\n---\nnot frontmatter: fence is not on line 1\n---\n".utf8),
        ])
        let failure = try await content.failure(posts())
        // b is unclosed; c has no frontmatter, so it misses the required title.
        #expect(failure.errors.map { "\($0.code.rawValue) \($0.location?.file ?? "")" } == ["decode posts/b.md", "schemaViolation posts/c.md"])
        #expect(failure.errors[0].message.contains("not closed"))

        let ok = try Content(["post.schema.json": Array(postSchema.utf8), "posts/a.md": bom])
        let entry = try await ok.load(posts()).records("posts")[0]
        #expect(try entry.value(at: "/title") == .value("BOM"))
        #expect(entry.body?.markdown == "Text\r\n")
    }

    @Test("raw HTML is filtered unless explicitly allowed; the option changes the generation")
    func rawHTML() async throws {
        let content = try Content(text: ["schema.json": objectSchema, "posts/x.md": "<script>alert(1)</script>\n\nHi <b>there</b>\n"])
        let safe = try await content.load(posts(schema: "schema.json"))
        let safeHTML = try #require(try safe.records("posts")[0].body?.html)
        #expect(!safeHTML.contains("<script>"))
        #expect(!safeHTML.contains("<b>"))

        let raw = try await content.load(posts(.markdown(frontmatter: JSONFrontmatter(), allowRawHTML: true), schema: "schema.json"))
        #expect(try raw.records("posts")[0].body?.html.contains("<b>there</b>") == true)
        #expect(raw.generation != safe.generation)
    }

    @Test("decoder errors and invalid UTF-8 are reported per file with collection and line")
    func errors() async throws {
        let content = try Content([
            "post.schema.json": Array(postSchema.utf8),
            "posts/bad.md": Array("---\n{\"title\": }\n---\nBody\n".utf8),
            "posts/binary.md": [0x2D, 0x2D, 0x2D, 0x0A, 0xFF, 0xFE, 0x0A],
            "posts/list.md": Array("---\n[1, 2]\n---\n".utf8),
        ])
        let failure = try await content.failure(posts())
        #expect(failure.errors.map { "\($0.code.rawValue) \($0.location?.file ?? ""):\($0.location?.line ?? 0)" } == [
            "decode posts/bad.md:2",
            "decode posts/binary.md:0",
            "recordNotObject posts/list.md:1",
        ])
        #expect(failure.errors.allSatisfy { $0.collection == "posts" })
    }

    @Test("manifest: markdown format with a named frontmatter decoder; bad options are configuration errors")
    func manifest() async throws {
        let registry = ContentFormatRegistry.standard.registeringMarkdown(frontmatter: ["json": JSONFrontmatter()])
        func manifest(_ format: String) -> [UInt8] {
            Array(#"""
            {"version":1,"collections":{"posts":{"mode":"records","sources":[{"directory":"posts","matching":"*.md"}],
             "format":\#(format),"schema":"post.schema.json","id":"fileStem"}}}
            """#.utf8)
        }
        let content = try Content(text: ["post.schema.json": postSchema, "posts/a.md": "---\n{\"title\":\"A\"}\n---\nBody\n"])
        let configuration = try ContentConfiguration(manifest: manifest(#"{"markdown":{"frontmatter":"json","rawHTML":false}}"#), formats: registry)
        #expect(try await content.load(configuration).records("posts")[0].body?.html == "<p>Body</p>\n")

        for (format, message) in [
            (#"{"markdown":{}}"#, "needs a 'frontmatter' option"),
            (#"{"markdown":{"frontmatter":"yaml"}}"#, "unknown frontmatter decoder 'yaml'"),
            (#"{"markdown":{"frontmatter":"json","toc":true}}"#, "unknown markdown format option 'toc'"),
            (#"{"markdown":{"frontmatter":"json","rawHTML":"yes"}}"#, "wrong type"),
            (#""markdown""#, "needs a 'frontmatter' option"),
        ] {
            let failure = try #require(throws: ContentLoadFailure.self) { try ContentConfiguration(manifest: manifest(format), formats: registry) }
            #expect(failure.errors.count == 1)
            #expect(failure.errors[0].message.contains(message), "\(format)")
            #expect(failure.errors[0].pointer == "/collections/posts/format")
        }
        let standard = try #require(throws: ContentLoadFailure.self) { try ContentConfiguration(manifest: manifest(#""markdown""#)) }
        #expect(standard.errors[0].message.contains("unknown format 'markdown'"))
    }
}
