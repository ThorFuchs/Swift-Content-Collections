import ContentCollections
import Foundation
import LoadCases
import Testing

private func withData<T>(_ dataset: Dataset, _ body: (URL) async throws -> T) async throws -> T {
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent("load-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: directory) }
    try dataset.write(to: directory)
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

    @Test("the directory gives the generation of the generated files and equal records, with and without prepared ones", arguments: [nil, 25])
    func equalContent(shardSize: Int?) async throws {
        let dataset = Dataset(count: 60, shardSize: shardSize)
        try await withData(dataset) { directory in
            for prepares in [false, true] {
                let test = LoadCase(dataset, options: .init(prepares: prepares), in: directory)
                let snapshot = try await test.run().snapshot
                try test.verify(snapshot)
                let made = try ContentMemoryFileTree(dataset.recordFiles().merging(dataset.projectFiles(test.options)) { $1 })
                #expect(try await ContentStore(files: made).reload().generation == snapshot.generation)
            }
        }
    }

    @Test("the comparison with the generator notices a different record")
    func verification() async throws {
        let dataset = Dataset(count: 20)
        try await withData(dataset) { directory in
            let test = LoadCase(dataset, in: directory)
            let file = directory.appendingPathComponent("content/passages/000001.json")
            let text = try String(contentsOf: file, encoding: .utf8)
            try text.replacing(#""position":7"#, with: #""position":8"#).write(to: file, atomically: true, encoding: .utf8)
            let snapshot = try await test.run().snapshot
            #expect(throws: (any Error).self) { try test.verify(snapshot) }
        }
    }

    @Test("a file above the limit refuses the capture and keeps the snapshot; smaller files and raised limits do not")
    func limits() async throws {
        let small = Dataset(count: 20), large = Dataset(count: 500), sharded = Dataset(count: 500, shardSize: 100)
        let limits = ContentLimits(maxFileBytes: 100_000)
        func files(_ dataset: Dataset, _ limits: ContentLimits, from directory: URL) throws -> ContentMemoryFileTree {
            var phases = LoadCase.Phases()
            return try LoadCase(dataset, limits: limits, in: directory).capture(&phases)
        }
        let store = ContentStore(files: try ContentMemoryFileTree([:]))
        let first = try await withData(small) { try await store.reload(files: files(small, limits, from: $0)) }
        try await withData(large) { directory in
            let error = await #expect(throws: ContentError.self) { try await store.reload(files: files(large, limits, from: directory)) }
            #expect(error?.code == .limitExceeded)
            #expect(await store.current === first)
            // Nothing is cut off: larger limits give the whole file.
            let whole = try files(large, .default, from: directory)
            #expect(try whole.readFile(at: ["passages", "000001.json"], maximum: .max) == large.recordFiles()["passages/000001.json"])
        }
        try await withData(sharded) { directory in _ = try files(sharded, limits, from: directory) }
    }

    @Test("a cancelled refresh keeps the snapshot")
    func cancellation() async throws {
        let dataset = Dataset(count: 60)
        try await withData(dataset) { directory in
            var phases = LoadCase.Phases()
            let files = try LoadCase(dataset, in: directory).capture(&phases), store = ContentStore(files: files)
            let first = try await store.reload()
            let cancelled = Task {
                withUnsafeCurrentTask { $0?.cancel() }
                try await store.reload(files: files)
            }
            await #expect(throws: CancellationError.self) { try await cancelled.value }
            #expect(await store.current === first)
        }
    }
}
