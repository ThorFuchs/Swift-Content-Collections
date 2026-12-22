@testable import ContentCollections
import Foundation
#if !os(WASI)
import Dispatch
#endif
import JSON
import JSONTransform
import Testing

private let sourceSchema = #"{"$schema":"https://json-schema.org/draft/2020-12/schema","type":"object","required":["name","price"],"properties":{"name":{"type":"string","title":"Source name"},"price":{"type":"number"},"nullable":{"type":["string","null"]}}}"#
private let outputSchema = #"{"$schema":"https://json-schema.org/draft/2020-12/schema","type":"object","required":["headline","total"],"properties":{"headline":{"type":"string","title":"Output headline"},"total":{"type":"number"},"nullable":{"type":["string","null"]}}}"#
private let genericSchema = #"{"$schema":"https://json-schema.org/draft/2020-12/schema","type":"object"}"#
private let tree = [
    "source.schema.json": sourceSchema,
    "output.schema.json": outputSchema,
    "generic.schema.json": genericSchema,
    "posts/a.json": #"{"name":"Café","price":9007199254740993.25,"nullable":null,"é":1,"e\u0301":2}"#,
    "posts/b.json": #"{"name":"Beta","price":0.1,"é":3,"e\u0301":4}"#,
]
private let query = #"{headline: .name, total: (.price * 2), composed: .["é"], decomposed: .["e\u0301"]}"#
private func definition(_ name: String = "articles", from: String = "posts", transform: String = query,
                        schema: String = "output.schema.json", compilation: JSONTransformLimits = .init(),
                        execution: JSONTransformLimits = .init()) -> ContentMaterializationDefinition {
    .init(name, from: from, transform: transform, schema: schema, compilationLimits: compilation, executionLimits: execution)
}
private func configuration(_ definitions: [ContentMaterializationDefinition],
                           limits: ContentLimits = .default, materializationLimits: ContentMaterializationLimits = .init(),
                           views: [ContentViewDefinition] = []) -> ContentConfiguration {
    ContentConfiguration(collections: [.records("posts", sources: [.directory("posts")], schema: "source.schema.json", id: .fileStem)],
                         materializations: definitions, views: views, limits: limits, materializationLimits: materializationLimits)
}

@Suite("Native single-collection materialization")
struct MaterializationTests {
    @Test("prepared records preserve identity, order and exact arithmetic with output-schema annotations")
    func exactProjection() async throws {
        let root = try TempContent(tree)
        let snapshot = try await root.load(configuration([definition()], views: [.init("recent", from: "articles", sort: [.ascending("/headline")])]))
        #expect(snapshot.collectionNames == ["posts", "articles"])
        let base = try snapshot.records("posts"), articles = try snapshot.records("articles")
        #expect(articles.count == 2)
        #expect(articles.map(\.id) == ["a", "b"])
        #expect(articles.map(\.collection) == ["articles", "articles"])
        #expect(articles.map(\.location) == base.map(\.location))
        #expect(try articles[0].value(at: "/headline") == .value("Café"))
        #expect(try articles[0].value(at: "/total") == .value(try JSON.parse("18014398509481986.5")))
        #expect(try articles[1].value(at: "/total") == .value(try JSON.parse("0.2")))
        #expect(try articles[0].value(at: "/composed") == .value(1))
        #expect(try articles[0].value(at: "/decomposed") == .value(2))
        guard case .object(let transformed) = articles[0].data else {
            Issue.record("Expected an object"); return
        }
        #expect(transformed.members.map(\.key) == ["headline", "total", "composed", "decomposed"])
        #expect(try snapshot.entry("articles", id: "b")?.id == "b")
        #expect(try snapshot.view("recent").entries.map(\.id) == ["b", "a"])
        #expect(try snapshot.annotations(in: "articles")["headline"]?.title == "Output headline")
        #expect(try snapshot.annotations(in: "articles")["name"].map { _ in true } == nil)
        #expect(try snapshot.annotations(in: "posts")["name"]?.title == "Source name")
        #expect(try base[0].value(at: "/name") == .value("Café"))
        #expect(try base[0].value(at: "/headline") == .absent)
    }

