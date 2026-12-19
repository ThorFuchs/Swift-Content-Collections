// Compiled only with the `CLI` package trait (on by default); see ADR 0021.
#if CLI
import ContentCLI
import Foundation
import JSON
import Testing

/// Captures what a command writes to each stream.
final class Capture: @unchecked Sendable {
    private let lock = NSLock()
    private var out = "", err = ""
    var stdout: String { lock.withLock { out } }
    var stderr: String { lock.withLock { err } }
    var streams: CLIStreams {
        CLIStreams(stdout: { text in self.lock.withLock { self.out += text } },
                   stderr: { text in self.lock.withLock { self.err += text } })
    }
}

/// A temporary working directory with a content tree in `site/`.
final class Workspace {
    let url = FileManager.default.temporaryDirectory.appendingPathComponent("scc-cli-\(UUID().uuidString)")
    init(_ files: [String: String]) throws {
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        for (path, text) in files { try write(path, text) }
    }
    deinit { try? FileManager.default.removeItem(at: url) }
    func write(_ path: String, _ text: String) throws {
        let file = url.appendingPathComponent(path)
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(text.utf8).write(to: file)
    }
    func read(_ path: String) -> String? { try? String(contentsOf: url.appendingPathComponent(path), encoding: .utf8) }
    func files(in directory: String) -> [String] {
        (try? FileManager.default.contentsOfDirectory(atPath: url.appendingPathComponent(directory).path))?.sorted() ?? []
    }

    func run(_ arguments: String...) async -> (code: Int32, stdout: String, stderr: String) {
        let capture = Capture()
        let code = await ContentCLI.run(arguments, streams: capture.streams, currentDirectory: url)
        return (code, capture.stdout, capture.stderr)
    }
}

let schema = #"{"$schema":"https://json-schema.org/draft/2020-12/schema","type":"object"}"#
let anySchema = #"{"$schema":"https://json-schema.org/draft/2020-12/schema"}"#

