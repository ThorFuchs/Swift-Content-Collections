import JSON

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
