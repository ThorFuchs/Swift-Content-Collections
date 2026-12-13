import Foundation
#if canImport(Darwin)
import Darwin
#elseif canImport(Glibc)
import Glibc
#endif

/// Reads only regular files, and never retains more than the admitted allowance.
/// Containment is checked by the caller under the documented trusted-local-filesystem model.
enum BoundedFileReader {
    static func read(_ url: URL, location: ContentLocation, maximum: Int,
                     limitMessage: String, kind: String = "file",
                     checkpoint: () throws -> Void = { try Task.checkCancellation() }) throws -> [UInt8] {
        try checkpoint()
        guard maximum >= 0 else {
            throw ContentError(.limitExceeded, limitMessage, location: location)
        }
        let descriptor = url.path.withCString { open($0, O_RDONLY | O_NONBLOCK | O_CLOEXEC) }
        guard descriptor >= 0 else {
            throw ContentError(errno == ENOENT ? .fileNotFound : .readFailed,
                               "\(kind) could not be opened", location: location)
        }
        defer { _ = close(descriptor) }
        var info = stat()
        guard fstat(descriptor, &info) == 0 else {
            throw ContentError(.readFailed, "\(kind) could not be inspected", location: location)
        }
        guard (info.st_mode & mode_t(S_IFMT)) == mode_t(S_IFREG) else {
            throw ContentError(.readFailed, "\(kind) must be a regular file", location: location)
        }
        if info.st_size >= 0 && UInt64(info.st_size) > UInt64(maximum) {
            throw ContentError(.limitExceeded, limitMessage, location: location)
        }
        var bytes: [UInt8] = []
        while true {
            try checkpoint()
            let remaining = maximum - bytes.count
            let request = remaining >= 16_384 ? 16_384 : remaining + 1
            var chunk = [UInt8](repeating: 0, count: request)
            let amount = chunk.withUnsafeMutableBytes { raw -> Int in
                #if canImport(Darwin)
                Darwin.read(descriptor, raw.baseAddress, raw.count)
                #else
                Glibc.read(descriptor, raw.baseAddress, raw.count)
                #endif
            }
            if amount < 0 {
                if errno == EINTR { continue }
                throw ContentError(.readFailed, "\(kind) could not be read", location: location)
            }
            if amount == 0 { break }
            guard amount <= remaining else {
                throw ContentError(.limitExceeded, limitMessage, location: location)
            }
            bytes.append(contentsOf: chunk.prefix(amount))
        }
        return bytes
    }
}

/// A validated path relative to the content root: no absolute paths, no `..`, no empty segments.
struct RelativePath: Hashable {
    let components: [String]

    init(_ text: String, allowRoot: Bool = false) throws(ContentError) {
        if text.utf8.contains(0) { throw ContentError(.configuration, "path contains a NUL byte") }
        if text.hasPrefix("/") || text.hasPrefix("~") {
            throw ContentError(.pathOutsideRoot, "path must be relative to the content root")
        }
        if text.isEmpty || text == "." {
            guard allowRoot else { throw ContentError(.configuration, "path is empty") }
            components = []; return
        }
        var parts: [String] = []
        for part in text.split(separator: "/", omittingEmptySubsequences: false) {
            switch part {
            case "": throw ContentError(.configuration, "path contains an empty segment")
            case ".": continue
            case "..": throw ContentError(.pathOutsideRoot, "path must not contain '..'")
            default: parts.append(String(part))
            }
        }
        components = parts
    }

    init(components: [String]) { self.components = components }

    var string: String { components.joined(separator: "/") }
    func appending(_ other: [String]) -> RelativePath { RelativePath(components: components + other) }
}

/// A `/`-separated glob: `*` and `?` within one segment, `**` for any number of segments.
struct Glob: Hashable, Sendable {
    let segments: [String]
    let isRecursive: Bool

