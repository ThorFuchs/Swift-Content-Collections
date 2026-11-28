@testable import ContentCollections
import JSON
import JSONTransform
import Testing

private let bindingSchema = #"{"$schema":"https://json-schema.org/draft/2020-12/schema","type":"object"}"#
private let bindingFiles = [
    "schema.json": bindingSchema,
    "authors/a.json": #"{"slug":"\u00e9","name":"Composed","score":9007199254740993.25}"#,
    "authors/b.json": #"{"slug":"e\u0301","name":"Decomposed","score":0.1}"#,
    "tags.json": #"[{"slug":42,"label":"Swift"},{"slug":"css","label":"CSS"}]"#,
    "posts/p.json": #"{"title":"Hello","author":"\u00e9","editor":null,"tags":[42,"css",null,42]}"#,
]
private let baseBindings: [ContentReferenceBinding] = [
    .reference("author", at: "/author"),
    .reference("tags", at: "/tags/*"),
    .reference("editor", at: "/editor"),
    .reference("missing", at: "/missing", ifMissing: .null),
]
private let bindingQuery = #"{title:.title, author:$author, total:($author.score + 0.25), tags:($tags | map(if . == null then null else .label end)), editor:$editor, missing:$missing}"#
private func bindingDefinition(_ bindings: [ContentReferenceBinding] = baseBindings, transform: String = bindingQuery) -> ContentMaterializationDefinition {
    .init("articles", from: "posts", transform: transform, schema: "schema.json", bindings: bindings, executionLimits: .init())
}
private func bindingConfiguration(_ definitions: [ContentMaterializationDefinition]? = nil,
                                  limits: ContentMaterializationLimits = .init()) -> ContentConfiguration {
    ContentConfiguration(collections: [
        .records("authors", sources: [.directory("authors")], schema: "schema.json", id: .field("/slug")),
        .records("tags", sources: [.file("tags.json")], format: .json(layout: .array), schema: "schema.json", id: .field("/slug")),
        .records("posts", sources: [.directory("posts")], schema: "schema.json", id: .fileStem,
                 references: [ContentReference("/author", to: "authors"), ContentReference("/tags/*", to: "tags", nullable: true),
                              ContentReference("/editor", to: "authors", nullable: true), ContentReference("/missing", to: "authors", nullable: true)]),
    ], materializations: definitions ?? [bindingDefinition()], materializationLimits: limits)
}

