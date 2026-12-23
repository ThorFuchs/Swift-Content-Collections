import ContentCollections
import Foundation
import LoadCases
import SQLiteContent
import Testing

private func withData<T>(_ dataset: Dataset, _ body: (URL) async throws -> T) async throws -> T {
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent("load-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: directory) }
    try await dataset.write(to: directory)
    return try await body(directory)
}

@Suite struct LoadCasesTests {
    @Test("the generator gives fixed bytes with Unicode, escapes and exact numbers")
    func generator() throws {
        let dataset = Dataset(count: 7, shardSize: 3)
        let files = dataset.recordFiles()
        #expect(files.keys.sorted() == ["authors.json", "passages/000001.json", "passages/000002.json", "passages/000003.json"])
        #expect(files == Dataset(count: 7, shardSize: 3).recordFiles())
        // A passage is the same in a larger set with as many authors.
        #expect(dataset.passage(3).body == Dataset(count: 40).passage(3).body)
        #expect(dataset.passage(1).serial == 9_007_199_254_740_994)
        // Foundation reads it as well.
        struct Record: Decodable { let id: String, title: String, weight: Decimal }
        let records = try JSONDecoder().decode([Record].self, from: Data(files["passages/000001.json"] ?? []))
        #expect(records.map(\.id) == ["p000001", "p000002", "p000003"])
        #expect(records.map(\.title) == (1...3).map { dataset.passage($0).title })
    }

    @Test("directory, stored files and rows give the same generation, with and without prepared records", arguments: [nil, 25])
    func equalContent(shardSize: Int?) async throws {
        let dataset = Dataset(count: 60, shardSize: shardSize)
        try await withData(dataset) { directory in
            for prepares in [false, true] {
                var generations = Set<ContentGeneration>()
                for source in LoadSource.allCases {
                    let test = LoadCase(dataset, source: source, options: .init(prepares: prepares), in: directory)
                    let (snapshot, phases) = try await test.run()
                    try test.verify(snapshot)
                    generations.insert(snapshot.generation)
                    #expect(phases.transaction <= phases.read)
                    #expect((source == .directory) == (phases.transaction == .zero))
                }
                #expect(generations.count == 1)
            }
        }
    }

    @Test("the comparison with the generator notices a different record")
    func verification() async throws {
        let dataset = Dataset(count: 20)
        try await withData(dataset) { directory in
            let test = LoadCase(dataset, source: .directory, in: directory)
            let file = directory.appendingPathComponent("content/passages/000001.json")
            let text = try String(contentsOf: file, encoding: .utf8)
            try text.replacing(#""position":7"#, with: #""position":8"#).write(to: file, atomically: true, encoding: .utf8)
            let snapshot = try await test.run().snapshot
            #expect(throws: (any Error).self) { try test.verify(snapshot) }
        }
    }

    /// 5,000 records in one file exceed 1 MiB, the default for a stored file.
    @Test("the default limits refuse a large stored file and keep the snapshot; smaller files and raised limits do not")
    func limits() async throws {
        let small = Dataset(count: 20), large = Dataset(count: 5000)
        let store = ContentStore(files: try ContentMemoryFileTree([:]))
        func files(_ dataset: Dataset, _ options: Dataset.Options = .init(), from directory: URL) async throws -> ContentMemoryFileTree {
            var phases = LoadCase.Phases()
            return try await LoadCase(dataset, source: .stored, options: options, in: directory).capture(&phases)
        }
        let first = try await withData(small) { try await store.reload(files: files(small, from: $0)) }
        try await withData(large) { directory in
            let error = await #expect(throws: ContentError.self) { try await store.reload(files: files(large, from: directory)) }
            #expect(error?.code == .limitExceeded)
            #expect(await store.current === first)
            // Nothing is cut off: the raised limits give the whole file.
            let raised = try await files(large, .init(raisesLimits: true), from: directory)
            #expect(try raised.readFile(at: ["passages", "000001.json"], maximum: .max) == large.recordFiles()["passages/000001.json"])
        }
        let sharded = Dataset(count: 5000, shardSize: 1000)
        try await withData(sharded) { directory in _ = try await files(sharded, from: directory) }
    }

    @Test("too many rows are refused, not cut off, and a cancelled refresh keeps the snapshot")
    func rowLimitAndCancellation() async throws {
        let dataset = Dataset(count: 60)
        try await withData(dataset) { directory in
            let test = LoadCase(dataset, source: .query, in: directory)
            let database = directory.appendingPathComponent("content.sqlite").path
            func capture(rows: Int) -> ContentCapture {
                ContentCapture(limits: CaptureLimits(maxRecords: rows), files: dataset.projectFiles(), queries: test.queries)
            }
            // `.resources` also reads the stored files, which are at the same paths. So only the rows are asked for here.
            func content(rows: Int) async throws -> ContentMemoryFileTree {
                var limited = capture(rows: rows)
                limited.layout = CaptureLayout(revisionSQL: CaptureLayout.resources.revisionSQL, tables: ["meta"])
                return try await limited.capture(contentsOf: database, mode: .immutable).files
            }
            // One author and 60 passages.
            let store = ContentStore(files: try await content(rows: 61))
            let first = try await store.reload()
            let error = await #expect(throws: ContentError.self) { try await store.reload(files: content(rows: 60)) }
            #expect(error?.code == .limitExceeded)
            #expect(await store.current === first)

            let files = try await content(rows: 61)
            let cancelled = Task {
                withUnsafeCurrentTask { $0?.cancel() }
                try await store.reload(files: files)
            }
            await #expect(throws: CancellationError.self) { try await cancelled.value }
            #expect(await store.current === first)
        }
    }
}
