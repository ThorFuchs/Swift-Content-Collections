// Compiled only with the `Liquid` package trait (on by default); see ADR 0021.
#if Liquid
import ContentCollections
import ContentCollectionsLiquid
import ContentCollectionsMarkdown
import ContentCollectionsYAML
import Foundation
import Liquid
import Testing

private let schema = #"{"$schema":"https://json-schema.org/draft/2020-12/schema","type":"object","required":["title"],"properties":{"title":{"type":"string"},"group":{"type":"string"},"body":{"type":"string"}}}"#
private let markdownA = "# Heading\n\nParagraph *emphasis* and [link](https://example.com).\n\n- One\n- Two\n\n```swift\nlet x = 1\n```\n"
private let markdownB = "A different **body**.\n"
private let htmlA = "<h1>Heading</h1>\n<p>Paragraph <em>emphasis</em> and <a href=\"https://example.com\">link</a>.</p>\n<ul>\n<li>One</li>\n<li>Two</li>\n</ul>\n<pre><code class=\"language-swift\">let x = 1\n</code></pre>\n"
private let htmlB = "<p>A different <strong>body</strong>.</p>\n"
private func sameBytes(_ lhs: String, _ rhs: String) -> Bool { lhs.utf8.elementsEqual(rhs.utf8) }
private func mdFile(_ body: String, extra: String = "") -> String { "---\ntitle: Twin\ngroup: x\n\(extra)---\n\(body)" }
private let markdownFiles = [
    "schema.json": schema,
    "articles/a.md": mdFile(markdownA),
    "articles/b.md": mdFile(markdownB),
    "articles/c.md": mdFile(""),
    "other.json": #"{"title":"Other","body":"authored"}"#,
]
private func markdownConfig(raw: Bool = false) -> ContentConfiguration {
    ContentConfiguration(collections: [
        .records("articles", sources: [.directory("articles", matching: "*.md")],
                 format: .markdown(frontmatter: .yaml, allowRawHTML: raw), schema: "schema.json", id: .none),
        .document("other", sources: [.file("other.json")], schema: "schema.json"),
    ], views: [
        .init("recent", from: "articles", sort: [.ascending("/title")]),
        .init("grouped", from: "articles", groupBy: "/group"),
    ])
}
private func trustedPolicy(_ collections: Set<String> = ["articles"]) throws -> ContentLiquid.MarkdownPolicy {
    try .init(collections: collections, identity: LiquidSystemPolicyIdentity(
        role: "scc.trusted-local-authors.v1", bytes: Array("local-author-policy-v1".utf8), context: .htmlFlowFragmentV1))
}
private func mdRender(_ source: String, _ liquid: ContentLiquid, _ environment: LiquidSystemEnvironment) async throws -> String {
    let template = try LiquidTemplate(source, extensionProfile: .closedSystemV1)
    return try await liquid.engine().render(template, environment: environment, registry: LiquidTemplateRegistry([]))
}

@Suite("Resident Markdown representations")
struct ResidentMarkdownTests {
    @Test("actual ID-less entries retain their own exact Markdown and HTML in collections and views")
    func realEntries() async throws {
        let snapshot = try await load(markdownFiles, markdownConfig())
        let entries = try snapshot.records("articles")
        #expect(entries.count == 3)
        #expect(entries.allSatisfy { $0.id == nil })
        #expect(entries[0].data == entries[1].data)
        #expect(entries[0].body?.markdown == markdownA)
        #expect(entries[1].body?.markdown == markdownB)
        #expect(entries[0].body.map { sameBytes($0.html, htmlA) } == true)
        #expect(entries[1].body.map { sameBytes($0.html, htmlB) } == true)
        #expect(entries[2].body?.markdown == "")
        #expect(entries[2].body.map { $0.html.utf8.isEmpty } == true)
        #expect(try snapshot.document("other").body == nil)
        let liquid = try ContentLiquid(snapshot: snapshot)
        let env = try liquid.residentEnvironment(markdown: trustedPolicy())
        #expect(try await mdRender("{{ collections.articles[0].body }}", liquid, env) == markdownA)
        #expect(try await mdRender("{{ collections.articles[0].body.$value }}", liquid, env) == markdownA)
        #expect(sameBytes(try await mdRender("{{ collections.articles[0].body.$html }}", liquid, env), htmlA))
        #expect(sameBytes(try await mdRender("{{ collections.articles[1].body.$html }}", liquid, env), htmlB))
        #expect(sameBytes(try await mdRender("{{ collections.articles[2].body.$html }}", liquid, env), ""))
        #expect(sameBytes(try await mdRender("{{ views.recent[0].body.$html }}", liquid, env), htmlA))
        #expect(sameBytes(try await mdRender("{{ views.grouped[0].entries[1].body.$html }}", liquid, env), htmlB))
        #expect(try await mdRender("{{ collections.articles[0].title }}|{{ collections.articles[0].source }}|{{ collections.other.body }}", liquid, env) == "Twin|articles/a.md|authored")
        #expect(sameBytes(try await mdRender("{{ collections.articles[0].content }}", liquid, env), htmlA))
        let partial = try LiquidTemplateRegistry([.init("article", .raw("{{ article.title }}|{{ article.body.$html }}"))])
        let template = try LiquidTemplate("{% render 'article' with collections.articles[0] as article %}", extensionProfile: .closedSystemV1)
        #expect(sameBytes(try await liquid.engine().render(template, environment: env, registry: partial), "Twin|" + htmlA))
        let ordinary = try await liquid.engine().render(template: "{{ collections.articles[0].content }}|{{ collections.other.body }}", context: liquid.context)
        #expect(sameBytes(ordinary, htmlA + "|authored"))
    }