@Suite("Native reference bindings")
struct ReferenceBindingTests {
    @Test("native bindings preserve exact target objects, numbers, nulls, duplicates and array order")
    func exactValues() async throws {
        let root = try TempContent(bindingFiles)
        let snapshot = try await root.load(bindingConfiguration())
        let article = try #require(try snapshot.entry("articles", id: "p"))
        #expect(try article.value(at: "/author/name") == .value("Composed"))
        #expect(try article.value(at: "/total") == .value(try JSON.parse("9007199254740993.5")))
        #expect(try article.value(at: "/tags") == .value(try JSON.parse(#"["Swift","CSS",null,"Swift"]"#)))
        #expect(try article.value(at: "/editor") == .null)
        #expect(try article.value(at: "/missing") == .null)
        #expect(try article.value(at: "/author/id") == .absent)
        #expect(try article.value(at: "/author/source") == .absent)
        #expect(try article.value(at: "/author/slug") == .value("\u{00E9}"))
        let target = try #require(try snapshot.entry("authors", id: "\u{00E9}"))
        #expect(try article.value(at: "/author") == .value(target.data))
        #expect(try snapshot.records("posts")[0].value(at: "/author") == .value("\u{00E9}"))
        #expect(try snapshot.entry("authors", id: "e\u{0301}")?.value(at: "/name") == .value("Decomposed"))
        try root.write("posts/p.json", #"{"title":"Hello","author":"e\u0301","editor":null,"tags":[]}"#)
        let second = try await root.load(bindingConfiguration())
        #expect(try second.entry("articles", id: "p")?.value(at: "/author/name") == .value("Decomposed"))
        #expect(try second.entry("articles", id: "p")?.value(at: "/total") == .value(try JSON.parse("0.35")))
        #expect(try article.value(at: "/author/name") == .value("Composed"))
        #expect(snapshot.generation != second.generation)
    }

    @Test("missing fields require an explicit policy, while null and empty arrays remain distinct")
    func missingAndNull() async throws {
        let root = try TempContent(bindingFiles)
        try root.write("posts/p.json", #"{"title":"No references"}"#)
        let strict = bindingDefinition([.reference("a", at: "/author")], transform: "{a:$a}")
        #expect(try #require(await root.failure(bindingConfiguration([strict]))).codes.contains(.materialization))
        let optional = bindingDefinition([.reference("a", at: "/author", ifMissing: .null),
                                          .reference("tags", at: "/tags/*", ifMissing: .null)], transform: "{a:$a,tags:$tags}")
        let absent = try await root.load(bindingConfiguration([optional])).records("articles")[0]
        #expect(try absent.value(at: "/a") == .null)
        #expect(try absent.value(at: "/tags") == .null)
        try root.write("posts/p.json", #"{"title":"Empty","editor":null,"tags":[]}"#)
        let nullAndEmpty = bindingDefinition([.reference("a", at: "/editor"), .reference("tags", at: "/tags/*")], transform: "{a:$a,tags:$tags}")
        let present = try await root.load(bindingConfiguration([nullAndEmpty])).records("articles")[0]
        #expect(try present.value(at: "/a") == .null)
        #expect(try present.value(at: "/tags") == .value([]))
    }

    @Test("binding declarations require valid unique variable names and an exact supported declared reference")
    func configuration() async throws {
        let root = try TempContent(bindingFiles)
        let invalid: [[ContentReferenceBinding]] = [
            [.reference("x", at: "/author"), .reference("x", at: "/editor")],
            [.reference("1bad", at: "/author")], [.reference("é", at: "/author")],
            [.reference("x", at: "/unknown")], [.reference("x", at: "/tags/0")],
            [.reference("x", at: "/tags/*/name")], [.reference("x", at: "/tags/*/*")],
            [.reference("x", at: "not-a-pointer")],
        ]
        for bindings in invalid {
            let failure = try #require(await root.failure(bindingConfiguration([bindingDefinition(bindings, transform: ".")])))
            #expect(failure.codes.contains(.configuration) || failure.codes.contains(.invalidPointer))
        }
        let second = ContentMaterializationDefinition("second", from: "articles", transform: ".", schema: "schema.json",
                                                       bindings: [.reference("x", at: "/author")], executionLimits: .init())
        #expect(try #require(await root.failure(bindingConfiguration([bindingDefinition(), second]))).codes.contains(.configuration))
    }

    @Test("dangling and wrong-kind base references fail before transformation")
    func baseValidation() async throws {
        let root = try TempContent(bindingFiles)
        let failing = bindingDefinition([.reference("author", at: "/author")], transform: #"error("must-not-run")"#)
        try root.write("posts/p.json", #"{"author":"unknown","tags":[]}"#)
        let dangling = try #require(await root.failure(bindingConfiguration([failing])))
        #expect(dangling.codes.contains(.danglingReference))
        #expect(!dangling.codes.contains(.materialization))
        try root.write("posts/p.json", #"{"author":"\u00e9","tags":"wrong"}"#)
        let wrong = try #require(await root.failure(bindingConfiguration([failing])))
        #expect(wrong.codes.contains(.invalidReference))
        #expect(!wrong.codes.contains(.materialization))
        try root.write("posts/p.json", #"{"author":null,"tags":[]}"#)
        let notNullable = try #require(await root.failure(bindingConfiguration([failing])))
        #expect(notNullable.codes.contains(.invalidReference))
        #expect(!notNullable.codes.contains(.materialization))
        try root.write("posts/p.json", #"{"author":"\u00e9","tags":null}"#)
        let nullArray = try #require(await root.failure(bindingConfiguration([failing])))
        #expect(nullArray.codes.contains(.invalidReference))
    }

    @Test("bound invocations retain the one-object and EOF contract")
    func outputContract() async throws {
        let root = try TempContent(bindingFiles)
        for query in ["empty", "$author, $author", "42", "null", #"$author, error("private")"#] {
            let definition = bindingDefinition([.reference("author", at: "/author")], transform: query)
            let failure = try #require(await root.failure(bindingConfiguration([definition])))
            #expect(failure.codes.contains(.materialization))
            #expect(!failure.description.contains("private"))
        }
    }

    @Test("binding selection preserves exact Unicode pointer authority")
    func exactPatternAuthority() async throws {
        let root = try TempContent(["schema.json": bindingSchema,
                                    "authors/a.json": #"{"slug":"a","name":"First"}"#,
                                    "authors/b.json": #"{"slug":"b","name":"Second"}"#,
                                    "posts/p.json": #"{"\u00e9":"a","e\u0301":"b"}"#])
        let config = ContentConfiguration(collections: [
            .records("authors", sources: [.directory("authors")], schema: "schema.json", id: .field("/slug")),
            .records("posts", sources: [.directory("posts")], schema: "schema.json", id: .fileStem,
                     references: [ContentReference("/\u{00E9}", to: "authors"), ContentReference("/e\u{0301}", to: "authors")])
        ], materializations: [.init("articles", from: "posts", transform: "{one:$one.name,two:$two.name}", schema: "schema.json",
                                   bindings: [.reference("one", at: "/\u{00E9}"), .reference("two", at: "/e\u{0301}")], executionLimits: .init())])
        let entry = try await root.load(config).records("articles")[0]
        #expect(try entry.value(at: "/one") == .value("First"))
        #expect(try entry.value(at: "/two") == .value("Second"))
    }

    @Test("terminal wildcard prefixes preserve exact Unicode property identity")
    func exactArrayPrefix() async throws {
        let root = try TempContent(["schema.json": bindingSchema,
                                    "authors/a.json": #"{"slug":"a","name":"First"}"#,
                                    "authors/b.json": #"{"slug":"b","name":"Second"}"#,
                                    "posts/p.json": #"{"groups":{"\u00e9":["a"],"e\u0301":["b"]}}"#])
        let config = ContentConfiguration(collections: [
            .records("authors", sources: [.directory("authors")], schema: "schema.json", id: .field("/slug")),
            .records("posts", sources: [.directory("posts")], schema: "schema.json", id: .fileStem,
                     references: [ContentReference("/groups/\u{00E9}/*", to: "authors"), ContentReference("/groups/e\u{0301}/*", to: "authors")])
        ], materializations: [.init("articles", from: "posts", transform: "{one:($one | map(.name)),two:($two | map(.name))}", schema: "schema.json",
                                   bindings: [.reference("one", at: "/groups/\u{00E9}/*"), .reference("two", at: "/groups/e\u{0301}/*")], executionLimits: .init())])
        let entry = try await root.load(config).records("articles")[0]
        #expect(try entry.value(at: "/one") == .value(["First"]))
        #expect(try entry.value(at: "/two") == .value(["Second"]))
    }

    @Test("bound output must satisfy its authored schema and undeclared variables fail compilation")
    func outputSchemaAndVariables() async throws {
        var files = bindingFiles
        files["output.schema.json"] = #"{"$schema":"https://json-schema.org/draft/2020-12/schema","type":"object","required":["absent"]}"#
        let root = try TempContent(files)
        let invalid = ContentMaterializationDefinition("articles", from: "posts", transform: "$author", schema: "output.schema.json",
                                                       bindings: [.reference("author", at: "/author")], executionLimits: .init())
        let schemaFailure = try #require(await root.failure(bindingConfiguration([invalid])))
        #expect(schemaFailure.codes.contains(.schemaViolation))
        #expect(schemaFailure.errors.contains { $0.collection == "articles" && $0.location?.file == "posts/p.json" })
        let undeclared = bindingDefinition([.reference("author", at: "/author")], transform: "$other")
        #expect(try #require(await root.failure(bindingConfiguration([undeclared]))).codes.contains(.configuration))
    }

    @Test("cancellation is checked during reference array resolution")
    func resolutionCancellation() async throws {
        let sourceDefinition = ContentCollectionDefinition.records("posts", sources: [.inline(name: "in.json", bytes: [])], schema: "schema.json",
                                                                   references: ["/tags/*": "tags"])
        let definition = bindingDefinition([.reference("items", at: "/tags/*")], transform: ".")
        let plans = try referenceBindingPlans(definition, source: sourceDefinition)
        let target = ContentEntry(collection: "tags", id: "a", data: try JSON.parse(#"{"label":"A"}"#), body: nil,
                                  location: ContentLocation(file: "tags/a.json"))
        let records = ContentRecords(collection: "tags", entries: [target], idIndex: [JSONKey("a"): 0])
        let values = Array(repeating: JSON.string("a"), count: 2_049)
        let object = try JSONObject(members: [.init("tags", value: .array(values))])
        let source = ContentEntry(collection: "posts", id: nil, data: .object(object), body: nil,
                                  location: ContentLocation(file: "posts/p.json"))
        let task = Task.detached {
            var total: UInt64 = 0
            var checks = 0
            return try resolveReferenceBindings(plans, entry: source, targets: ["tags": records], output: "articles",
                limits: .init(maxReferenceItemsPerEntry: 3_000, maxReferenceItems: 3_000), totalItems: &total,
                checkpoint: {
                    checks += 1
                    if checks == 3 { withUnsafeCurrentTask { $0?.cancel() } }
                    try Task.checkCancellation()
                })
        }
        await #expect(throws: CancellationError.self) { try await task.value }
    }

    @Test("binding declarations, occurrences and native admission are bounded")
    func bindingLimits() async throws {
        let root = try TempContent(bindingFiles)
        for limits in [
            ContentMaterializationLimits(maxBindingsPerDefinition: 1),
            .init(maxBindingDeclarationBytes: 1),
            .init(maxReferenceItemsPerEntry: 2),
            .init(maxReferenceItems: 2),
        ] {
            #expect(try #require(await root.failure(bindingConfiguration(limits: limits))).codes.contains(.limitExceeded))
        }
        var execution = JSONTransformLimits(); execution[.bindings] = 0
        let limited = ContentMaterializationDefinition("articles", from: "posts", transform: "$author", schema: "schema.json",
                                                       bindings: [.reference("author", at: "/author")], executionLimits: execution)
        #expect(try #require(await root.failure(bindingConfiguration([limited]))).codes.contains(.limitExceeded))
        #expect(try #require(await root.failure(bindingConfiguration(limits: .init(maxReferenceItems: .max)))).codes.contains(.configuration))
        try root.write("posts/q.json", try #require(bindingFiles["posts/p.json"]))
        let aggregate = try #require(await root.failure(bindingConfiguration(limits: .init(maxReferenceItemsPerEntry: 20, maxReferenceItems: 8))))
        #expect(aggregate.codes.contains(.limitExceeded))
        #expect(aggregate.errors.contains { $0.location?.file == "posts/q.json" })
        let first = ContentMaterializationDefinition("first", from: "posts", transform: ".", schema: "schema.json",
            bindings: [.reference("a", at: "/author")], executionLimits: .init())
        let second = ContentMaterializationDefinition("second", from: "posts", transform: ".", schema: "schema.json",
            bindings: [.reference("b", at: "/author")], executionLimits: .init())
        let declarations = try #require(await root.failure(bindingConfiguration([first, second], limits: .init(maxBindingDeclarationBytes: 9))))
        #expect(declarations.codes.contains(.limitExceeded))
        #expect(declarations.errors.contains { $0.collection == "second" })
        try root.remove("posts/q.json")
        try root.write("authors/a.json", #"{"slug":"\u00e9","name":"Composed","score":9007199254740993.25,"long":"abcdefghijklmnopqrstuv"}"#)
        var native = JSONTransformLimits(); native.json[.stringBytes] = 16
        let admission = ContentMaterializationDefinition("articles", from: "posts", transform: "$author", schema: "schema.json",
            bindings: [.reference("author", at: "/author")], executionLimits: native)
        let nativeFailure = try #require(await root.failure(bindingConfiguration([admission])))
        #expect(nativeFailure.codes.contains(.limitExceeded))
        #expect(nativeFailure.errors.contains { $0.location?.file == "posts/p.json" && $0.message.contains("stringBytes") })
    }

    @Test("binding configuration changes generation while unused policies do not migrate unbound generations")
    func generation() async throws {
        let root = try TempContent(bindingFiles)
        let unbound = bindingDefinition([], transform: ".")
        let first = try await root.load(bindingConfiguration([unbound]))
        let policyOnly = try await root.load(bindingConfiguration([unbound], limits: .init(maxReferenceItems: 7)))
        #expect(first.generation == policyOnly.generation)
        let a = bindingDefinition([.reference("x", at: "/author")], transform: ".")
        let b = bindingDefinition([.reference("x", at: "/author", ifMissing: .null)], transform: ".")
        let renamed = bindingDefinition([.reference("other", at: "/author")], transform: ".")
        let c = bindingDefinition([.reference("x", at: "/editor")], transform: ".")
        let one = try await root.load(bindingConfiguration([a]))
        #expect(one.generation != (try await root.load(bindingConfiguration([b]))).generation)
        #expect(one.generation != (try await root.load(bindingConfiguration([renamed]))).generation)
        var nullable = bindingConfiguration([a])
        nullable.collections[2].references = [ContentReference("/author", to: "authors", nullable: true),
            ContentReference("/tags/*", to: "tags", nullable: true), ContentReference("/editor", to: "authors", nullable: true),
            ContentReference("/missing", to: "authors", nullable: true)]
        #expect(one.generation != (try await root.load(nullable)).generation)
        #expect(one.generation != (try await root.load(bindingConfiguration([c]))).generation)
        #expect(one.generation != (try await root.load(bindingConfiguration([a], limits: .init(maxReferenceItems: 7)))).generation)
        let ab = bindingDefinition([.reference("a", at: "/author"), .reference("b", at: "/editor")], transform: ".")
        let ba = bindingDefinition([.reference("b", at: "/editor"), .reference("a", at: "/author")], transform: ".")
        #expect((try await root.load(bindingConfiguration([ab]))).generation != (try await root.load(bindingConfiguration([ba]))).generation)
    }

    @Test("a failed reload retains the preceding prepared data and annotations")
    func atomicReload() async throws {
        var files = bindingFiles
        files["output.schema.json"] = #"{"$schema":"https://json-schema.org/draft/2020-12/schema","type":"object","properties":{"title":{"title":"Old title"}}}"#
        let root = try TempContent(files)
        let definition = ContentMaterializationDefinition("articles", from: "posts", transform: bindingQuery,
            schema: "output.schema.json", bindings: baseBindings, executionLimits: .init())
        let store = ContentStore(root: root.url, configuration: bindingConfiguration([definition]))
        let prior = try await store.reload()
        try root.write("authors/a.json", #"{"slug":"\u00e9","name":"Changed","score":9007199254740993.25}"#)
        let changedAuthor = try await store.reload()
        #expect(prior.generation != changedAuthor.generation)
        #expect(try changedAuthor.entry("articles", id: "p")?.value(at: "/author/name") == .value("Changed"))
        try root.write("output.schema.json", #"{"$schema":"https://json-schema.org/draft/2020-12/schema","type":"object","properties":{"title":{"title":"New title"}}}"#)
        let current = try await store.reload()
        #expect(changedAuthor.generation != current.generation)
        #expect(try prior.annotations(in: "articles")["title"]?.title == "Old title")
        #expect(try current.annotations(in: "articles")["title"]?.title == "New title")
        #expect(try prior.entry("articles", id: "p")?.value(at: "/author/name") == .value("Composed"))
        #expect(try current.entry("articles", id: "p")?.value(at: "/author/name") == .value("Changed"))
        // The first record materializes, then the next valid base record lacks a required binding.
        try root.write("posts/q.json", #"{"title":"Later","editor":null,"tags":[]}"#)
        await #expect(throws: ContentLoadFailure.self) { try await store.reload() }
        #expect(await store.current === current)
        #expect(try await store.current?.annotations(in: "articles")["title"]?.title == "New title")
        try root.remove("posts/q.json")
        try root.write("posts/p.json", #"{"author":"missing","tags":[]}"#)
        await #expect(throws: ContentLoadFailure.self) { try await store.reload() }
        #expect(await store.current === current)
        #expect(try await store.current?.entry("articles", id: "p")?.value(at: "/author/name") == .value("Changed"))
        #expect(try await store.current?.annotations(in: "articles")["title"]?.title == "New title")
    }
}
