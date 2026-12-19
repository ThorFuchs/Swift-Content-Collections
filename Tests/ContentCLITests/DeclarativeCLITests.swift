// Compiled only with the `CLI` package trait (on by default); see ADR 0021.
#if CLI
import ContentCLI
import Foundation
import JSON
import Testing

private let declarativeCLIManifest = #"""
{"version":1,"collections":{"posts":{"mode":"records","sources":[{"file":"post.json"}],"schema":"schema.json","id":"fileStem"}},
 "materializations":{"articles":{"from":"posts","transform":"article.jq","schema":"schema.json"}},
 "views":{"publishedArticles":{"from":"articles"}}}
"""#
private let declarativeCLIFiles = ["content/content.json":declarativeCLIManifest,
    "content/schema.json":#"{"$schema":"https://json-schema.org/draft/2020-12/schema","type":"object"}"#,
    "content/post.json":#"{"price":9007199254740993.25}"#, "content/article.jq":#"{total:(.price * 2)}"#]

@Suite("Declarative materialization CLI")
struct DeclarativeCLITests {
    @Test("check, full export, collection and view export retain exact numbers")
    func commands() async throws {
        let workspace = try Workspace(declarativeCLIFiles)
        let check = await workspace.run("check", "--root", "content")
        #expect(check.code == 0 && check.stderr.isEmpty)
        #expect(check.stdout.contains("articles"))
        let full = await workspace.run("export", "--root", "content")
        let again = await workspace.run("export", "--root", "content")
        #expect(full.code == 0 && full.stderr.isEmpty && full.stdout == again.stdout)
        let expected = try JSON.parse("18014398509481986.5")
        #expect(try JSON.parse(full.stdout).value(at: JSONPointer(parsing: "/collections/articles/0/data/total")) == expected)
        let collection = await workspace.run("export", "--root", "content", "--collection", "articles")
        let view = await workspace.run("export", "--root", "content", "--view", "publishedArticles")
        #expect(collection.code == 0 && view.code == 0)
        #expect(try JSON.parse(collection.stdout).value(at: JSONPointer(parsing: "/0/data/total")) == expected)
        #expect(try JSON.parse(view.stdout).value(at: JSONPointer(parsing: "/0/data/total")) == expected)
    }

    @Test("manifest and compile failures exit 2; file, runtime and output validation failures exit 1 without replacing output")
    func failures() async throws {
        let workspace = try Workspace(declarativeCLIFiles)
        try workspace.write("output.json", "previous")
        try workspace.write("content/content.json", #"{"version":1,"collections":{},"materializations":{"a":{"from":"x","transform":4}}}"#)
        let manifest = await workspace.run("export", "--root", "content", "-o", "output.json")
        #expect(manifest.code == 2 && manifest.stdout.isEmpty && !manifest.stderr.isEmpty)
        #expect(workspace.read("output.json") == "previous")
        try workspace.write("content/content.json", declarativeCLIManifest)
        try FileManager.default.removeItem(at: workspace.url.appendingPathComponent("content/article.jq"))
        let missing = await workspace.run("export", "--root", "content", "-o", "output.json")
        #expect(missing.code == 1 && missing.stdout.isEmpty && !missing.stderr.isEmpty)
        #expect(workspace.read("output.json") == "previous")
        try Data([0xff]).write(to: workspace.url.appendingPathComponent("content/article.jq"))
        let utf8 = await workspace.run("check", "--root", "content")
        #expect(utf8.code == 1 && utf8.stdout.isEmpty && !utf8.stderr.isEmpty)
        try workspace.write("content/article.jq", "[")
        let compile = await workspace.run("check", "--root", "content")
        #expect(compile.code == 2 && compile.stdout.isEmpty && compile.stderr.contains("article.jq"))
        try workspace.write("content/article.jq", #"error("private")"#)
        let runtime = await workspace.run("export", "--root", "content", "-o", "output.json")
        #expect(runtime.code == 1 && runtime.stdout.isEmpty && !runtime.stderr.contains("private"))
        #expect(workspace.read("output.json") == "previous")
        try workspace.write("content/article.jq", #"{total:1}"#)
        try workspace.write("content/schema.json", #"{"$schema":"https://json-schema.org/draft/2020-12/schema","type":"object","required":["price"]}"#)
        let outputSchema = await workspace.run("export", "--root", "content", "-o", "output.json")
        #expect(outputSchema.code == 1 && outputSchema.stdout.isEmpty && !outputSchema.stderr.isEmpty)
        #expect(workspace.read("output.json") == "previous")
    }
}
#endif
