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
/// A capture has two steps. `read` runs inside one bounded read transaction and returns owned values. `content(from:)`
/// checks them after the transaction has ended. Nothing is parsed, rendered or loaded while the database is held, and
/// the `ContentFileTree` that comes out never touches it.
public struct ContentCapture: Sendable {
    /// What the statements below read and call. A source opened by `capture(contentsOf:mode:)` permits nothing else.
    public static let tables: Set<String> = ["meta", "resources"]
    public static let functions: Set<String> = ["length", "max"]

    static let revisionSQL = "SELECT value FROM meta WHERE key = 'revision'"
    static let largestSQL = "SELECT max(length(bytes)) FROM resources WHERE published = 1"
    static let filesSQL = "SELECT path, bytes FROM resources WHERE published = 1 ORDER BY path"

    public var limits: CaptureLimits
    /// Paths the host will add itself. A resource with such a path, or above or below it, rejects the capture.
    public var reservedPaths: [String]

    public init(limits: CaptureLimits = CaptureLimits(), reservedPaths: [String] = []) {
        self.limits = limits; self.reservedPaths = reservedPaths
    }

    /// The unchecked rows of one read transaction.
    public struct Rows: Sendable {
        var revision: [SQLiteRawRow]
        var largestFile: SQLiteRawValue
        var files: [SQLiteRawRow]
    }

    // MARK: Inside the read transaction

    /// Reads everything the capture needs. Call it once, inside one `read` of a source or a database.
    public func read(_ transaction: SQLiteTransaction) throws(SQLiteError) -> Rows {
        let hardLimit = transaction.limits.hardMaxResultBytes
        let revision = try transaction.queryRaw(Self.revisionSQL, limits: SQLiteQueryLimits(maxRows: 2, maxBytes: min(1024, hardLimit)))
        // `length` of a BLOB comes from the row header, so an oversized file is refused without loading it.
        let largest = try transaction.queryRaw(Self.largestSQL).first?.values.first ?? .null
        if case .integer(let bytes) = largest, bytes > limits.maxFileBytes {
            return Rows(revision: revision, largestFile: largest, files: [])
        }
        let total = min(limits.maxTotalBytes, hardLimit)
        let files = try transaction.queryRaw(Self.filesSQL, limits: SQLiteQueryLimits(maxRows: limits.maxFiles, maxBytes: total))
        return Rows(revision: revision, largestFile: largest, files: files)
    }

    // MARK: After the read transaction

    /// Checks the rows and builds the file tree. Any problem rejects all of them.
    public func content(from rows: Rows) throws -> CapturedContent {
        guard rows.revision.count == 1, case .text(let marker)? = rows.revision[0].values.first,
              let revision = String(validating: marker, as: UTF8.self), !revision.isEmpty else {
            throw ContentError(.readFailed, "the database has no single text revision")
        }
        if case .integer(let bytes) = rows.largestFile, bytes > limits.maxFileBytes {
            throw ContentError(.limitExceeded, "a resource has \(bytes) bytes; the limit is \(limits.maxFileBytes)")
        }
        var paths = PathSet()
        for path in reservedPaths { try paths.insert(Array(path.utf8), origin: "a reserved path") }
        var files: [String: [UInt8]] = [:]
        for (index, row) in rows.files.enumerated() {
            try Task.checkCancellation()
            guard case .text(let path) = row.values[0] else {
                throw ContentError(.readFailed, "the path of resource \(index) is not text")
            }
            let key = try paths.insert(path, origin: "resource \(index)")
            guard case .blob(let bytes) = row.values[1] else {
                throw ContentError(.readFailed, "the bytes of this resource are not a BLOB", location: ContentLocation(file: key))
            }
            // A length measured on a value that is not a BLOB counts characters, so the size is checked again.
            guard bytes.count <= limits.maxFileBytes else {
                throw ContentError(.limitExceeded, "resource exceeds maxFileBytes", location: ContentLocation(file: key))
            }
            files[key] = bytes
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
        configuration.confinement = SQLiteConfinement(tables: .only(Self.tables), functions: Self.functions)
        configuration.operationLimits = limits.operation
        // The hard limit also bounds statements and single rows, so it has a floor. `read` applies the exact total.
        let hardLimit = max(limits.maxTotalBytes, 1 << 16)
        configuration.limits = SQLiteLimits(defaultMaxResultBytes: min(1 << 20, hardLimit), hardMaxResultBytes: hardLimit)
        return configuration
    }

    /// Turns a database error into a `ContentError` that names only its code. SQLite's own messages can contain
    /// statements, values and absolute paths. A cancelled task gets `CancellationError`, as it does from the loader.
    static func mappingErrors<T>(_ body: () async throws(SQLiteError) -> T) async throws -> T {
        do throws(SQLiteError) { return try await body() } catch {
            if error.code == .interrupted, Task.isCancelled { throw CancellationError() }
            let isLimit = [.deadlineExceeded, .instructionLimitExceeded, .resultTooLarge, .rowLimitExceeded, .tooBig].contains(error.code)
            throw ContentError(isLimit ? .limitExceeded : .readFailed, "the database capture failed: \(error.code)")
        }
    }
}
