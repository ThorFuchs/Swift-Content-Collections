/// Which tables hold the revision and, if there are any, the stored files.
///
/// Each host has its own schema. The statements come from host code only, like those of a `RecordQuery`.
public struct CaptureLayout: Sendable {
    /// Two statements for files kept as rows.
    public struct StoredFiles: Sendable {
        /// The size of the largest file, or NULL. It runs first, so an oversized file is refused before it is read.
        public let largestSQL: String
        /// A TEXT path and a BLOB for each file, in this order.
        public let filesSQL: String

        public init(largestSQL: String, filesSQL: String) { self.largestSQL = largestSQL; self.filesSQL = filesSQL }
    }

    /// One row with one text: the marker that the producer commits together with the content.
    public let revisionSQL: String
    /// Nil if the database holds records only. The manifest and the schemas then come from the host.
    public let storedFiles: StoredFiles?
    /// What these statements read and call.
    public let tables: Set<String>
    public let functions: Set<String>

    public init(revisionSQL: String, storedFiles: StoredFiles? = nil, tables: Set<String>, functions: Set<String> = []) {
        self.revisionSQL = revisionSQL; self.storedFiles = storedFiles; self.tables = tables; self.functions = functions
    }

    /// The tables of `ContentDatabase`: `meta(key, value)` with the key `revision`, and
    /// `resources(path, bytes, published)`, of which only rows with `published = 1` are read.
    public static let resources = CaptureLayout(
        revisionSQL: "SELECT value FROM meta WHERE key = 'revision'",
        storedFiles: StoredFiles(largestSQL: "SELECT max(length(bytes)) FROM resources WHERE published = 1",
                                 filesSQL: "SELECT path, bytes FROM resources WHERE published = 1 ORDER BY path"),
        tables: ["meta", "resources"], functions: ["length", "max"])
}
