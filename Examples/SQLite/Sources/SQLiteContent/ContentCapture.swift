import ContentCollections
import SQLiteSwift

/// One captured revision: plain memory, independent of the database it came from.
public struct CapturedContent: Sendable {
    /// The revision marker that was committed together with the files.
    public let revision: String
    public let files: ContentMemoryFileTree
}

/// Copies one revision of a content project out of a SQLite database.
///
/// The database has two tables. `meta(key, value)` holds the text `revision`. `resources(path, bytes, published)` holds
/// the files; only rows with `published = 1` are read.
///
/// the files; only rows with `published = 1` are read. `queries` add files whose records come from other tables.
///
/// A capture has two steps. `read` runs inside one bounded read transaction and returns owned values. `content(from:)`
/// checks them after the transaction has ended. Nothing is parsed, rendered or loaded while the database is held, and
/// the `ContentFileTree` that comes out never touches it.
public struct ContentCapture: Sendable {
    static let revisionSQL = "SELECT value FROM meta WHERE key = 'revision'"
    static let largestSQL = "SELECT max(length(bytes)) FROM resources WHERE published = 1"
    static let filesSQL = "SELECT path, bytes FROM resources WHERE published = 1 ORDER BY path"

    public var limits: CaptureLimits
    /// Each adds one file. A resource at, above or below that path rejects the capture.
    public var queries: [RecordQuery]

    public init(limits: CaptureLimits = CaptureLimits(), queries: [RecordQuery] = []) {
        self.limits = limits; self.queries = queries
    }

    /// What the capture reads and calls. A source opened by `capture(contentsOf:mode:)` permits nothing else.
    public var tables: Set<String> { queries.reduce(["meta", "resources"]) { $0.union($1.tables) } }
    public var functions: Set<String> { queries.reduce(["length", "max"]) { $0.union($1.functions) } }

    /// The unchecked result of one read transaction.
    public struct Rows: Sendable {
        var revision: [SQLiteRawRow] = []
        var largestFile = SQLiteRawValue.null
        var files: [SQLiteRawRow] = []
        /// One result per query, in the order of `queries`.
        public internal(set) var records: [[SQLiteRawRow]] = []
        /// The query that failed. Its error is kept, because the transaction can only throw SQLite errors.
        var failure: (query: String, error: SQLiteError)?
    }

    // MARK: Inside the read transaction

    /// Reads everything the capture needs. Call it once, inside one `read` of a source or a database.
    public func read(_ transaction: SQLiteTransaction) throws(SQLiteError) -> Rows {
        var rows = Rows()
        let hardLimit = transaction.limits.hardMaxResultBytes
        rows.revision = try transaction.queryRaw(Self.revisionSQL, limits: SQLiteQueryLimits(maxRows: 2, maxBytes: min(1024, hardLimit)))
        // `length` of a BLOB comes from the row header, so an oversized file is refused without loading it.
        rows.largestFile = try transaction.queryRaw(Self.largestSQL).first?.values.first ?? .null
        if case .integer(let bytes) = rows.largestFile, bytes > limits.maxFileBytes { return rows }
        rows.files = try transaction.queryRaw(Self.filesSQL, limits: SQLiteQueryLimits(maxRows: limits.maxFiles, maxBytes: min(limits.maxTotalBytes, hardLimit)))
        // Every query gets what the ones before it left. SQLiteSwift wants at least 1; `content` checks the sums.
        var bytes = limits.maxTotalBytes - Self.byteCount(rows.files), records = limits.maxRecords
        for query in queries {
            do throws(SQLiteError) {
                let result = try transaction.queryRaw(query.sql, query.bindings, limits: SQLiteQueryLimits(
                    maxRows: max(1, records), maxBytes: min(max(1, bytes), hardLimit)))
                bytes -= Self.byteCount(result); records -= result.count
                rows.records.append(result)
            } catch {
                rows.failure = (query.name, error)
                return rows
            }
        }
        return rows
    }

    private static func byteCount(_ rows: [SQLiteRawRow]) -> Int {
        rows.reduce(0) { $1.values.reduce($0) { $0 + $1.byteCount } }
    }

    // MARK: After the read transaction

