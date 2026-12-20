import Foundation

/// Where a load reads its files: the manifest, sources, schemas and transform files.
///
/// `ContentLoader(root:configuration:)` reads a directory on disk. A host that keeps content somewhere else
/// (in memory, in an archive, in a database or behind its own cache) implements this protocol and passes it to
/// ``ContentLoader/init(files:configuration:)``, ``ContentStore/init(files:configuration:)`` or
/// ``ContentConfiguration/manifest(_:files:formats:)``. ``ContentMemoryFileTree`` is the built-in in-memory tree.
///
/// Paths are root-relative component arrays that the loader has already validated: no component is empty,
/// `.` or `..`, and none contains `/` or NUL. The loader does all glob matching, ordering, limit accounting and
/// hashing itself, so two trees with the same files and bytes produce the same generation.
///
/// A tree should be a stable view for the duration of one load. It is called synchronously from the loading
/// task, may be called again for the same path, and must not block on the caller's actor.
public protocol ContentFileTree: Sendable {
    /// The entries of the directory at `path` (`[]` is the root), in any order.
    ///
    /// - Parameters:
    ///   - path: Root-relative path components of the directory.
    ///   - maximumEntries: The loader stops once a load has visited more entries than its
    ///     `maxVisitedEntries` limit. A tree may stop listing after `maximumEntries + 1` entries.
    /// - Throws: ``ContentError`` with code `fileNotFound` when there is no directory at `path`, `readFailed`
    ///   when it cannot be listed, `pathOutsideRoot` when it resolves outside the tree, or `limitExceeded`.
    ///   The loader fills in the location. Other errors propagate unchanged.
    func entries(inDirectory path: [String], maximumEntries: Int) throws -> [ContentFileTreeEntry]

    /// The bytes of the file at `path`.
    ///
    /// - Parameters:
    ///   - path: Root-relative path components of the file.
    ///   - maximum: The most bytes the loader admits for this read. A tree may stop reading after
    ///     `maximum + 1` bytes or throw `limitExceeded`; the loader reports the limit that applies.
    /// - Throws: ``ContentError`` with code `fileNotFound` when there is no file at `path` (including when a
    ///   directory is there), `readFailed` when it cannot be read, `pathOutsideRoot` when it resolves outside the
    ///   tree, or `limitExceeded`. The loader fills in the location. Other errors propagate unchanged.
    func readFile(at path: [String], maximum: Int) throws -> [UInt8]
}

/// One entry of a directory in a ``ContentFileTree``.
public struct ContentFileTreeEntry: Sendable, Hashable {
    /// What a directory entry is, as far as the loader is concerned.
    public enum Kind: Sendable, Hashable {
        /// A file the loader may read.
        case file
        /// A directory the loader may descend into.
        case directory
        /// Anything else, such as a symbolic link to a directory. It counts as a visited entry and is never
        /// read or followed.
        case other
    }

    /// The entry's name: not empty, not `.` or `..`, and without `/` or NUL.
    public var name: String
    /// Whether the entry is a file, a directory or something the loader ignores.
    public var kind: Kind

    /// Creates a directory entry.
    public init(name: String, kind: Kind) { self.name = name; self.kind = kind }
}

/// An immutable ``ContentFileTree`` held in memory: for tests, content embedded in a binary, platforms without a
/// file system, or content a host has fetched itself.
///
/// ```swift
/// let files = try ContentMemoryFileTree([
///     "content.json": Array(manifest.utf8),
///     "posts/hello.json": Array(#"{"title":"Hello"}"#.utf8),
/// ])
/// let snapshot = try await ContentLoader(files: files, configuration: .manifest(files: files)).load()
/// ```
public struct ContentMemoryFileTree: ContentFileTree {
    private var files: [String: [UInt8]] = [:]
    private var directories: [String: [ContentFileTreeEntry]] = ["": []]

