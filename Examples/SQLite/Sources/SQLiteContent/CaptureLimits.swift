import SQLiteSwift

/// The bounds of one capture. All are finite; exceeding any of them rejects the whole capture.
public struct CaptureLimits: Sendable, Hashable {
    public var maxFiles: Int
    /// The size of one file. A larger one is found by its length, before its bytes are read.
    public var maxFileBytes: Int
    /// The rows of all record queries together.
    public var maxRecords: Int
    /// The bytes of all paths, files and query results together, and again of all files and written records.
    public var maxTotalBytes: Int
    /// Wall-clock time for the read transaction, including the wait for a connection or a lock.
    public var timeout: Duration
    /// SQLite virtual-machine instructions for the read transaction.
    public var maxInstructions: Int

    public init(maxFiles: Int = 10_000, maxFileBytes: Int = 1 << 20, maxRecords: Int = 50_000,
                maxTotalBytes: Int = 16 << 20, timeout: Duration = .seconds(5), maxInstructions: Int = 50_000_000) {
        self.maxFiles = maxFiles; self.maxFileBytes = maxFileBytes; self.maxRecords = maxRecords
        self.maxTotalBytes = maxTotalBytes
        self.timeout = timeout; self.maxInstructions = maxInstructions
    }

    var operation: SQLiteOperationLimits { SQLiteOperationLimits(timeout: timeout, maxInstructions: maxInstructions) }
}
