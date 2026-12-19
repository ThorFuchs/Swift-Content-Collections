// Compiled only with the `Liquid` package trait (on by default); see ADR 0021.
#if Liquid
@testable import ContentCollectionsLiquid
import ContentCollections
import ContentCollectionsMarkdown
import ContentCollectionsYAML
import Liquid
import Testing

@Suite("Bounded Liquid projection")
struct BoundedProjectionTests {
    private func checkResidentDepth(_ snapshot: ContentSnapshot, projection: ContentLiquid.Projection,
                                    boundary: Int) throws {
        let policy = try ContentLiquid.MarkdownPolicy.trustedLocalAuthors(collections: [])
        for limit in [boundary - 1, boundary] {
            let liquid = try ContentLiquid(snapshot: snapshot, options: .init(
                projection: projection, residentProjectionLimits: .init(maxDepth: limit)))
            let builds: [(String, () throws -> Void)] = [
                ("plain", { _ = try liquid.residentEnvironment() }),
                ("empty Markdown selection", { _ = try liquid.residentEnvironment(markdown: policy) }),
                ("empty descriptor selection", { _ = try liquid.residentEnvironment(descriptors: []) }),
            ]
            for (name, build) in builds {
                if limit == boundary {
                    do { try build() }
                    catch { Issue.record("\(name) refused depth \(boundary): \(error)") }
                } else {
                    do { try build(); Issue.record("\(name) admitted depth \(boundary) with limit \(limit)") }
                    catch let error as ContentLiquidError { #expect(error.message.contains("maxDepth")) }
                    catch { Issue.record("\(name) threw an unexpected error: \(error)") }
                }
            }
        }
    }

    @Test("resident depth uses the final tree for flat, nested, and grouped records")
    func residentRecordDepth() async throws {
        let files = ["schema.json": "{}", "item.json": #"{"category":"x","outer":{"inner":["leaf"]}}"#]
        for grouped in [false, true] {
            let config = ContentConfiguration(collections: [
                .records("items", sources: [.file("item.json")], schema: "schema.json")
            ], views: grouped ? [.init("byCategory", from: "items", groupBy: "/category")] : [])
            let snapshot = try await load(files, config)
            try checkResidentDepth(snapshot, projection: .flat, boundary: grouped ? 7 : 5)
            try checkResidentDepth(snapshot, projection: .nested, boundary: grouped ? 8 : 6)
        }
    }

    @Test("resident depth includes document and empty collection scaffolding")
    func residentScaffoldingDepth() async throws {
        let document = try await load(["schema.json": "{}", "doc.json": #"{"value":"x"}"#],
                                      .init(collections: [.document("doc", sources: [.file("doc.json")], schema: "schema.json")]))
        try checkResidentDepth(document, projection: .flat, boundary: 2)
        try checkResidentDepth(document, projection: .nested, boundary: 3)

        let empty = try await load(["schema.json": "{}", "items.json": "[]"],
                                   .init(collections: [.records("items", sources: [.file("items.json")],
                                                                 format: .json(layout: .array), schema: "schema.json")],
                                         views: [.init("all", from: "items"),
                                                 .init("grouped", from: "items", groupBy: "/category")]))
        try checkResidentDepth(empty, projection: .flat, boundary: 1)
        try checkResidentDepth(empty, projection: .nested, boundary: 1)
    }

    @Test("selected Markdown and descriptors respect the grouped resident depth boundary")
    func selectedResidentDepth() async throws {
        let files = [
            "schema.json": #"{"$schema":"https://json-schema.org/draft/2020-12/schema","type":"object","properties":{"group":{"title":"Group descriptor"}}}"#,
            "post.md": "---\ngroup: x\n---\n# Hello\n",
        ]
        let config = ContentConfiguration(collections: [
            .records("posts", sources: [.file("post.md")], format: .markdown(frontmatter: .yaml), schema: "schema.json")
        ], views: [.init("groups", from: "posts", groupBy: "/group")])
        let snapshot = try await load(files, config)
        let policy = try ContentLiquid.MarkdownPolicy.trustedLocalAuthors(collections: ["posts"])
        for (projection, boundary) in [(ContentLiquid.Projection.flat, 5), (.nested, 6)] {
            let limited = try ContentLiquid(snapshot: snapshot, options: .init(
                projection: projection, residentProjectionLimits: .init(maxDepth: boundary - 1)))
            let error = try #require(throws: ContentLiquidError.self) {
                try limited.residentEnvironment(descriptors: ["posts"], markdown: policy)
            }
            #expect(error.message.contains("maxDepth"))
            let liquid = try ContentLiquid(snapshot: snapshot, options: .init(
                projection: projection, residentProjectionLimits: .init(maxDepth: boundary)))
            let environment = try liquid.residentEnvironment(descriptors: ["posts"], markdown: policy)
            let group = projection == .flat ? "group" : "data.group"
            let source = "{{ views.groups[0].entries[0].body.$html }}|{{ views.groups[0].entries[0].\(group).$descriptor.title }}"
            let template = try LiquidTemplate(source, extensionProfile: .closedSystemV1)
            let output = try await liquid.engine().render(template, environment: environment, registry: LiquidTemplateRegistry([]))
            #expect(output.utf8.elementsEqual("<h1>Hello</h1>\n|Group descriptor".utf8))
        }
    }

    @Test("ordinary projection fails before exceeding its temporary-node limit")
    func ordinaryNodes() async throws {
        let snapshot = try await load(blogFiles, blogConfiguration)
        let error = try #require(throws: ContentLiquidError.self) {
            try ContentLiquid(snapshot: snapshot, options: .init(projectionLimits: .init(maxNodes: 1)))
        }
        #expect(error.message.contains("maxNodes"))
    }

    @Test("resident projection has an independent temporary-node limit")
    func residentNodes() async throws {
        let snapshot = try await load(blogFiles, blogConfiguration)
        let liquid = try ContentLiquid(snapshot: snapshot, options: .init(residentProjectionLimits: .init(maxNodes: 1)))
        let error = try #require(throws: ContentLiquidError.self) { try liquid.residentEnvironment() }
        #expect(error.message.contains("maxNodes"))
    }

    @Test("ordinary projection checks slot, text and depth ceilings")
    func ordinaryPolicies() async throws {
        let snapshot = try await load(blogFiles, blogConfiguration)
        for (limits, name) in [(ContentLiquid.ProjectionLimits(maxSlots: 1), "maxSlots"),
                               (.init(maxTextBytes: 1), "maxTextBytes"), (.init(maxDepth: 0), "maxDepth")] {
            let failure = try #require(throws: ContentLiquidError.self) {
                try ContentLiquid(snapshot: snapshot, options: .init(projectionLimits: limits))
            }
            #expect(failure.message.contains(name))
        }
    }