    @Test("identity keeps null and missing distinct and supports identical ID-less records")
    func identities() async throws {
        let root = try TempContent(tree)
        let identity = definition(transform: ".", schema: "generic.schema.json")
        let snapshot = try await root.load(configuration([identity]))
        let records = try snapshot.records("articles")
        #expect(try records[0].value(at: "/nullable") == .null)
        #expect(try records[1].value(at: "/nullable") == .absent)
        #expect(try records[0].data == snapshot.records("posts")[0].data)
        let source = try snapshot.records("posts")[0].data
        guard case .object(let sourceObject) = source, case .object(let copiedObject) = records[0].data else {
            Issue.record("Expected objects"); return
        }
        #expect(copiedObject.members.map(\.key) == sourceObject.members.map(\.key))
        let duplicateFiles = ["generic.schema.json": genericSchema, "posts/a.json": #"{"x":1}"#, "posts/b.json": #"{"x":1}"#]
        let duplicateRoot = try TempContent(duplicateFiles)
        let config = ContentConfiguration(collections: [.records("posts", sources: [.directory("posts")], schema: "generic.schema.json", id: .none)],
            materializations: [definition(transform: ".", schema: "generic.schema.json")])
        let result = try await duplicateRoot.load(config).records("articles")
        #expect(result.count == 2)
        #expect(result.allSatisfy { $0.id == nil })
        #expect(result.map(\.location.file) == ["posts/a.json", "posts/b.json"])
        #expect(result[0].data == result[1].data)
    }

    @Test("zero, multiple, non-object and late-failing outputs reject the whole load")
    func outputContract() async throws {
        let root = try TempContent(tree)
        for transform in ["empty", "., .", "42", "[.]", "null", #"., error("secret-payload")"#] {
            let failure = try #require(await root.failure(configuration([definition(transform: transform, schema: "generic.schema.json")])))
            #expect(failure.codes.contains(.materialization), "\(transform)")
            #expect(failure.errors.contains { $0.collection == "articles" && $0.location?.file == "posts/a.json" })
            #expect(!failure.description.contains("secret-payload"))
        }
    }

    @Test("invalid output schema or invalid transformed output cannot produce a snapshot")
    func outputValidation() async throws {
        let root = try TempContent(tree)
        let invalid = try #require(await root.failure(configuration([definition(transform: ".")])))
        #expect(invalid.codes.contains(.schemaViolation))
        #expect(invalid.errors.contains { $0.collection == "articles" && $0.location?.file == "posts/a.json" })
        try root.write("output.schema.json", #"{"$schema":"https://json-schema.org/draft/2020-12/schema","properties":{"x":{"title":7}}}"#)
        let badSchema = try #require(await root.failure(configuration([definition()])))
        #expect(badSchema.codes.contains(.invalidSchema))
        #expect(badSchema.errors.contains { $0.collection == "articles" })
    }

    @Test("configuration rejects invalid names, sources, schemas, plans and native limits")
    func invalidConfiguration() async throws {
        let root = try TempContent(tree)
        for definitions in [
            [definition(), definition()],
            [definition("posts")],
            [definition(from: "unknown")],
            [definition("articles", from: "articles")],
            [definition(), definition("second", from: "articles")],
            [definition(transform: "[")],
            [definition(schema: "../outside.json")],
        ] {
            let failure = try #require(await root.failure(configuration(definitions)))
            #expect(!failure.errors.isEmpty)
            #expect(failure.codes.contains(.configuration) || failure.codes.contains(.pathOutsideRoot))
        }
        let doc = ContentConfiguration(collections: [.document("site", sources: [.file("posts/a.json")], schema: "generic.schema.json")],
            materializations: [definition(from: "site", schema: "generic.schema.json")])
        #expect(try #require(await root.failure(doc)).codes.contains(.configuration))
        let preparedReference = ContentConfiguration(collections: [
            .records("posts", sources: [.directory("posts")], schema: "source.schema.json", id: .fileStem,
                     references: ["/author": "articles"])
        ], materializations: [definition()])
        #expect(try #require(await root.failure(preparedReference)).codes.contains(.configuration))
        var execution = JSONTransformLimits(); execution[.results] = .max
        #expect(try #require(await root.failure(configuration([definition(execution: execution)]))).codes.contains(.configuration))
    }

    @Test("base validation and references fail before any transform can run")
    func baseGate() async throws {
        var files = tree
        files["posts/a.json"] = #"{"name":"bad","price":"not-number"}"#
        let root = try TempContent(files)
        let failing = definition(transform: #"error("must-not-run")"#, schema: "generic.schema.json")
        let failure = try #require(await root.failure(configuration([failing])))
        #expect(failure.codes.contains(.schemaViolation))
        #expect(!failure.codes.contains(.materialization))
        #expect(!failure.description.contains("must-not-run"))
        let refs = ["source.schema.json": sourceSchema, "generic.schema.json": genericSchema,
                    "posts/a.json": #"{"name":"A","price":1,"author":"missing"}"#,
                    "authors/a.json": #"{"name":"Ada","price":1}"#]
        let referenceRoot = try TempContent(refs)
        let config = ContentConfiguration(collections: [
            .records("authors", sources: [.directory("authors")], schema: "generic.schema.json", id: .fileStem),
            .records("posts", sources: [.directory("posts")], schema: "source.schema.json", references: ["/author":"authors"]),
        ], materializations: [failing])
        let badReference = try #require(await referenceRoot.failure(config))
        #expect(badReference.codes.contains(.danglingReference))
        #expect(!badReference.codes.contains(.materialization))
    }

    @Test("a failed prepared record names its input entry, source file, prepared field and schema rule")
    func failureOrigin() async throws {
        let root = try TempContent(tree)
        // Only b produces a wrong kind, so the error must not simply name the first entry.
        let wrongKind = definition(transform: #"{headline: .name, total: (if .name == "Beta" then "private" else .price end)}"#)
        let violation = try #require(await root.failure(configuration([wrongKind])))
        #expect(violation.errors.count == 1)
        let error = try #require(violation.errors.first)
        #expect(error.code == .schemaViolation && error.collection == "articles")
        #expect(error.location?.file == "posts/b.json" && error.pointer == "/total" && error.schemaLocation == "/properties/total/type")
        #expect(error.message.hasSuffix("(prepared from 'posts' entry 'b')"))

        let failing = definition(transform: #"if .name == "Beta" then error("secret-payload") else {headline: .name, total: .price} end"#)
        let transform = try #require(await root.failure(configuration([failing]))?.errors.first)
        #expect(transform.code == .materialization && transform.location?.file == "posts/b.json")
        #expect(transform.message.hasSuffix("(prepared from 'posts' entry 'b')") && !transform.message.contains("secret-payload"))

        // Without an ID the location identifies the record. A broken program has no input record at all.
        let withoutIDs = ContentConfiguration(collections: [.records("posts", sources: [.directory("posts")], schema: "source.schema.json")],
                                              materializations: [wrongKind])
        let anonymous = try #require(await root.failure(withoutIDs)?.errors.first)
        #expect(anonymous.message.hasSuffix("(prepared from 'posts')") && anonymous.location?.file == "posts/b.json")
        let program = try #require(await root.failure(configuration([definition(transform: "[")]))?.errors.first)
        #expect(!program.message.contains("prepared from"))
    }

    @Test("duplicate IDs are reported before a transform could rename or drop them")
    func duplicateIDsBeforeTransform() async throws {
        let root = try TempContent(["generic.schema.json": genericSchema, "posts.json": #"[{"id":"a","n":1},{"id":"a","n":2}]"#])
        let config = ContentConfiguration(
            collections: [.records("posts", sources: [.file("posts.json")], format: .json(layout: .array), schema: "generic.schema.json", id: .field("/id"))],
            materializations: [definition(transform: "{n: .n}", schema: "generic.schema.json"),
                               definition("second", transform: #"error("must-not-run")"#, schema: "generic.schema.json")])
        #expect(try #require(await root.failure(config)).codes == [.duplicateID])
    }

    @Test("empty input yields an empty prepared collection with output annotations")
    func empty() async throws {
        let root = try TempContent(["source.schema.json": sourceSchema, "output.schema.json": outputSchema])
        let config = ContentConfiguration(collections: [.records("posts", sources: [.directory("missing", optional: true)], schema: "source.schema.json")],
            materializations: [definition()])
        let snapshot = try await root.load(config)
        #expect(try snapshot.records("articles").isEmpty)
        #expect(try snapshot.annotations(in: "articles")["headline"]?.title == "Output headline")
    }

    @Test("native and load-wide ceilings fail closed without a snapshot")
    func limits() async throws {
        let root = try TempContent(tree)
        var compile = JSONTransformLimits(); compile[.sourceBytes] = 1
        #expect(try #require(await root.failure(configuration([definition(compilation: compile)]))).codes.contains(.limitExceeded))
        var execution = JSONTransformLimits(); execution[.results] = 0
        #expect(try #require(await root.failure(configuration([definition(execution: execution)]))).codes.contains(.limitExceeded))
        for budget in [
            ContentMaterializationLimits(maxDefinitions: 0),
            .init(maxSourceBytes: 1), .init(maxInputRecords: 1), .init(maxOutputRecords: 1),
            .init(maxWorkUnits: 1), .init(maxRetainedOutputBytes: 1),
        ] {
            let failure = try #require(await root.failure(configuration([definition()], materializationLimits: budget)))
            #expect(failure.codes.contains(.limitExceeded), "\(budget)")
        }
        let entries = try #require(await root.failure(configuration([definition()], limits: .init(maxEntries: 3))))
        #expect(entries.codes.contains(.limitExceeded))
    }

    @Test("definition, output schema and finite policy changes affect generation without changing old configurations")
    func identity() async throws {
        let root = try TempContent(tree)
        let first = try await root.load(configuration([definition(transform: ".", schema: "generic.schema.json")]))
        let same = try await root.load(configuration([definition(transform: ".", schema: "generic.schema.json")]))
        #expect(first.generation == same.generation)
        let changedTransform = try await root.load(configuration([definition(transform: ". | .", schema: "generic.schema.json")]))
        #expect(first.generation != changedTransform.generation)
        let renamed = try await root.load(configuration([definition("renamed", transform: ".", schema: "generic.schema.json")]))
        #expect(first.generation != renamed.generation)
        var policy = JSONTransformLimits(); policy[.results] = 3
        let changedPolicy = try await root.load(configuration([definition(transform: ".", schema: "generic.schema.json", execution: policy)]))
        #expect(first.generation != changedPolicy.generation)
        let changedGlobal = try await root.load(configuration([definition(transform: ".", schema: "generic.schema.json")], materializationLimits: .init(maxWorkUnits: 123_456_789)))
        #expect(first.generation != changedGlobal.generation)
        try root.write("generic.schema.json", #"{"$schema":"https://json-schema.org/draft/2020-12/schema","type":"object","title":"Changed"}"#)
        let changedSchema = try await root.load(configuration([definition(transform: ".", schema: "generic.schema.json")]))
        #expect(first.generation != changedSchema.generation)
        let noMaterialization = try await root.load(configuration([]))
        let unusedPolicy = try await root.load(configuration([], materializationLimits: .init(maxWorkUnits: 42)))
        #expect(noMaterialization.generation == unusedPolicy.generation)
    }

    @Test("view errors over prepared collections follow collection declaration order")
    func preparedViewErrors() async throws {
        let root = try TempContent(tree)
        let definitions = [definition("alpha", transform: ".", schema: "generic.schema.json"),
                           definition("beta", transform: ".", schema: "generic.schema.json")]
        let views: [ContentViewDefinition] = [
            .init("second", from: "beta", sort: [.ascending("/nullable")]),
            .init("first", from: "alpha", sort: [.ascending("/nullable")])
        ]
        let failure = try #require(await root.failure(configuration(definitions, views: views)))
        #expect(failure.errors.map(\.collection) == ["alpha", "beta"])
        #expect(failure.errors.allSatisfy { $0.code == .viewEvaluation })
    }

    @Test("late materialization failure leaves the previous snapshot intact")
    func atomicReload() async throws {
        let root = try TempContent(tree)
        let transform = #"if .name == "bad" then error("private") else {headline: .name, total: .price} end"#
        let store = ContentStore(root: root.url, configuration: configuration([definition(transform: transform)]))
        let previous = try await store.reload()
        try root.write("posts/b.json", #"{"name":"bad","price":1}"#)
        await #expect(throws: ContentLoadFailure.self) { try await store.reload() }
        #expect(await store.current === previous)
        #expect(try await store.current?.records("articles").count == 2)
        #expect(try previous.annotations(in: "articles")["headline"]?.title == "Output headline")
    }
}

@Suite("Materialization resource accounting")
struct MaterializationResourceTests {
    @Test("aggregate work and retention are charged across source records")
    func aggregateCeilings() async throws {
        let root = try TempContent(tree)
        let firstInput = try JSON.parse(try #require(tree["posts/a.json"]))
        let compilation = try JSONOperationReport.collecting { statistics in
            try JSONTransformProgram.compile(".", statistics: &statistics)
        }
        let invocation = try compilation.result.withExecution(input: firstInput) { execution in
            let first = try execution.next()
            _ = try execution.next()
            return first?.value
        }
        let oneRecordWork = compilation.statistics[.workUnits] + invocation.statistics[.workUnits]
        let workFailure = try #require(await root.failure(configuration(
            [definition(transform: ".", schema: "generic.schema.json")],
            materializationLimits: .init(maxWorkUnits: oneRecordWork))))
        #expect(workFailure.codes.contains(.limitExceeded))
        #expect(workFailure.errors.contains { $0.collection == "articles" && $0.location?.file == "posts/b.json" })
        let admission = try JSON.withComposition { (scope: borrowing JSONCompositionScope) in
            _ = try scope.admitTrusted(firstInput)
        }
        let retentionFailure = try #require(await root.failure(configuration(
            [definition(transform: ".", schema: "generic.schema.json")],
            materializationLimits: .init(maxRetainedOutputBytes: admission.statistics.peakLogicalRetainedBytes))))
        #expect(retentionFailure.codes.contains(.limitExceeded))
        #expect(retentionFailure.errors.contains { $0.collection == "articles" && $0.location?.file == "posts/b.json" })
    }
}

#if !os(WASI)  // cancellation is sent from a second thread
private struct SignallingFormat: ContentFormat {
    let value: JSON
    let decoded: DispatchSemaphore
    var identity: String { "cancellation-test" }
    func decode(_ bytes: [UInt8], context: ContentFormatContext) throws -> [ContentDecodedItem] {
        decoded.signal()
        return [ContentDecodedItem(data: value)]
    }
}

@Suite("Materialization cancellation")
struct MaterializationCancellationTests {
    @Test("native execution reports cancellation during materialization")
    func nativeExecutionCancellation() async throws {
        let started = DispatchSemaphore(value: 0)
        let array: [JSON] = Array(repeating: 1, count: 500_000)
        let value = JSON.object(try JSONObject(members: [.init("work", value: .array(array))], limits: .offline))
        let program = try JSONTransformProgram.compile("reduce .work[] as $n (0; . + $n) | {sum: .}")
        var limits = JSONTransformLimits(profile: .offline)
        limits[.workUnits] = 1_000_000_000
        limits.json[.workUnits] = 1_000_000_000
        limits.json[.numericWorkUnits] = 1_000_000_000
        let executionLimits = limits
        let task = Task.detached {
            started.signal()
            return try materializationOutput(program, input: value, limits: executionLimits,
                                             collection: "prepared", location: ContentLocation(file: "input.json"))
        }
        // A dedicated dispatch thread sends cancellation even when concurrent debug
        // schema tests saturate the cooperative executor.
        DispatchQueue.global(qos: .userInteractive).async {
            started.wait()
            Thread.sleep(forTimeInterval: 0.1)
            task.cancel()
        }
        do {
            _ = try await task.value
            Issue.record("A cancelled native invocation returned output")
        } catch let failure as JSONTransformFailure {
            #expect(failure.category == .cancelled, "native failure \(failure.code), metric \(failure.metric ?? "none")")
        } catch {
            Issue.record("Expected native transform cancellation, got \(error)")
        }
    }

    @Test("cancelling a large transformation propagates cancellation without a snapshot")
    func cancellation() async throws {
        let root = try TempContent(["schema.json": genericSchema])
        let decoded = DispatchSemaphore(value: 0)
        let array: [JSON] = Array(repeating: 1, count: 500_000)
        let value = JSON.object(try JSONObject(members: [.init("work", value: .array(array))], limits: .offline))
        let format = SignallingFormat(value: value, decoded: decoded)
        var execution = JSONTransformLimits(profile: .offline)
        execution[.workUnits] = 1_000_000_000
        execution.json[.workUnits] = 1_000_000_000
        execution.json[.numericWorkUnits] = 1_000_000_000
        let config = ContentConfiguration(collections: [.records("items", sources: [.inline(name: "input.json", bytes: [])], format: format, schema: "schema.json")],
            materializations: [.init("prepared", from: "items", transform: "reduce .work[] as $n (0; . + $n) | {sum: .}",
                                     schema: "schema.json", executionLimits: execution)],
            materializationLimits: .init(maxWorkUnits: 1_000_000_000))
        let rootURL = root.url
        let task = Task.detached { try await ContentLoader(root: rootURL, configuration: config).load() }
        DispatchQueue.global(qos: .userInteractive).async {
            decoded.wait()
            Thread.sleep(forTimeInterval: 0.3)
            task.cancel()
        }
        do {
            _ = try await task.value
            Issue.record("A cancelled load returned a snapshot")
        } catch is CancellationError {
            // The cancellation must not be converted to a ContentLoadFailure.
        } catch {
            Issue.record("Expected cancellation, got \(error)")
        }
    }
}
#endif