    init?(_ pattern: String) {
        guard !pattern.isEmpty, !pattern.hasPrefix("/") else { return nil }
        let parts = pattern.split(separator: "/", omittingEmptySubsequences: false).map(String.init)
        guard !parts.contains(where: { $0.isEmpty || $0 == ".." || $0 == "." }) else { return nil }
        guard !parts.contains(where: { $0 != "**" && $0.contains("**") }) else { return nil }
        segments = parts
        isRecursive = parts.contains("**")
    }

    // A convenience for isolated matcher witnesses; real discovery shares one counter across sources.
    func matches(_ path: [String], checkpoint: () throws -> Void = {}) throws -> Bool {
        var work = 0
        return try matches(path, work: &work, limit: Int.max, checkpoint: checkpoint)
    }

    func matches(_ path: [String], work: inout Int, limit: Int,
                 checkpoint: () throws -> Void) throws -> Bool {
        // Charge path length before allocating the two dynamic-programming rows.
        for _ in path { try Self.charge(&work, limit: limit, checkpoint: checkpoint) }
        let (rowSize, overflow) = path.count.addingReportingOverflow(1)
        guard !overflow else { throw ContentError(.limitExceeded, "glob matching exceeds maxGlobMatchWork") }
        var previous = [Bool](repeating: false, count: rowSize)
        previous[0] = true
        for segment in segments {
            try Self.charge(&work, limit: limit, checkpoint: checkpoint)
            var next = [Bool](repeating: false, count: rowSize)
            if segment == "**" { next[0] = previous[0] }
            for index in path.indices {
                try Self.charge(&work, limit: limit, checkpoint: checkpoint)
                if segment == "**" {
                    next[index + 1] = previous[index + 1] || (next[index] && !path[index].hasPrefix("."))
                } else if previous[index] {
                    next[index + 1] = try Self.segmentMatches(segment, path[index], work: &work,
                                                               limit: limit, checkpoint: checkpoint)
                }
            }
            previous = next
        }
        return previous[path.count]
    }

    static func segmentMatches(_ pattern: String, _ name: String, work: inout Int, limit: Int,
                               checkpoint: () throws -> Void) throws -> Bool {
        if name.hasPrefix(".") && !pattern.hasPrefix(".") { return false }
        // Count input bytes before building rows; Character semantics remain those of the old matcher.
        for _ in pattern.utf8 { try charge(&work, limit: limit, checkpoint: checkpoint) }
        var characters: [Character] = []
        for character in name {
            try charge(&work, limit: limit, checkpoint: checkpoint)
            characters.append(character)
        }
        let (rowSize, overflow) = characters.count.addingReportingOverflow(1)
        guard !overflow else { throw ContentError(.limitExceeded, "glob matching exceeds maxGlobMatchWork") }
        var previous = [Bool](repeating: false, count: rowSize)
        previous[0] = true
        for symbol in pattern {
            try charge(&work, limit: limit, checkpoint: checkpoint)
            var next = [Bool](repeating: false, count: rowSize)
            if symbol == "*" { next[0] = previous[0] }
            for index in characters.indices {
                try charge(&work, limit: limit, checkpoint: checkpoint)
                if symbol == "*" {
                    next[index + 1] = previous[index + 1] || next[index]
                } else {
                    next[index + 1] = previous[index] && (symbol == "?" || symbol == characters[index])
                }
            }
            previous = next
        }
        return previous[characters.count]
    }

    private static func charge(_ work: inout Int, limit: Int, checkpoint: () throws -> Void) throws {
        try checkpoint()
        let (next, overflow) = work.addingReportingOverflow(1)
        guard !overflow, next <= limit else {
            throw ContentError(.limitExceeded, "glob matching exceeds maxGlobMatchWork")
        }
        work = next
    }
}

/// Load-wide discovery counts. All directory entries count, whether or not they match a glob.
struct DirectoryDiscovery {
    var entries = 0
    var directories = 0
    var matchWork = 0
}

