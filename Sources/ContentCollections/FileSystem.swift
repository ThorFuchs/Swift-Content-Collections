import Foundation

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
struct Glob: Hashable {
    let segments: [String]

    init?(_ pattern: String) {
        guard !pattern.isEmpty, !pattern.hasPrefix("/") else { return nil }
        let parts = pattern.split(separator: "/", omittingEmptySubsequences: false).map(String.init)
        guard !parts.contains(where: { $0.isEmpty || $0 == ".." || $0 == "." }) else { return nil }
        guard !parts.contains(where: { $0 != "**" && $0.contains("**") }) else { return nil }
        segments = parts
    }

    var isRecursive: Bool { segments.contains("**") }

    func matches(_ path: [String]) -> Bool { Self.match(segments[...], path[...]) }

    private static func match(_ pattern: ArraySlice<String>, _ path: ArraySlice<String>) -> Bool {
        guard let head = pattern.first else { return path.isEmpty }
        if head == "**" {
            var rest = path
            while true {
                if match(pattern.dropFirst(), rest) { return true }
                guard let name = rest.first, !name.hasPrefix(".") else { return false }
                rest = rest.dropFirst()
            }
        }
        guard let name = path.first, segmentMatches(head, name) else { return false }
        return match(pattern.dropFirst(), path.dropFirst())
    }

    static func segmentMatches(_ pattern: String, _ name: String) -> Bool {
        if name.hasPrefix(".") && !pattern.hasPrefix(".") { return false }
        return wildcard(Array(pattern)[...], Array(name)[...])
    }

    private static func wildcard(_ p: ArraySlice<Character>, _ s: ArraySlice<Character>) -> Bool {
        guard let c = p.first else { return s.isEmpty }
        switch c {
        case "*":
            var rest = s
            while true {
                if wildcard(p.dropFirst(), rest) { return true }
                if rest.isEmpty { return false }
                rest = rest.dropFirst()
            }
        case "?": return !s.isEmpty && wildcard(p.dropFirst(), s.dropFirst())
        default: return s.first == c && wildcard(p.dropFirst(), s.dropFirst())
        }
    }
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

    /// Checks that `path` exists as a regular file whose real location is inside the root.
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
    func files(in directory: RelativePath, matching glob: Glob, maxFiles: Int) throws(ContentError) -> [RelativePath] {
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
        try walk(base, relative: [], glob: glob, directory: directory, found: &found, maxFiles: maxFiles)
        found.sort { Array($0.joined(separator: "/").utf8).lexicographicallyPrecedes(Array($1.joined(separator: "/").utf8)) }
        return found.map { directory.appending($0) }
    }

    private func walk(_ url: URL, relative: [String], glob: Glob, directory: RelativePath,
                      found: inout [[String]], maxFiles: Int) throws(ContentError) {
        let names: [String]
        do { names = try FileManager.default.contentsOfDirectory(atPath: url.path) } catch {
            throw ContentError(.readFailed, "directory could not be listed", location: ContentLocation(file: directory.appending(relative).string))
        }
        let depth = relative.count
        for name in names {
            let child = url.appendingPathComponent(name)
            let childRelative = relative + [name]
            let values = try? child.resourceValues(forKeys: [.isSymbolicLinkKey, .isDirectoryKey, .isRegularFileKey])
            let isLink = values?.isSymbolicLink ?? false
            var isDirectory: ObjCBool = false
            FileManager.default.fileExists(atPath: child.path, isDirectory: &isDirectory)
            if isDirectory.boolValue {
                // Symlinked directories are never followed; this also rules out cycles.
                guard !isLink else { continue }
                let mayDescend = glob.isRecursive
                    ? !name.hasPrefix(".") || (depth < glob.segments.count && Glob.segmentMatches(glob.segments[depth], name))
                    : depth < glob.segments.count - 1 && Glob.segmentMatches(glob.segments[depth], name)
                if mayDescend {
                    try walk(child, relative: childRelative, glob: glob, directory: directory, found: &found, maxFiles: maxFiles)
                }
            } else if glob.matches(childRelative) {
                if isLink { try ensureInside(child, directory.appending(childRelative)) }
                found.append(childRelative)
                if found.count > maxFiles {
                    throw ContentError(.limitExceeded, "more than \(maxFiles) files (maxFiles)", location: ContentLocation(file: directory.string))
                }
            }
        }
    }
}