    @Test("descriptor projection uses the separate resident construction ceiling")
    func descriptors() async throws {
        let snapshot = try await load(blogFiles, blogConfiguration)
        let liquid = try ContentLiquid(snapshot: snapshot, options: .init(residentProjectionLimits: .init(maxNodes: 1)))
        let failure = try #require(throws: ContentLiquidError.self) { try liquid.residentEnvironment(descriptors: ["posts"]) }
        #expect(failure.message.contains("maxNodes"))
    }

    @Test("projection counters fail closed on arithmetic overflow")
    func overflow() throws {
        var counts = try ProjectionCounts(.init(maxNodes: Int.max))
        try counts.admit(nodes: Int.max, collection: "items")
        let failure = try #require(throws: ContentLiquidError.self) { try counts.admit(nodes: 1, collection: "items") }
        #expect(failure.message.contains("maxNodes"))
    }

    @Test("cancelled ordinary projection propagates cancellation")
    func cancellation() async throws {
        let snapshot = try await load(blogFiles, blogConfiguration)
        let cancelled = await Task { () -> Bool in
            withUnsafeCurrentTask { $0?.cancel() }
            do { _ = try ContentLiquid(snapshot: snapshot); return false }
            catch is CancellationError { return true }
            catch { return false }
        }.value
        #expect(cancelled)
    }

    @Test("cancellation interrupts projection construction counters")
    func cancellationDuringConstruction() async {
        let cancelled = await Task { () -> Bool in
            var checks = 0
            do {
                var counts = try ProjectionCounts(.init())
                for _ in 0..<10 {
                    try counts.admit(nodes: 1, collection: "items", checkpoint: {
                        checks += 1
                        if checks == 4 { withUnsafeCurrentTask { $0?.cancel() } }
                        try Task.checkCancellation()
                    })
                }
                return false
            } catch is CancellationError { return checks == 4 }
            catch { return false }
        }.value
        #expect(cancelled)
    }

