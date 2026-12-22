import ContentCollections

/// The paths of one capture, checked before any of them becomes a dictionary key.
///
/// SQLite compares paths by their bytes. A Swift `String` also equals its canonically equivalent spellings, so two
/// rows could silently become one dictionary entry. A filesystem has a third opinion. This type accepts only paths on
/// which all of them agree.
struct PathSet {
    private struct Node {
        let spelling: [UInt8]
        let isFile: Bool
    }

    private var nodes: [String: Node] = [:]

    /// Adds the path of one file and returns it as text.
    @discardableResult
    mutating func insert(_ path: [UInt8], origin: String) throws(ContentError) -> String {
        guard let text = String(validating: path, as: UTF8.self) else {
            throw ContentError(.configuration, "the path of \(origin) is not valid UTF-8")
        }
        let location = ContentLocation(file: text)
        guard !path.contains(0) else { throw ContentError(.configuration, "the path of \(origin) contains a NUL byte") }
        guard !text.isEmpty, path.first != UInt8(ascii: "/"), path.first != UInt8(ascii: "~") else {
            throw ContentError(.pathOutsideRoot, "a path must be relative to the content root", location: location)
        }
        let segments = path.split(separator: UInt8(ascii: "/"), omittingEmptySubsequences: false)
        guard !segments.contains(where: { $0.isEmpty || $0.elementsEqual(".".utf8) || $0.elementsEqual("..".utf8) }) else {
            throw ContentError(.configuration, "a path must not have an empty, '.' or '..' segment", location: location)
        }
        // A segment that starts with a combining mark joins the "/" before it, and Swift would not split there.
        guard text.split(separator: "/", omittingEmptySubsequences: false).count == segments.count else {
            throw ContentError(.configuration, "a path segment starts with a combining character", location: location)
        }
        var end = 0
        for (depth, segment) in segments.enumerated() {
            end += segment.count + (depth == 0 ? 0 : 1)
            let isFile = depth == segments.count - 1
            let spelling = Array(path[..<end])
            let key = String(decoding: spelling, as: UTF8.self)
            guard let node = nodes[key] else {
                nodes[key] = Node(spelling: spelling, isFile: isFile)
                continue
            }
            if node.spelling != spelling {
                throw ContentError(.configuration, "two paths differ only in their Unicode spelling", location: location)
            }
            if node.isFile, isFile {
                throw ContentError(.configuration, "a path is given twice (\(origin))", location: location)
            }
            if node.isFile || isFile {
                throw ContentError(.configuration, "a path is both a file and a directory", location: location)
            }
        }
        return text
    }
}
