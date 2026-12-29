import ContentCollections
import DirectoryCapture
import Foundation

/// One way from a directory to a snapshot, in steps that follow each other and never overlap.
public struct LoadCase: Sendable {
    public let dataset: Dataset, options: Dataset.Options
    /// The bounds of the copy. The load has the limits of the manifest.
    public let limits: ContentLimits
    let directory: URL

    /// `directory` was written by the same `dataset`.
    public init(_ dataset: Dataset, options: Dataset.Options = .init(), limits: ContentLimits? = nil, in directory: URL) {
        self.dataset = dataset; self.options = options; self.directory = directory
        self.limits = limits ?? (options.raisesLimits ? ContentLimits(maxFileBytes: Dataset.raisedBytes) : .default)
    }

    public struct Phases: Sendable {
        public init() {}
        /// Listing and copying the directory.
        public var read = Duration.zero
        /// Parsing, validation, references, preparation and the generation. The library runs these as one step.
        public var load = Duration.zero
        public var total: Duration { read + load }
    }

    /// Copies the content into memory. Nothing here parses a record.
    public func capture(_ phases: inout Phases) throws -> ContentMemoryFileTree {
        let clock = ContinuousClock(), start = clock.now
        let files = try ContentMemoryFileTree.captureFiles(directory.appendingPathComponent("content"), limits: limits)
        phases.read = start.duration(to: clock.now)
        return try ContentMemoryFileTree(files.merging(dataset.projectFiles(options)) { _, new in new })
    }

    /// Captures and loads once.
    public func run() async throws -> (snapshot: ContentSnapshot, phases: Phases) {
        var phases = Phases()
        let files = try capture(&phases)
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