    /// Checks the rows and builds the file tree. Any problem rejects all of them.
    public func content(from rows: Rows) throws -> CapturedContent {
        if let failure = rows.failure { throw Self.contentError(failure.error, query: failure.query) }
        guard rows.revision.count == 1, case .text(let marker)? = rows.revision[0].values.first,
              let revision = String(validating: marker, as: UTF8.self), !revision.isEmpty else {
            throw ContentError(.readFailed, "the database has no single text revision")
        }
        if case .integer(let bytes) = rows.largestFile, bytes > limits.maxFileBytes {
            throw ContentError(.limitExceeded, "a resource has \(bytes) bytes; the limit is \(limits.maxFileBytes)")
        }
        guard rows.records.count == queries.count else {
            throw ContentError(.configuration, "the rows were read by a capture with other queries")
        }
        guard rows.records.reduce(0, { $0 + $1.count }) <= limits.maxRecords else {
            throw ContentError(.limitExceeded, "the record queries return more than maxRecords rows")
        }
        guard rows.records.reduce(Self.byteCount(rows.files), { $0 + Self.byteCount($1) }) <= limits.maxTotalBytes else {
            throw ContentError(.limitExceeded, "the capture exceeds maxTotalBytes")
        }
        var paths = PathSet()
        for query in queries { try paths.insert(Array(query.file.utf8), origin: "the output of query '\(query.name)'") }
        var files: [String: [UInt8]] = [:]
        var total = 0
        for (index, row) in rows.files.enumerated() {
            try Task.checkCancellation()
            guard case .text(let path) = row.values[0] else {
                throw ContentError(.readFailed, "the path of resource \(index) is not text")
            }
            let key = try paths.insert(path, origin: "resource \(index)")
            guard case .blob(let bytes) = row.values[1] else {
                throw ContentError(.readFailed, "the bytes of this resource are not a BLOB", location: ContentLocation(file: key))
            }
            files[key] = bytes
            total += path.count + bytes.count
        }
        for (query, records) in zip(queries, rows.records) {
            let bytes = try query.project(records, maxBytes: limits.maxTotalBytes - total)
            files[query.file] = bytes
            total += bytes.count
        }
        return CapturedContent(revision: revision, files: try ContentMemoryFileTree(files))
    }

    // MARK: Complete captures

    /// Captures from a database the caller owns and keeps open.
    public func capture(from database: SQLiteDatabase) async throws -> CapturedContent {
        try content(from: await Self.mappingErrors { () async throws(SQLiteError) in
            try await database.read(limits: limits.operation) { (tx) throws(SQLiteError) in try read(tx) }
        })
    }

    /// Captures from an open read-only source.
    public func capture(from source: SQLiteSource) async throws -> CapturedContent {
        try content(from: await Self.mappingErrors { () async throws(SQLiteError) in
            try await source.read(limits: limits.operation) { (tx) throws(SQLiteError) in try read(tx) }
        })
    }

    /// Opens the database file read-only, captures one revision and closes the file before it returns.
    ///
    /// Use `.immutable` only for a sealed file that nothing writes any more, and `.live` otherwise.
    public func capture(contentsOf path: String, mode: SQLiteSourceMode) async throws -> CapturedContent {
        let rows = try await Self.mappingErrors { () async throws(SQLiteError) in
            let source = try await SQLiteSource.open(configuration(path: path, mode: mode))
            do throws(SQLiteError) {
                let rows = try await source.read { (tx) throws(SQLiteError) in try read(tx) }
                await source.close()
                return rows
            } catch {
                await source.close()
                throw error
            }
        }
        return try content(from: rows)
    }

    /// A read-only configuration that permits exactly the tables and functions of this capture, within its limits.
    public func configuration(path: String, mode: SQLiteSourceMode) -> SQLiteSourceConfiguration {
        var configuration = SQLiteSourceConfiguration(path: path, mode: mode)
        configuration.confinement = SQLiteConfinement(tables: .only(tables), functions: functions)
        configuration.operationLimits = limits.operation
        // The hard limit also bounds statements and single rows, so it has a floor. `read` applies the exact total.
        let hardLimit = max(limits.maxTotalBytes, 1 << 16)
        configuration.limits = SQLiteLimits(defaultMaxResultBytes: min(1 << 20, hardLimit), hardMaxResultBytes: hardLimit)
        return configuration
    }

    static func mappingErrors<T>(_ body: () async throws(SQLiteError) -> T) async throws -> T {
        do throws(SQLiteError) { return try await body() } catch { throw contentError(error) }
    }

    /// A `ContentError` that names only the code of a database error. SQLite's own messages can contain statements,
    /// values and absolute paths. A cancelled task gets `CancellationError`, as it does from the loader.
    static func contentError(_ error: SQLiteError, query: String? = nil) -> any Error {
        if error.code == .interrupted, Task.isCancelled { return CancellationError() }
        let isLimit = [.deadlineExceeded, .instructionLimitExceeded, .resultTooLarge, .rowLimitExceeded, .tooBig].contains(error.code)
        return ContentError(isLimit ? .limitExceeded : .readFailed,
                            "the database capture failed\(query.map { " in query '\($0)'" } ?? ""): \(error.code)")
    }
}
