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
    /// Maximum directory entries visited across all source discovery in one load.
    public var maxVisitedEntries: Int
    /// Maximum directories opened across all source discovery in one load.
    public var maxVisitedDirectories: Int
    /// Maximum descent depth below a source directory (the source itself is depth zero).
    public var maxTraversalDepth: Int
    /// Maximum aggregate glob matching work across all source discovery in one load.
    public var maxGlobMatchWork: Int
    /// Maximum ordinary reference traversal steps across one load.
    public var maxReferenceWork: Int
    /// Maximum ordinary reference occurrences across one load.
    public var maxReferenceOccurrences: Int
    /// Maximum view-preparation work across one load.
    public var maxViewWork: Int
    /// Maximum retained group memberships across all views in one load.
    public var maxGroupMemberships: Int

    /// Creates limits. Parameters you leave out keep the value they have in ``default``; lower them for untrusted
    /// or embedded content.
    public init(maxFileBytes: Int = 8 << 20, maxTotalBytes: Int = 256 << 20, maxFiles: Int = 50_000,
                maxEntries: Int = 200_000, maxDepth: Int = 128, maxErrors: Int = 100,
                maxVisitedEntries: Int = 200_000, maxVisitedDirectories: Int = 50_000,
                maxTraversalDepth: Int = 128, maxGlobMatchWork: Int = 10_000_000,
                maxReferenceWork: Int = 10_000_000, maxReferenceOccurrences: Int = 1_000_000,
                maxViewWork: Int = 10_000_000, maxGroupMemberships: Int = 1_000_000) {
        self.maxFileBytes = maxFileBytes; self.maxTotalBytes = maxTotalBytes; self.maxFiles = maxFiles
        self.maxEntries = maxEntries; self.maxDepth = maxDepth; self.maxErrors = maxErrors
        self.maxVisitedEntries = maxVisitedEntries; self.maxVisitedDirectories = maxVisitedDirectories
        self.maxTraversalDepth = maxTraversalDepth
        self.maxGlobMatchWork = maxGlobMatchWork
        self.maxReferenceWork = maxReferenceWork; self.maxReferenceOccurrences = maxReferenceOccurrences
        self.maxViewWork = maxViewWork; self.maxGroupMemberships = maxGroupMemberships
    }

    /// The default limits.
    public static let `default` = ContentLimits()

    func validate() throws(ContentError) {
        let values: [(String, Int)] = [("maxFileBytes", maxFileBytes), ("maxTotalBytes", maxTotalBytes),
                                       ("maxFiles", maxFiles), ("maxEntries", maxEntries),
                                       ("maxDepth", maxDepth), ("maxErrors", maxErrors),
                                       ("maxVisitedEntries", maxVisitedEntries),
                                       ("maxVisitedDirectories", maxVisitedDirectories),
                                       ("maxTraversalDepth", maxTraversalDepth), ("maxGlobMatchWork", maxGlobMatchWork),
                                       ("maxReferenceWork", maxReferenceWork), ("maxReferenceOccurrences", maxReferenceOccurrences),
                                       ("maxViewWork", maxViewWork), ("maxGroupMemberships", maxGroupMemberships)]
        for (name, value) in values where value < 1 {
            throw ContentError(.configuration, "limit \(name) must be at least 1")
        }
    }
}
