import ContentCollections
import DirectoryCapture
import Foundation
import SQLiteContent
import SQLiteSwift

/// Where the records come from.
public enum LoadSource: String, Sendable, CaseIterable {
    /// Record files in a directory.
    case directory
    /// The same files as BLOBs in a table.
    case stored
    /// Rows, turned into the same files by `RecordQuery`.
    case query
}

/// One way from a source to a snapshot, in steps that follow each other and never overlap.
public struct LoadCase: Sendable {
    public let dataset: Dataset, source: LoadSource, options: Dataset.Options
    let directory: URL

    /// `directory` was written by the same `dataset`.
    public init(_ dataset: Dataset, source: LoadSource, options: Dataset.Options = .init(), in directory: URL) {
        self.dataset = dataset; self.source = source; self.options = options; self.directory = directory
    }

    public struct Phases: Sendable {
        public init() {}
        /// Opening the source, the transaction and closing, or reading the directory.
        public var read = Duration.zero
        /// The part of `read` inside the read transaction. Zero for a directory.
        public var transaction = Duration.zero
        /// Checking the rows and writing them as JSON.
        public var project = Duration.zero
        /// Parsing, validation, references, preparation and the generation. The library runs these as one step.
        public var load = Duration.zero
        public var total: Duration { read + project + load }
    }

    /// The limits that the capture has by default, or larger ones.
    public var captureLimits: CaptureLimits {
        options.raisesLimits
            ? CaptureLimits(maxFileBytes: Dataset.raisedBytes, maxRecords: 1_000_000, maxTotalBytes: Dataset.raisedBytes, timeout: .seconds(60),
                            maxInstructions: 1_000_000_000)
            : CaptureLimits()
    }

    /// The queries for the rows: one for the authors and one for each file of passages.
    public var queries: [RecordQuery] {
        [RecordQuery("authors", file: "authors.json", sql: "SELECT id, name FROM author ORDER BY id",
                     columns: [.init("id", .text), .init("name", .text)], tables: ["author"])]
        + dataset.shards.enumerated().map { index, shard in
            RecordQuery("passages-\(index + 1)", file: dataset.file(ofShard: index),
                        sql: "SELECT id, position, author, title, weight, serial, body FROM passage WHERE position BETWEEN ? AND ? ORDER BY position",
                        bindings: [.integer(Int64(shard.lowerBound)), .integer(Int64(shard.upperBound))],
                        columns: [.init("id", .text), .init("position", .integer), .init("author", .text), .init("title", .text),
                                  .init("weight", .json), .init("serial", .integer), .init("body", .text)],
                        tables: ["passage"])
        }
    }

    /// Copies the content into memory. Nothing here parses a record.
    public func capture(_ phases: inout Phases) async throws -> ContentMemoryFileTree {
        let clock = ContinuousClock(), project = dataset.projectFiles(options)
        if source == .directory {
            let start = clock.now
            let limits = options.raisesLimits ? ContentLimits(maxFileBytes: Dataset.raisedBytes) : .default
            let files = try ContentMemoryFileTree.captureFiles(directory.appendingPathComponent("content"), limits: limits)
            phases.read = start.duration(to: clock.now)
            return try ContentMemoryFileTree(files.merging(project) { _, new in new })
        }
        let capture = source == .stored
            ? ContentCapture(limits: captureLimits, files: project)
            : ContentCapture(limits: captureLimits, layout: CaptureLayout(revisionSQL: CaptureLayout.resources.revisionSQL, tables: ["meta"]),
                             files: project, queries: queries)
        var start = clock.now
        let database = try await SQLiteSource.open(capture.configuration(path: directory.appendingPathComponent("content.sqlite").path, mode: .immutable))
        let result: Result<(ContentCapture.Rows, Duration), SQLiteError>
        do throws(SQLiteError) {
            result = .success(try await database.read { (tx) throws(SQLiteError) in
                let begin = clock.now
                return (try capture.read(tx), begin.duration(to: clock.now))
            })
        } catch { result = .failure(error) }
        await database.close()
        let (rows, transaction) = try result.get()
        phases.read = start.duration(to: clock.now)
        phases.transaction = transaction
        start = clock.now
        let content = try capture.content(from: rows)
        phases.project = start.duration(to: clock.now)
        return content.files
    }

    /// Captures and loads once.
    public func run() async throws -> (snapshot: ContentSnapshot, phases: Phases) {
        var phases = Phases()
        let files = try await capture(&phases)
        let clock = ContinuousClock(), start = clock.now
        let snapshot = try await ContentLoader(files: files, configuration: .manifest(files: files)).load()
        phases.load = start.duration(to: clock.now)
        return (snapshot, phases)
    }

    /// Compares a snapshot with the generator. It throws at the first difference.
    public func verify(_ snapshot: ContentSnapshot) throws {
        struct Mismatch: Error, CustomStringConvertible { let description: String }
        struct Passage: Decodable, Equatable {
            let id: String, position: Int, author: String, title: String, weight: Decimal, serial: Int64, body: String
        }
        struct Article: Decodable { let headline: String, by: String, position: Int }
        let records = try snapshot.records("passages"), names = Dictionary(uniqueKeysWithValues: dataset.authors.map { ($0.id, $0.name) })
        guard records.count == dataset.count else { throw Mismatch(description: "\(records.count) passages, expected \(dataset.count)") }
        let articles = options.prepares ? try snapshot.records("articles") : nil
        for (index, record) in records.enumerated() {
            let made = dataset.passage(index + 1)
            let expected = Passage(id: made.id, position: made.position, author: made.author, title: made.title,
                                   weight: Decimal(string: made.weight) ?? .nan, serial: made.serial, body: made.body)
            guard try record.decode(Passage.self) == expected, try snapshot.resolve(record, at: "/author")?.id == made.author else {
                throw Mismatch(description: "passage \(index + 1) differs")
            }
            if let articles {
                let article = try articles[index].decode(Article.self)
                guard article.headline == made.title, article.by == names[made.author], article.position == made.position else {
                    throw Mismatch(description: "article \(index + 1) differs")
                }
            }
        }
    }
}
