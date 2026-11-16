/// Logical bounds for one load. Exceeding any of them fails the load with `limitExceeded`.
///
/// These are not hard memory guarantees; they keep malformed or unexpected input from growing without bound.
public struct ContentLimits: Sendable, Hashable {
    /// Maximum bytes per file.
    public var maxFileBytes: Int
    /// Maximum bytes across all files of one load, including schema files.
    public var maxTotalBytes: Int
    /// Maximum number of files read in one load.
    public var maxFiles: Int
    /// Maximum number of entries across all collections.
    public var maxEntries: Int
    /// Maximum JSON nesting depth (root container is depth 1).
    public var maxDepth: Int
    /// Maximum number of errors collected before a load reports a truncated failure.
    public var maxErrors: Int

    public init(maxFileBytes: Int = 8 << 20, maxTotalBytes: Int = 256 << 20, maxFiles: Int = 50_000,
                maxEntries: Int = 200_000, maxDepth: Int = 128, maxErrors: Int = 100) {
        self.maxFileBytes = maxFileBytes; self.maxTotalBytes = maxTotalBytes; self.maxFiles = maxFiles
        self.maxEntries = maxEntries; self.maxDepth = maxDepth; self.maxErrors = maxErrors
    }

    public static let `default` = ContentLimits()

    func validate() throws(ContentError) {
        let values: [(String, Int)] = [("maxFileBytes", maxFileBytes), ("maxTotalBytes", maxTotalBytes),
                                       ("maxFiles", maxFiles), ("maxEntries", maxEntries),
                                       ("maxDepth", maxDepth), ("maxErrors", maxErrors)]
        for (name, value) in values where value < 1 {
            throw ContentError(.configuration, "limit \(name) must be at least 1")
        }
    }
}
