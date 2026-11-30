import JSON

/// Plain counters for one reference traversal phase or one snapshot resolution.
struct ReferenceTraversalCounts {
    var work = 0
    var occurrences = 0
}

/// Compact deterministic JSON text, for identities and messages.
enum ContentJSONText {
    static func render(_ value: JSON) -> String {
        (try? JSONWriter(options: JSONWritingOptions(numberStyle: .preserved)).writeString(value)) ?? "<unrenderable>"
    }

    /// Short excerpt for error messages (at most 80 characters).
    static func excerpt(_ value: JSON) -> String {
        let text = render(value)
        return text.count <= 80 ? text : String(text.prefix(77)) + "..."
    }
}

/// A JSON Pointer whose `*` segments stand for every element of an array.
struct ReferencePattern: Hashable, Sendable {
    enum Segment: Hashable, Sendable { case key(JSONKey), any }
    let text: String
    let segments: [Segment]

    init?(_ text: String) {
        guard let pointer = ContentPointer.parse(text) else { return nil }
        self.text = text
        segments = pointer.tokens.map { $0.string == "*" ? .any : .key($0) }
    }

    enum Match {
        case value(pointer: String, JSON)
        case null(pointer: String)
        /// The walk reached a value that cannot contain the next segment.
        case wrongKind(pointer: String, found: String)
    }

    /// Visits matches in document order without retaining an intermediate match array.
    func visit(in root: JSON, counts: inout ReferenceTraversalCounts, limits: ContentLimits,
               collection: String, location: ContentLocation,
               checkpoint: () throws -> Void = { try Task.checkCancellation() },
               _ body: (Match) throws -> Void) throws {
        enum Frame {
            case value(JSON, Int, [String])
            case array([JSON], Int, Int, [String])
        }
        var stack: [Frame] = [.value(root, 0, [])]
        while let frame = stack.popLast() {
            try checkpoint()
            let (nextWork, overflow) = counts.work.addingReportingOverflow(1)
            guard !overflow, nextWork <= limits.maxReferenceWork else {
                throw ContentError(.limitExceeded, "reference traversal exceeds maxReferenceWork", collection: collection, location: location, pointer: text)
            }
            counts.work = nextWork
            switch frame {
            case .array(let items, let index, let segment, let path):
                guard index < items.count else { continue }
                stack.append(.array(items, index + 1, segment, path))
                stack.append(.value(items[index], segment, path + [String(index)]))
            case .value(let value, let segment, let path):
                func emit(_ match: Match) throws {
                    let (next, overflow) = counts.occurrences.addingReportingOverflow(1)
                    guard !overflow, next <= limits.maxReferenceOccurrences else {
                        throw ContentError(.limitExceeded, "reference traversal exceeds maxReferenceOccurrences", collection: collection, location: location, pointer: text)
                    }
                    counts.occurrences = next
                    try body(match)
                }
                let pointer = path.isEmpty ? "" : "/" + path.joined(separator: "/")
                guard segment < segments.count else {
                    if case .null = value { try emit(.null(pointer: pointer)) }
                    else { try emit(.value(pointer: pointer, value)) }
                    continue
                }
                switch (segments[segment], value) {
                case (.any, .array(let items)):
                    stack.append(.array(items, 0, segment + 1, path))
                case (.key(let key), .object(let object)):
                    if let next = object[key] { stack.append(.value(next, segment + 1, path + [ContentPointer.escape(key.string)])) }
                case (.key(let key), .array(let items)):
                    if let index = ContentPointer.arrayIndex(key.string) {
                        if index < items.count { stack.append(.value(items[index], segment + 1, path + [key.string])) }
                    } else { try emit(.wrongKind(pointer: pointer, found: "array")) }
                default:
                    try emit(.wrongKind(pointer: pointer, found: ContentPointer.kindName(value)))
                }
            }
        }
    }

    /// Every concrete location the pattern reaches in `root`. Missing keys and out-of-range indices yield nothing.
    func matches(in root: JSON) -> [Match] {
        var results: [Match] = []
        func walk(_ value: JSON, _ rest: ArraySlice<Segment>, _ path: [String]) {
            let pointer = path.isEmpty ? "" : "/" + path.joined(separator: "/")
            guard let segment = rest.first else {
                if case .null = value { results.append(.null(pointer: pointer)) } else { results.append(.value(pointer: pointer, value)) }
                return
            }
            switch (segment, value) {
            case (.any, .array(let items)):
                for (index, item) in items.enumerated() { walk(item, rest.dropFirst(), path + [String(index)]) }
            case (.key(let key), .object(let object)):
                if let next = object[key] { walk(next, rest.dropFirst(), path + [ContentPointer.escape(key.string)]) }
            case (.key(let key), .array(let items)):
                if let index = ContentPointer.arrayIndex(key.string) {
                    if index < items.count { walk(items[index], rest.dropFirst(), path + [key.string]) }
                } else {
                    results.append(.wrongKind(pointer: pointer, found: "array"))
                }
            default:
                results.append(.wrongKind(pointer: pointer, found: ContentPointer.kindName(value)))
            }
        }
        walk(root, segments[...], [])
        return results
    }

    /// Whether a concrete pointer is one of the locations this pattern describes.
    func covers(_ pointer: JSONPointer) -> Bool {
        guard pointer.tokens.count == segments.count else { return false }
        return zip(segments, pointer.tokens).allSatisfy { segment, token in
            switch segment {
            case .any: ContentPointer.arrayIndex(token.string) != nil
            case .key(let key): key == token
            }
        }
    }
}

/// Converts a reference or ID value to the exact ID text: a non-empty string or a 64-bit integer.
func idText(of value: JSON) -> String? {
    switch value {
    case .string(let text): return text.isEmpty ? nil : text
    case .number(let number):
        guard number.isInteger, let integer = try? number.integer(as: Int64.self) else { return nil }
        return String(integer)
    default: return nil
    }
}
