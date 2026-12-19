import Foundation
#if canImport(Darwin)
import Darwin
#elseif canImport(Glibc)
import Glibc
#elseif canImport(Musl)
import Musl
#elseif canImport(Android)
import Android
#elseif canImport(WASILibc)
import WASILibc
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
                #elseif canImport(Glibc)
                Glibc.read(descriptor, raw.baseAddress, raw.count)
                #elseif canImport(Musl)
                Musl.read(descriptor, raw.baseAddress, raw.count)
                #elseif canImport(Android)
                Android.read(descriptor, raw.baseAddress, raw.count)
                #elseif canImport(WASILibc)
                WASILibc.read(descriptor, raw.baseAddress, raw.count)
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

/// File-system access confined to one content root.
struct ContentRoot: ContentFileTree {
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

    func fileURL(_ components: [String]) -> URL {
        components.reduce(url) { $0.appendingPathComponent($1) }
    }

    static func contains(_ candidate: [String], root: [String], allowEqual: Bool) -> Bool {
        guard candidate.count >= root.count, allowEqual || candidate.count > root.count else { return false }
        return zip(candidate.prefix(root.count), root).allSatisfy { $0.0.utf8.elementsEqual($0.1.utf8) }
    }

    /// Checks that `path` is a non-directory location inside the root; the reader checks its opened descriptor.
    /// The trusted-local-filesystem model does not promise race-free confinement under concurrent mutation.
    func readFile(at path: [String], maximum: Int) throws -> [UInt8] {
        let candidate = fileURL(path)
        var isDirectory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: candidate.path, isDirectory: &isDirectory) else {
            throw ContentError(.fileNotFound, "file does not exist")
        }
        guard !isDirectory.boolValue else {
            throw ContentError(.fileNotFound, "expected a file but found a directory")
        }
        let real = candidate.resolvingSymlinksInPath().pathComponents
        guard Self.contains(real, root: resolvedComponents, allowEqual: false) else {
            throw ContentError(.pathOutsideRoot, "symbolic link points outside the content root")
        }
        return try BoundedFileReader.read(candidate, location: ContentLocation(file: path.joined(separator: "/")),
                                          maximum: maximum, limitMessage: "file is larger than the admitted allowance")
    }

    /// Symbolic links to directories are reported as `.other` and never followed; this also rules out cycles.
    func entries(inDirectory path: [String], maximumEntries: Int) throws -> [ContentFileTreeEntry] {
        let base = fileURL(path)
        var isDirectory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: base.path, isDirectory: &isDirectory), isDirectory.boolValue else {
            throw ContentError(.fileNotFound, "source directory does not exist")
        }
        if !path.isEmpty {
            let real = base.resolvingSymlinksInPath().pathComponents
            guard Self.contains(real, root: resolvedComponents, allowEqual: true) else {
                throw ContentError(.pathOutsideRoot, "source directory resolves outside the content root")
            }
        }
        var entries: [ContentFileTreeEntry] = []
        for name in try directoryNames(base, maximumEntries: maximumEntries) {
            let child = base.appendingPathComponent(name)
            let isLink = (try? child.resourceValues(forKeys: [.isSymbolicLinkKey]))?.isSymbolicLink ?? false
            var childIsDirectory: ObjCBool = false
            _ = FileManager.default.fileExists(atPath: child.path, isDirectory: &childIsDirectory)
            let kind: ContentFileTreeEntry.Kind = childIsDirectory.boolValue ? (isLink ? .other : .directory) : .file
            entries.append(ContentFileTreeEntry(name: name, kind: kind))
        }
        return entries
    }

    private func directoryNames(_ url: URL, maximumEntries: Int) throws -> [String] {
        #if os(WASI)
        // WASILibc's dirent ends in a flexible array member that Swift does not import.
        let all: [String]
        do { all = try FileManager.default.contentsOfDirectory(atPath: url.path) } catch {
            throw ContentError(.readFailed, "directory could not be listed")
        }
        var names: [String] = []
        for name in all where name != "." && name != ".." {
            try Task.checkCancellation()
            guard names.count < maximumEntries else {
                throw ContentError(.limitExceeded, "directory discovery exceeds maxVisitedEntries")
            }
            names.append(name)
        }
        return names
        #else
        guard let stream = url.path.withCString({ opendir($0) }) else {
            throw ContentError(.readFailed, "directory could not be listed")
        }
        defer { closedir(stream) }
        var names: [String] = []
        while true {
            try Task.checkCancellation()
            errno = 0
            guard let item = readdir(stream) else {
                guard errno == 0 else { throw ContentError(.readFailed, "directory could not be listed") }
                break
            }
            let name = withUnsafeBytes(of: &item.pointee.d_name) { raw in
                String(bytes: raw.prefix(while: { $0 != 0 }), encoding: .utf8)
            }
            guard let name else { throw ContentError(.readFailed, "directory entry is not valid UTF-8") }
            if name == "." || name == ".." { continue }
            guard names.count < maximumEntries else {
                throw ContentError(.limitExceeded, "directory discovery exceeds maxVisitedEntries")
            }
            names.append(name)
        }
        return names
        #endif
    }
}