    @Test("Markdown bytes, including Unicode and CRLF, survive projection")
    func sourceBytes() async throws {
        var f = markdownFiles
        let source = "# Grüße\r\n\r\nCafé ☕\r\n"
        f["articles/a.md"] = mdFile(source)
        let snapshot = try await load(f, markdownConfig())
        #expect(try snapshot.records("articles")[0].body?.markdown.utf8.elementsEqual(source.utf8) == true)
        let liquid = try ContentLiquid(snapshot: snapshot)
        let env = try liquid.residentEnvironment(markdown: trustedPolicy())
        let rendered = try await mdRender("{{ collections.articles[0].body.$value }}", liquid, env)
        #expect(rendered.utf8.elementsEqual(source.utf8))
    }

    @Test("default policy is disabled and missing body stays missing")
    func disabledAndMissing() async throws {
        var f = markdownFiles
        f["other.json"] = #"{"title":"Other"}"#
        let liquid = try ContentLiquid(snapshot: try await load(f, markdownConfig()))
        let disabled = try liquid.residentEnvironment()
        await #expect(throws: LiquidSystemError.unavailable(property: .html, state: .notAdmitted)) {
            try await mdRender("{{ collections.articles[0].body.$html }}", liquid, disabled)
        }
        let env = try liquid.residentEnvironment(markdown: trustedPolicy(["articles", "other"]))
        await #expect(throws: LiquidSystemError.unavailable(property: .html, state: .notAdmitted)) {
            try await mdRender("{{ collections.other.body.$html }}", liquid, env)
        }
        #expect(try await mdRender("{{ collections.articles[2].body.$value }}", liquid, env) == "")
        #expect(sameBytes(try await mdRender("{{ collections.articles[2].body.$html }}", liquid, env), ""))
    }

    @Test("reserved body rejects flat collision and nested keeps authored data")
    func collision() async throws {
        var f = markdownFiles
        f["articles/a.md"] = mdFile(markdownA, extra: "body: authored\n")
        let snapshot = try await load(f, markdownConfig())
        let plain = try ContentLiquid(snapshot: snapshot)
        #expect(try await plain.engine().render(template: "{{ collections.articles[0].body }}", context: plain.context) == "authored")
        let error = try #require(throws: ContentLiquidError.self) { try plain.residentEnvironment(markdown: trustedPolicy()) }
        #expect(error.collection == "articles")
        #expect(error.location?.file == "articles/a.md")
        #expect(error.pointer == "/body")
        let withoutMarkdown = try #require(throws: ContentLiquidError.self) {
            try plain.residentEnvironment(markdown: trustedPolicy(["other"]))
        }
        #expect(withoutMarkdown.collection == "other")
        #expect(withoutMarkdown.location?.file == "other.json")
        #expect(withoutMarkdown.pointer == "/body")
        let nested = try ContentLiquid(snapshot: snapshot, options: .init(projections: ["articles": .nested]))
        let env = try nested.residentEnvironment(markdown: trustedPolicy())
        #expect(sameBytes(try await mdRender("{{ collections.articles[0].data.body }}|{{ collections.articles[0].body.$html }}", nested, env), "authored|" + htmlA))
        let unselected = try plain.residentEnvironment(markdown: trustedPolicy([]))
        #expect(try await mdRender("{{ collections.articles[0].body }}", plain, unselected) == "authored")
    }

    @Test("policy rejects wrong HTML context and unprepared products fail natively")
    func policyAndProducts() async throws {
        let wrong = try LiquidSystemPolicyIdentity(role: "host.test.v1", bytes: [1], context: .htmlTextV1)
        #expect(throws: LiquidSystemEnvironment.AdmissionError.invalidRepresentationContext) {
            try ContentLiquid.MarkdownPolicy(collections: ["articles"], identity: wrong)
        }
        let empty = try LiquidSystemPolicyIdentity(role: "host.test.v1", bytes: [], context: .htmlFlowFragmentV1)
        #expect(throws: ContentLiquid.MarkdownPolicyError.emptyIdentity) {
            try ContentLiquid.MarkdownPolicy(collections: ["articles"], identity: empty)
        }
        let liquid = try ContentLiquid(snapshot: try await load(markdownFiles, markdownConfig()))
        let env = try liquid.residentEnvironment(markdown: trustedPolicy())
        let localAuthors = try ContentLiquid.MarkdownPolicy.trustedLocalAuthors(collections: ["articles"])
        #expect(localAuthors.identity.role == "scc.markdown.trusted-local-authors.v1")
        #expect(localAuthors.identity.context == .htmlFlowFragmentV1)
        #expect(!localAuthors.identity.bytes.isEmpty)
        let localEnv = try liquid.residentEnvironment(markdown: localAuthors)
        #expect(sameBytes(try await mdRender("{{ collections.articles[0].body.$html }}", liquid, localEnv), htmlA))
        for (property, source) in [(LiquidSystemProperty.plain, "{{ collections.articles[0].body.$plain }}"), (.htmlText, "{{ collections.articles[0].body.$htmlText }}")] {
            await #expect(throws: LiquidSystemError.unavailable(property: property, state: .notRequested)) { try await mdRender(source, liquid, env) }
        }
        await #expect(throws: LiquidSystemError.unavailable(property: .html, state: .notAdmitted)) {
            try await mdRender("{{ collections.articles[0].$value.body.$html }}", liquid, env)
        }
        let identity = LiquidFilter("identity") { value, _, _ in value }
        let root = try LiquidTemplate("{% assign a = collections.articles[0] | identity %}{{ a.body.$html }}", extensionProfile: .closedSystemV1)
        await #expect(throws: LiquidSystemError.unavailable(property: .html, state: .notAdmitted)) {
            try await liquid.engine(filters: [identity]).render(root, environment: env, registry: LiquidTemplateRegistry([]))
        }
    }

    @Test("raw HTML behavior remains the prepared formatter's output")
    func rawHTML() async throws {
        var f = markdownFiles
        f["articles/a.md"] = mdFile("Hi <b>there</b>\n")
        let filtered = try await load(f, markdownConfig())
        let raw = try await load(f, markdownConfig(raw: true))
        let filteredBody = try #require(try filtered.records("articles")[0].body)
        let rawBody = try #require(try raw.records("articles")[0].body)
        #expect(sameBytes(filteredBody.html, "<p>Hi <!-- raw HTML omitted -->there<!-- raw HTML omitted --></p>\n"))
        #expect(sameBytes(rawBody.html, "<p>Hi <b>there</b></p>\n"))
        let rawLiquid = try ContentLiquid(snapshot: raw)
        await #expect(throws: LiquidSystemError.unavailable(property: .html, state: .notAdmitted)) {
            try await mdRender("{{ collections.articles[0].body.$html }}", rawLiquid, rawLiquid.residentEnvironment())
        }
        for snapshot in [filtered, raw] {
            let liquid = try ContentLiquid(snapshot: snapshot)
            let env = try liquid.residentEnvironment(markdown: trustedPolicy())
            let expected = try #require(try snapshot.records("articles")[0].body?.html)
            #expect(sameBytes(try await mdRender("{{ collections.articles[0].body.$html }}", liquid, env), expected))
        }
    }

    @Test("representation slots, bytes and cancellation fail without an environment")
    func limits() async throws {
        let liquid = try ContentLiquid(snapshot: try await load(markdownFiles, markdownConfig()))
        let policy = try trustedPolicy()
        #expect(throws: LiquidSystemEnvironment.AdmissionError.limitExceeded("systemRepresentationSlots")) {
            try liquid.residentEnvironment(markdown: policy, limits: .init(representationSlots: 0))
        }
        #expect(throws: LiquidSystemEnvironment.AdmissionError.limitExceeded("systemRepresentationBytes")) {
            try liquid.residentEnvironment(markdown: policy, limits: .init(representationBytes: 0))
        }
        let task = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            return try liquid.residentEnvironment(markdown: policy)
        }
        await #expect(throws: CancellationError.self) { try await task.value }
    }
}
#endif