/// One collection per format, a reference and a view.
let site: [String: String] = [
    "site/content.json": #"""
    {
      "version": 1,
      "collections": {
        "config": { "mode": "document", "sources": [{ "file": "site.toml" }], "format": "toml", "schema": "any.json" },
        "posts": {
          "mode": "records", "sources": [{ "directory": "posts", "matching": "*.md" }],
          "format": { "markdown": { "frontmatter": "yaml" } }, "schema": "object.json", "id": "fileStem",
          "references": { "/author": "authors" }
        },
        "authors": { "mode": "records", "sources": [{ "directory": "authors", "matching": "*.yaml" }], "format": "yaml", "schema": "object.json", "id": { "field": "/slug" } },
        "products": { "mode": "records", "sources": [{ "file": "products.csv" }], "format": { "csv": { "typing": "schema" } }, "schema": "product.json", "id": { "field": "/sku" } },
        "tags": { "mode": "records", "sources": [{ "file": "tags.json" }], "format": { "json": { "layout": "array" } }, "schema": "object.json", "id": { "field": "/slug" } }
      },
      "views": { "cheap": { "from": "products", "sort": [{ "pointer": "/price" }], "limit": 1 } }
    }
    """#,
    "site/any.json": anySchema,
    "site/object.json": schema,
    "site/product.json": #"{"$schema":"https://json-schema.org/draft/2020-12/schema","type":"object","properties":{"price":{"type":"number"}}}"#,
    "site/site.toml": "title = \"Site\"\nratio = 1.50\n",
    "site/posts/hello.md": "---\ntitle: Hello\nauthor: ada\n---\n# Hi\n",
    "site/authors/ada.yaml": "slug: ada\nname: Ada\n",
    "site/products.csv": "sku,price\nb,10.00\na,2.5\n",
    "site/tags.json": #"[{"slug":"swift"}]"#,
]

@Suite("swift-content check")
struct CheckTests {
    @Test("valid content: summary on stdout, nothing on stderr, exit 0")
    func valid() async throws {
        let workspace = try Workspace(site)
        let result = await workspace.run("check", "--root", "site")
        #expect(result.code == 0)
        #expect(result.stderr.isEmpty)
        #expect(result.stdout.hasPrefix("✓ Content is valid · generation "))
        let rows = result.stdout.split(separator: "\n").map { $0.split(separator: " ", omittingEmptySubsequences: true).joined(separator: " ") }
        #expect(rows.contains("products records 2 entries"))
        #expect(rows.contains("config document"))
        #expect(rows.contains("view cheap from products, 1 entry"))
        #expect(!result.stdout.contains("\u{1B}["))   // no colors when not requested
    }

    @Test("content errors: every problem as path:line lines on stderr, a summary, exit 1, empty stdout")
    func invalid() async throws {
        let workspace = try Workspace(site)
        try workspace.write("site/posts/hello.md", "---\ntitle: Hello\nauthor: linus\n---\n")
        try workspace.write("site/posts/broken.md", "---\ntitle: a\ntitle: b\n---\n")
        try workspace.write("site/products.csv", "sku,price\nb,cheap\n")
        let result = await workspace.run("check", "--root", "site")
        #expect(result.code == 1)
        #expect(result.stdout.isEmpty)
        let lines = result.stderr.split(separator: "\n").map(String.init)
        #expect(lines.count == 4)
        #expect(lines[0].hasPrefix("site/posts/broken.md:3: error: invalid YAML"))
        #expect(lines[1] == "site/posts/hello.md:1: error: no entry with ID 'linus' in collection 'authors' [danglingReference; collection posts; at /author]")
        #expect(lines[2].hasPrefix("site/products.csv:2: error: cell 'cheap' in column 'price' is not a valid number"))
        #expect(lines[3] == "✗ 3 errors in 3 files")
    }

    @Test("--format json writes one report to stdout, valid or not")
    func json() async throws {
        let workspace = try Workspace(site)
        let valid = await workspace.run("check", "--root", "site", "--format", "json")
        #expect(valid.code == 0)
        let report = try JSON.parse(valid.stdout)
        #expect(try report.value(at: JSONPointer(parsing: "/valid")) == true)
        #expect(try report.value(at: JSONPointer(parsing: "/collections/3/entries")) == 2)

        try workspace.write("site/tags.json", "[1]")
        let invalid = await workspace.run("check", "--root", "site", "--format", "json")
        #expect(invalid.code == 1)
        #expect(invalid.stderr.isEmpty)
        let errors = try JSON.parse(invalid.stdout)
        #expect(try errors.value(at: JSONPointer(parsing: "/valid")) == false)
        #expect(try errors.value(at: JSONPointer(parsing: "/errors/0/code")) == "recordNotObject")
        #expect(try errors.value(at: JSONPointer(parsing: "/errors/0/file")) == "tags.json")
        #expect(try errors.value(at: JSONPointer(parsing: "/errors/0/index")) == 0)
    }

    @Test("setup problems exit 2: missing root, missing manifest, invalid manifest, custom --config")
    func setup() async throws {
        let workspace = try Workspace(site)
        let noRoot = await workspace.run("check", "--root", "nowhere")
        #expect(noRoot.code == 2)
        #expect(noRoot.stderr.contains("content root does not exist"))
        #expect(await workspace.run("check", "--root", "site", "--config", "missing.json").code == 2)

        try workspace.write("site/bad.json", #"{"version":1,"collections":{},"colour":1}"#)
        let bad = await workspace.run("check", "--root", "site", "--config", "bad.json")
        #expect(bad.code == 2)
        #expect(bad.stderr.contains("site/bad.json:1: error: unknown key 'colour'"))

        try workspace.write("site/alt.json", #"{"version":1,"collections":{"tags":{"mode":"records","sources":[{"file":"tags.json"}],"format":{"json":{"layout":"array"}},"schema":"object.json"}}}"#)
        #expect(await workspace.run("check", "--root", "site", "--config", "alt.json").code == 0)
    }
}

@Suite("swift-content export")
struct ExportTests {
    @Test("the whole snapshot: deterministic JSON with exact numbers and source key order")
    func everything() async throws {
        let workspace = try Workspace(site)
        let first = await workspace.run("export", "--root", "site")
        #expect(first.code == 0)
        #expect(first.stderr.isEmpty)
        #expect(first.stdout == (await workspace.run("export", "--root", "site")).stdout)
        let value = try JSON.parse(first.stdout)
        guard case .object(let root) = value, case .object(let collections)? = root["collections"] else { Issue.record("shape"); return }
        #expect(root.members.map(\.key.string) == ["generation", "collections", "views"])
        #expect(collections.members.map(\.key.string) == ["config", "posts", "authors", "products", "tags"])
        #expect(first.stdout.contains(#""ratio":1.50"#))
        #expect(first.stdout.contains(#""price":10.00"#))
        #expect(first.stdout.contains(#"{"id":"hello","source":"posts/hello.md","data":{"title":"Hello","author":"ada"},"html":"<h1>Hi</h1>\u000a"}"#))
        #expect(try value.value(at: JSONPointer(parsing: "/views/cheap/0/id")) == "a")
    }

    @Test("--collection, --view and --pretty")
    func selections() async throws {
        let workspace = try Workspace(site)
        let products = await workspace.run("export", "--root", "site", "--collection", "products")
        #expect(try JSON.parse(products.stdout).value(at: JSONPointer(parsing: "/1/data/price")) == .number(try JSONNumber(parsing: "2.5")))
        let config = await workspace.run("export", "--root", "site", "--collection", "config", "--pretty")
        #expect(config.stdout.hasPrefix("{\n  \"source\": \"site.toml\","))
        let view = await workspace.run("export", "--root", "site", "--view", "cheap")
        #expect(try JSON.parse(view.stdout).value(at: JSONPointer(parsing: "/0/id")) == "a")
    }

    @Test("selection errors are usage errors (exit 2)")
    func selectionErrors() async throws {
        let workspace = try Workspace(site)
        let both = await workspace.run("export", "--root", "site", "--collection", "posts", "--view", "cheap")
        #expect(both.code == 2)
        #expect(both.stderr.contains("Use either --collection or --view"))
        let unknown = await workspace.run("export", "--root", "site", "--collection", "nope")
        #expect(unknown.code == 2)
        #expect(unknown.stderr.contains("unknownCollection"))
        #expect(await workspace.run("export", "--root", "site", "--view", "nope").code == 2)
    }

    @Test("--output replaces the file atomically, writes nothing on errors, and leaves no temporary files")
    func output() async throws {
        let workspace = try Workspace(site)
        try workspace.write("out/content.json", "old")
        let written = await workspace.run("export", "--root", "site", "--output", "out/content.json")
        #expect(written.code == 0)
        #expect(written.stdout.isEmpty)
        #expect(try JSON.parse(workspace.read("out/content.json") ?? "").value(at: JSONPointer(parsing: "/collections/tags/0/id")) == "swift")

        try workspace.write("site/tags.json", "{")
        let failed = await workspace.run("export", "--root", "site", "-o", "out/content.json")
        #expect(failed.code == 1)
        #expect(workspace.read("out/content.json")?.hasPrefix("{\"generation\"") == true)   // previous export kept

        try workspace.write("site/tags.json", #"[{"slug":"swift"}]"#)
        let missingDirectory = await workspace.run("export", "--root", "site", "--output", "nope/out.json")
        #expect(missingDirectory.code == 1)
        #expect(missingDirectory.stderr.hasPrefix("nope/out.json: error: could not write the output file"))
        #expect(workspace.files(in: "out") == ["content.json"])
    }
}

@Suite("swift-content usage")
struct UsageTests {
    @Test("help and version go to stdout with exit 0; unknown commands and options exit 2")
    func usage() async throws {
        let workspace = try Workspace([:])
        let help = await workspace.run("--help")
        #expect(help.code == 0)
        #expect(help.stdout.contains("Exit codes: 0 success, 1 content errors, 2 usage or configuration errors"))
        let exportHelp = await workspace.run("export", "--help")
        #expect(exportHelp.stdout.contains("USAGE: swift-content export"))
        #expect(exportHelp.stdout.contains("--collection <name>"))
        #expect(await workspace.run("help", "check").stdout.contains("USAGE: swift-content check"))
        #expect(await workspace.run("--version").stdout == "\(ContentCLI.version)\n")
        let typo = await workspace.run("chek")
        #expect(typo.code == 2)
        #expect(typo.stdout.isEmpty)
        #expect(await workspace.run("check", "--format", "xml").code == 2)
        #expect(await workspace.run("check", "--unknown").code == 2)
    }

    @Test("a cancelled run exits 130 and writes no output")
    func cancellation() async throws {
        let workspace = try Workspace(site)
        let url = workspace.url
        let capture = Capture()
        let task = Task {
            while !Task.isCancelled { await Task.yield() }
            return await ContentCLI.run(["export", "--root", "site", "--output", "out.json"], streams: capture.streams, currentDirectory: url)
        }
        task.cancel()
        #expect(await task.value == 130)
        #expect(capture.stdout.isEmpty)
        #expect(workspace.read("out.json") == nil)
    }
}
#endif