    /// Creates a tree from root-relative `/`-separated paths and their bytes. Directories are implied by the paths.
    ///
    /// - Throws: ``ContentError`` with code `configuration` or `pathOutsideRoot` for an invalid path, or
    ///   `configuration` when one path is both a file and a directory.
    public init(_ files: [String: [UInt8]]) throws(ContentError) {
        // Sorted so that the first conflict reported does not depend on dictionary order.
        for (text, bytes) in files.sorted(by: { $0.key.utf8.lexicographicallyPrecedes($1.key.utf8) }) {
            let path: RelativePath
            do { path = try RelativePath(text) } catch {
                throw ContentError(error.code, error.message, location: ContentLocation(file: text))
            }
            let key = path.string
            guard self.files[key] == nil, directories[key] == nil else {
                throw ContentError(.configuration, "path is given twice or is both a file and a directory",
                                   location: ContentLocation(file: key))
            }
            for depth in 0..<path.components.count {
                let parent = path.components.prefix(depth).joined(separator: "/")
                let name = path.components[depth]
                let isFile = depth == path.components.count - 1
                if self.files[parent] != nil {
                    throw ContentError(.configuration, "path is both a file and a directory", location: ContentLocation(file: parent))
                }
                if isFile {
                    directories[parent, default: []].append(ContentFileTreeEntry(name: name, kind: .file))
                } else {
                    let child = path.components.prefix(depth + 1).joined(separator: "/")
                    if directories[child] == nil {
                        directories[child] = []
                        directories[parent, default: []].append(ContentFileTreeEntry(name: name, kind: .directory))
                    }
                }
            }
            self.files[key] = bytes
        }
    }

    /// Creates a tree from root-relative paths and UTF-8 text.
    public init(texts: [String: String]) throws(ContentError) {
        try self.init(texts.mapValues { Array($0.utf8) })
    }

    public func entries(inDirectory path: [String], maximumEntries: Int) throws -> [ContentFileTreeEntry] {
        let key = path.joined(separator: "/")
        guard let entries = directories[key] else {
            throw ContentError(.fileNotFound, files[key] == nil ? "source directory does not exist" : "expected a directory but found a file")
        }
        return entries
    }

    public func readFile(at path: [String], maximum: Int) throws -> [UInt8] {
        let key = path.joined(separator: "/")
        guard let bytes = files[key] else {
            throw ContentError(.fileNotFound, directories[key] == nil ? "file does not exist" : "expected a file but found a directory")
        }
        return bytes
    }
}

/// How a loader or store reaches its files: a directory on disk, resolved at each load, or a host tree.
enum ContentFiles: Sendable {
    case directory(URL)
    case tree(any ContentFileTree)

    /// Resolves the directory on every call, so a store sees a root that appears or moves between reloads.
    func resolve() throws(ContentError) -> any ContentFileTree {
        switch self {
        case .directory(let url): try ContentRoot(url)
        case .tree(let tree): tree
        }
    }

    var url: URL? {
        if case .directory(let url) = self { url } else { nil }
    }
}

/// Load-wide discovery counts. All directory entries count, whether or not they match a glob.
struct DirectoryDiscovery {
    var entries = 0
    var directories = 0
    var matchWork = 0
}

extension ContentFileTree {
    /// Reads one file within the loader's allowance. A longer result or a tree's own limit error becomes
    /// `limitExceeded` with `limitMessage`.
    func boundedRead(_ path: RelativePath, maximum: Int, limitMessage: String) throws -> [UInt8] {
        let location = ContentLocation(file: path.string)
        try Task.checkCancellation()
        guard maximum >= 0 else { throw ContentError(.limitExceeded, limitMessage, location: location) }
        let bytes: [UInt8]
        do { bytes = try readFile(at: path.components, maximum: maximum) } catch let error as ContentError {
            if error.code == .limitExceeded { throw ContentError(.limitExceeded, limitMessage, location: location) }
            throw error.filling(collection: nil, location: location)
        }
        guard bytes.count <= maximum else { throw ContentError(.limitExceeded, limitMessage, location: location) }
        return bytes
    }