    @Test("negative and excessive projection limits are rejected")
    func invalidPolicies() async throws {
        let snapshot = try await load(blogFiles, blogConfiguration)
        for limits in [ContentLiquid.ProjectionLimits(maxNodes: -1), .init(maxDepth: 129)] {
            let failure = try #require(throws: ContentLiquidError.self) {
                try ContentLiquid(snapshot: snapshot, options: .init(projectionLimits: limits))
            }
            #expect(failure.message.contains("invalid projection limits"))
        }
    }

    @Test("ID indexes and repeated view projections consume temporary slots")
    func repeatedSlots() async throws {
        let files = ["schema.json": "{}", "item.json": #"{"slug":"a"}"#]
        let collection = ContentCollectionDefinition.records("items", sources: [.file("item.json")], schema: "schema.json", id: .field("/slug"))
        let base = try await load(files, .init(collections: [collection]))
        let withView = try await load(files, .init(collections: [collection], views: [.init("again", from: "items")]))
        _ = try ContentLiquid(snapshot: base, options: .init(projectionLimits: .init(maxSlots: 9)))
        let failure = try #require(throws: ContentLiquidError.self) {
            try ContentLiquid(snapshot: withView, options: .init(projectionLimits: .init(maxSlots: 9)))
        }
        #expect(failure.message.contains("maxSlots"))
        _ = try ContentLiquid(snapshot: withView, options: .init(projectionLimits: .init(maxSlots: 14)))
    }

    @Test("views share their collection's projected entries instead of projecting them again")
    func sharedViewEntries() async throws {
        let text = String(repeating: "x", count: 1_000)
        let files = ["schema.json": "{}", "item.json": #"{"slug":"a","g":"k","text":"\#(text)"}"#]
        let collection = ContentCollectionDefinition.records("items", sources: [.file("item.json")], schema: "schema.json", id: .field("/slug"))
        let snapshot = try await load(files, .init(collections: [collection], views: [
            .init("one", from: "items"), .init("two", from: "items"), .init("grouped", from: "items", groupBy: "/g"),
        ]))
        // One copy of the entry fits; the collection plus three view occurrences would not.
        // The resident build accounts the text once for the projected entry and once for its resident value.
        let liquid = try ContentLiquid(snapshot: snapshot, options: .init(
            projectionLimits: .init(maxTextBytes: 1_500), residentProjectionLimits: .init(maxTextBytes: 2_500)))
        let environment = try liquid.residentEnvironment()
        let template = try LiquidTemplate("{{ views.one[0].text.size }}|{{ views.grouped[0].entries[0].slug.$value }}", extensionProfile: .closedSystemV1)
        let output = try await liquid.engine().render(template, environment: environment, registry: LiquidTemplateRegistry([]))
        #expect(output == "1000|a")
    }

    @Test("a shared resident entry still checks the depth it reaches inside a grouped view")
    func sharedEntryDepth() async throws {
        let files = ["schema.json": "{}", "item.json": #"{"slug":"a","g":"k","a":{"b":1}}"#]
        let collection = ContentCollectionDefinition.records("items", sources: [.file("item.json")], schema: "schema.json", id: .field("/slug"))
        let plain = try await load(files, .init(collections: [collection]))
        let grouped = try await load(files, .init(collections: [collection], views: [.init("grouped", from: "items", groupBy: "/g")]))
        let limits = ContentLiquid.ProjectionLimits(maxDepth: 5)
        _ = try ContentLiquid(snapshot: plain, options: .init(residentProjectionLimits: limits)).residentEnvironment()
        let failure = try #require(throws: ContentLiquidError.self) {
            try ContentLiquid(snapshot: grouped, options: .init(residentProjectionLimits: limits)).residentEnvironment()
        }
        #expect(failure.message.contains("maxDepth"))
        _ = try ContentLiquid(snapshot: grouped, options: .init(residentProjectionLimits: .init(maxDepth: 6))).residentEnvironment()
    }
}
#endif