/// File-system access confined to one content root.
struct ContentRoot {
    let url: URL
    private let resolvedComponents: [String]

    init(_ url: URL) throws(ContentError) {
        let resolved = url.standardizedFileURL.resolvingSymlinksInPath()
        var isDirectory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: resolved.path, isDirectory: &isDirectory), isDirectory.boolValue else {
            throw ContentError(.fileNotFound, "content root does not exist or is not a directory")
        }
        self.url = resolved
        resolvedComponents = resolved.pathComponents
    }

    func fileURL(_ path: RelativePath) -> URL {
        path.components.reduce(url) { $0.appendingPathComponent($1) }
    }

    static func contains(_ candidate: [String], root: [String], allowEqual: Bool) -> Bool {
        guard candidate.count >= root.count, allowEqual || candidate.count > root.count else { return false }
        return zip(candidate.prefix(root.count), root).allSatisfy { $0.0.utf8.elementsEqual($0.1.utf8) }
    }

    /// Checks that `path` is a non-directory location inside the root; the reader checks its opened descriptor.
    func checkedFile(_ path: RelativePath) throws(ContentError) -> URL {
        let candidate = fileURL(path)
        var isDirectory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: candidate.path, isDirectory: &isDirectory) else {
            throw ContentError(.fileNotFound, "file does not exist", location: ContentLocation(file: path.string))
        }
        guard !isDirectory.boolValue else {
            throw ContentError(.fileNotFound, "expected a file but found a directory", location: ContentLocation(file: path.string))
        }
        try ensureInside(candidate, path)
        return candidate
    }

    func ensureInside(_ candidate: URL, _ path: RelativePath) throws(ContentError) {
        let real = candidate.resolvingSymlinksInPath().pathComponents
        guard Self.contains(real, root: resolvedComponents, allowEqual: false) else {
            throw ContentError(.pathOutsideRoot, "symbolic link points outside the content root", location: ContentLocation(file: path.string))
        }
    }

    /// Lists files below `directory` matching `glob`, as paths relative to the root, in UTF-8 byte order.
    func files(in directory: RelativePath, matching glob: Glob, limits: ContentLimits,
               discovery: inout DirectoryDiscovery,
               checkpoint: () throws -> Void = { try Task.checkCancellation() }) throws -> [RelativePath] {
        let base = fileURL(directory)
        var isDirectory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: base.path, isDirectory: &isDirectory), isDirectory.boolValue else {
            throw ContentError(.fileNotFound, "source directory does not exist", location: ContentLocation(file: directory.string.isEmpty ? "." : directory.string))
        }
        if !directory.components.isEmpty {
            let real = base.resolvingSymlinksInPath().pathComponents
            guard Self.contains(real, root: resolvedComponents, allowEqual: true) else {
                throw ContentError(.pathOutsideRoot, "source directory resolves outside the content root", location: ContentLocation(file: directory.string))
            }
        }
        var found: [[String]] = []
        try walk(base, relative: [], glob: glob, directory: directory, found: &found,
                 limits: limits, discovery: &discovery, checkpoint: checkpoint)
        found.sort { Array($0.joined(separator: "/").utf8).lexicographicallyPrecedes(Array($1.joined(separator: "/").utf8)) }
        return found.map { directory.appending($0) }
    }

    private func walk(_ url: URL, relative: [String], glob: Glob, directory: RelativePath,
                      found: inout [[String]], limits: ContentLimits,
                      discovery: inout DirectoryDiscovery, checkpoint: () throws -> Void) throws {
        enum Pending {
            case directory(URL, [String])
            case entry(URL, [String], String)
        }
        var pending: [Pending] = [.directory(url, relative)]
        while let item = pending.popLast() {
            try checkpoint()
            switch item {
            case .directory(let parent, let relative):
                let location = ContentLocation(file: directory.appending(relative).string)
                guard relative.count <= limits.maxTraversalDepth else {
                    throw ContentError(.limitExceeded, "directory depth exceeds maxTraversalDepth", location: location)
                }
                let (next, overflow) = discovery.directories.addingReportingOverflow(1)
                guard !overflow, next <= limits.maxVisitedDirectories else {
                    throw ContentError(.limitExceeded, "directory discovery exceeds maxVisitedDirectories", location: location)
                }
                discovery.directories = next
                let names = try directoryNames(parent, location: location, limits: limits,
                                               discovery: &discovery, checkpoint: checkpoint)
                for name in names.reversed() { pending.append(.entry(parent, relative, name)) }

            case .entry(let parent, let relative, let name):
                let child = parent.appendingPathComponent(name)
                let childRelative = relative + [name]
                let location = ContentLocation(file: directory.appending(childRelative).string)
                let values = try? child.resourceValues(forKeys: [.isSymbolicLinkKey, .isDirectoryKey, .isRegularFileKey])
                let isLink = values?.isSymbolicLink ?? false
                var isDirectory: ObjCBool = false
                _ = FileManager.default.fileExists(atPath: child.path, isDirectory: &isDirectory)
                do {
                    if isDirectory.boolValue {
                        // Symlinked directories are never followed; this also rules out cycles.
                        guard !isLink else { continue }
                        let depth = relative.count
                        let mayDescend: Bool
                        if glob.isRecursive && !name.hasPrefix(".") {
                            mayDescend = true
                        } else if glob.isRecursive ? depth < glob.segments.count : depth < glob.segments.count - 1 {
                            mayDescend = try Glob.segmentMatches(glob.segments[depth], name, work: &discovery.matchWork,
                                                                limit: limits.maxGlobMatchWork, checkpoint: checkpoint)
                        } else {
                            mayDescend = false
                        }
                        if mayDescend { pending.append(.directory(child, childRelative)) }
                    } else if try glob.matches(childRelative, work: &discovery.matchWork,
                                               limit: limits.maxGlobMatchWork, checkpoint: checkpoint) {
                        if isLink { try ensureInside(child, directory.appending(childRelative)) }
                        found.append(childRelative)
                        if found.count > limits.maxFiles {
                            throw ContentError(.limitExceeded, "more than \(limits.maxFiles) files (maxFiles)", location: ContentLocation(file: directory.string))
                        }
                    }
                } catch let error as ContentError {
                    throw error.filling(collection: nil, location: location)
                }
            }
        }
    }

    private func directoryNames(_ url: URL, location: ContentLocation, limits: ContentLimits,
                                discovery: inout DirectoryDiscovery, checkpoint: () throws -> Void) throws -> [String] {
        guard let stream = url.path.withCString({ opendir($0) }) else {
            throw ContentError(.readFailed, "directory could not be listed", location: location)
        }
        defer { closedir(stream) }
        var names: [String] = []
        while true {
            try checkpoint()
            errno = 0
            guard let item = readdir(stream) else {
                guard errno == 0 else {
                    throw ContentError(.readFailed, "directory could not be listed", location: location)
                }
                break
            }
            let name = withUnsafeBytes(of: &item.pointee.d_name) { raw in
                String(bytes: raw.prefix(while: { $0 != 0 }), encoding: .utf8)
            }
            guard let name else { throw ContentError(.readFailed, "directory entry is not valid UTF-8", location: location) }
            if name == "." || name == ".." { continue }
            let (next, overflow) = discovery.entries.addingReportingOverflow(1)
            guard !overflow, next <= limits.maxVisitedEntries else {
                throw ContentError(.limitExceeded, "directory discovery exceeds maxVisitedEntries", location: location)
            }
            discovery.entries = next
            names.append(name)
        }
        names.sort { $0.utf8.lexicographicallyPrecedes($1.utf8) }
        return names
    }
}