    /// Lists files below `directory` matching `glob`, as paths relative to the root, in UTF-8 byte order.
    func files(in directory: RelativePath, matching glob: Glob, limits: ContentLimits,
               discovery: inout DirectoryDiscovery,
               checkpoint: () throws -> Void = { try Task.checkCancellation() }) throws -> [RelativePath] {
        var found: [[String]] = []
        var pending: [(relative: [String], entry: ContentFileTreeEntry?)] = [([], nil)]
        while let (relative, entry) = pending.popLast() {
            try checkpoint()
            let location = ContentLocation(file: relative.isEmpty && directory.components.isEmpty ? "." : directory.appending(relative).string)
            do {
                switch entry?.kind {
                case nil:
                    // A directory to list: the source directory itself, or one the glob may descend into.
                    guard relative.count <= limits.maxTraversalDepth else {
                        throw ContentError(.limitExceeded, "directory depth exceeds maxTraversalDepth")
                    }
                    let (next, overflow) = discovery.directories.addingReportingOverflow(1)
                    guard !overflow, next <= limits.maxVisitedDirectories else {
                        throw ContentError(.limitExceeded, "directory discovery exceeds maxVisitedDirectories")
                    }
                    discovery.directories = next
                    let remaining = max(limits.maxVisitedEntries - discovery.entries, 0)
                    var entries = try self.entries(inDirectory: directory.appending(relative).components, maximumEntries: remaining)
                    let (total, entriesOverflow) = discovery.entries.addingReportingOverflow(entries.count)
                    guard !entriesOverflow, total <= limits.maxVisitedEntries else {
                        throw ContentError(.limitExceeded, "directory discovery exceeds maxVisitedEntries")
                    }
                    discovery.entries = total
                    for item in entries {
                        try checkpoint()
                        guard Self.isValidName(item.name) else {
                            throw ContentError(.readFailed, "directory entry has an invalid name")
                        }
                    }
                    entries.sort { $0.name.utf8.lexicographicallyPrecedes($1.name.utf8) }
                    for (index, item) in entries.enumerated() where index > 0 && item.name == entries[index - 1].name {
                        throw ContentError(.readFailed, "directory lists '\(item.name)' twice")
                    }
                    for item in entries.reversed() { pending.append((relative + [item.name], item)) }

                case .directory:
                    let depth = relative.count - 1
                    let name = relative[depth]
                    let mayDescend: Bool
                    if glob.isRecursive && !name.hasPrefix(".") {
                        mayDescend = true
                    } else if glob.isRecursive ? depth < glob.segments.count : depth < glob.segments.count - 1 {
                        mayDescend = try Glob.segmentMatches(glob.segments[depth], name, work: &discovery.matchWork,
                                                            limit: limits.maxGlobMatchWork, checkpoint: checkpoint)
                    } else {
                        mayDescend = false
                    }
                    if mayDescend { pending.append((relative, nil)) }

                case .file:
                    if try glob.matches(relative, work: &discovery.matchWork, limit: limits.maxGlobMatchWork, checkpoint: checkpoint) {
                        found.append(relative)
                        if found.count > limits.maxFiles {
                            throw ContentError(.limitExceeded, "more than \(limits.maxFiles) files (maxFiles)",
                                               location: ContentLocation(file: directory.string))
                        }
                    }

                case .other:
                    continue
                }
            } catch let error as ContentError {
                throw error.filling(collection: nil, location: location)
            }
        }
        found.sort { Array($0.joined(separator: "/").utf8).lexicographicallyPrecedes(Array($1.joined(separator: "/").utf8)) }
        return found.map { directory.appending($0) }
    }

    private static func isValidName(_ name: String) -> Bool {
        !name.isEmpty && name != "." && name != ".." && !name.utf8.contains(where: { $0 == 0x2F || $0 == 0 })
    }
}
