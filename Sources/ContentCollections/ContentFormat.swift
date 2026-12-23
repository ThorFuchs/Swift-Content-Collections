import Foundation
import JSON

/// Turns one file's bytes into zero or more items of exact JSON.
///
/// Implementations live in thin adapter targets (Markdown, YAML, TOML, CSV); the core target only ships JSON.
/// Throw `ContentError` with code `decode` or `limitExceeded`; cancellation propagates, and other errors are reported as `decode`.
public protocol ContentFormat: Sendable {
    /// Stable identity included in the snapshot generation. Change it when decoding behavior changes.
    var identity: String { get }
    /// Decodes one file into zero or more items.
    ///
    /// Respect `context.limits` and report lines where possible. Throw ``ContentError`` with code
    /// `decode` or `limitExceeded`; the loader adds the collection and location.
    func decode(_ bytes: [UInt8], context: ContentFormatContext) throws -> [ContentDecodedItem]
}

/// What a format needs to know about the file it decodes.
public struct ContentFormatContext: Sendable {
    /// The name of the collection being loaded.
    public let collection: String
    /// Whether the collection holds records or one document.
    public let mode: ContentMode
    /// File path relative to the content root (or the inline source name).
    public let file: String
    /// The load's limits. Formats must not exceed them.
    public let limits: ContentLimits
    /// The collection's authored JSON Schema document, for formats whose decoding is schema-directed
    /// (e.g. CSV cell typing). Nil when the schema failed to load.
    public let schema: JSON?
}

/// One decoded item, before schema validation and identification.
public struct ContentDecodedItem: Sendable {
    /// The decoded value, validated against the collection schema afterwards.
    public var data: JSON
    /// The Markdown body, for formats that have one.
    public var body: ContentBody?
    /// 1-based line where the item starts, if known.
    public var line: Int?
    /// Index inside a multi-item file, if the file can contain several items.
    public var index: Int?
    /// Maps value paths inside `data` to lines, for precise schema error locations.
    public var lines: ContentLineMap?

    /// Creates a decoded item.
    public init(data: JSON, body: ContentBody? = nil, line: Int? = nil, index: Int? = nil, lines: ContentLineMap? = nil) {
        self.data = data; self.body = body; self.line = line; self.index = index; self.lines = lines
    }
}

/// Resolves value paths of a decoded item to 1-based source lines.
public struct ContentLineMap: Sendable {
    private let sourceMap: JSONSourceMap
    private let prefix: [JSONLocationComponent]
    private let lineStarts: [UInt64]
    /// The entries of `sourceMap` that describe this item. A lookup never scans the rest of the file.
    private let entries: Range<Int>

    /// - Parameters:
    ///   - sourceMap: Source map of the whole parsed file.
    ///   - prefix: Path of this item inside the file's root (e.g. `[.index(3)]` for an array element).
    ///   - bytes: The file bytes the map refers to.
    public init(sourceMap: JSONSourceMap, prefix: [JSONLocationComponent] = [], bytes: [UInt8]) {
        self.sourceMap = sourceMap; self.prefix = prefix
        var starts: [UInt64] = [0]
        for (offset, byte) in bytes.enumerated() where byte == 0x0A { starts.append(UInt64(offset + 1)) }
        lineStarts = starts
        entries = sourceMap.entries.indices
    }

    private init(sourceMap: JSONSourceMap, prefix: [JSONLocationComponent], lineStarts: [UInt64], entries: Range<Int>) {
        self.sourceMap = sourceMap; self.prefix = prefix; self.lineStarts = lineStarts; self.entries = entries
    }

    /// One map per direct element of this array, in one pass.
    ///
    /// The source map is in parser order: the entries of an element are contiguous and end with the element's own value.
    /// Looking up every element in the whole map instead would take quadratic time.
    func elements() -> [ContentLineMap] {
        var maps: [ContentLineMap] = []
        var start = entries.lowerBound
        for position in entries {
            let entry = sourceMap.entries[position]
            guard entry.kind == .value, entry.path.count == prefix.count + 1 else { continue }
            maps.append(ContentLineMap(sourceMap: sourceMap, prefix: entry.path, lineStarts: lineStarts, entries: start..<position + 1))
            start = position + 1
        }
        return maps
    }

    /// The line of the value at `path` (relative to the item), or of its nearest mapped ancestor.
    public func line(for path: [JSONLocationComponent]) -> Int? {
        var full = prefix + path
        while true {
            if let entry = sourceMap.entries[entries].last(where: { $0.kind == .value && $0.path == full }) {
                return line(forOffset: entry.span.start)
            }
            if full.count <= prefix.count { return nil }
            full.removeLast()
        }
    }

    static func line(forOffset offset: UInt64, in bytes: [UInt8]) -> Int {
        var line = 1
        for byte in bytes.prefix(Int(min(offset, UInt64(bytes.count)))) where byte == 0x0A { line += 1 }
        return line
    }

    func line(forOffset offset: UInt64) -> Int {
        var low = 0, high = lineStarts.count - 1
        while low < high {
            let mid = (low + high + 1) / 2
            if lineStarts[mid] <= offset { low = mid } else { high = mid - 1 }
        }
        return low + 1
    }
}

/// Strict JSON via Swift-JSON: duplicate keys, trailing data and invalid UTF-8 are errors.
public struct JSONContentFormat: ContentFormat {
    /// How a JSON file maps to entries.
    public enum Layout: String, Sendable {
        /// Records: each file is one record. Documents: the file root is the document.
        case perFile
        /// Records: the file root must be an array; each element is one record.
        case array
    }

    /// How each file maps to entries.
    public let layout: Layout

    /// Creates the JSON format with a layout.
    public init(layout: Layout = .perFile) { self.layout = layout }

    public var identity: String { "json-v1/\(layout.rawValue)" }

    public func decode(_ bytes: [UInt8], context: ContentFormatContext) throws -> [ContentDecodedItem] {
        try Task.checkCancellation()
        let document: JSONDocument
        do { document = try Self.parse(bytes, file: context.file, limits: context.limits) }
        catch { try Task.checkCancellation(); throw error }
        try Task.checkCancellation()
        let lines = document.sourceMap.map { ContentLineMap(sourceMap: $0, bytes: bytes) }
        guard context.mode == .records, layout == .array else {
            return [ContentDecodedItem(data: document.root, line: lines?.line(for: []), lines: lines)]
        }
        guard case .array(let elements) = document.root else {
            throw ContentError(.decode, "expected a top-level array (layout: array), found \(ContentPointer.kindName(document.root))",
                               location: ContentLocation(file: context.file, line: lines?.line(for: [])))
        }
        let elementLines = lines?.elements()
        return elements.enumerated().map { index, element in
            let itemLines = elementLines?[index]
            return ContentDecodedItem(data: element, line: itemLines?.line(for: []), index: index, lines: itemLines)
        }
    }

    /// Parses strict JSON with Content limits applied to Swift-JSON's resource limits.
    static func parse(_ bytes: [UInt8], file: String, limits: ContentLimits) throws(ContentError) -> JSONDocument {
        var jsonLimits = JSONLimits.balanced
        jsonLimits[.inputBytes] = max(jsonLimits[.inputBytes], UInt64(limits.maxFileBytes))
        jsonLimits[.maxDepth] = UInt64(limits.maxDepth)
        do {
            return try JSONParser(options: JSONParsingOptions(limits: jsonLimits)).parseDocument(Data(bytes))
        } catch let failure as JSONFailure {
            let line = failure.location.map { location in
                location.line.map { Int($0) } ?? ContentLineMap.line(forOffset: location.byteOffset, in: bytes)
            }
            let location = ContentLocation(file: file, line: line)
            if failure.code == .limitExceeded || failure.category == .resource {
                if failure.resource?.metric == .maxDepth {
                    throw ContentError(.limitExceeded, "nesting deeper than \(limits.maxDepth) (maxDepth)", location: location)
                }
                throw ContentError(.limitExceeded, "JSON exceeds a parser resource limit", location: location)
            }
            throw ContentError(.decode, "invalid JSON: \(describe(failure.code))", location: location)
        } catch {
            throw ContentError(.decode, "invalid JSON", location: ContentLocation(file: file))
        }
    }

    private static func describe(_ code: JSONFailure.Code) -> String {
        switch code {
        case .duplicateKey: "duplicate object key"
        case .invalidUTF8: "invalid UTF-8"
        case .unexpectedEOF: "unexpected end of input"
        case .trailingData: "unexpected data after the value"
        case .invalidNumber: "invalid number"
        default: "syntax error"
        }
    }
}

extension ContentFormat where Self == JSONContentFormat {
    /// JSON, one record per file (or the root value for documents).
    public static var json: JSONContentFormat { JSONContentFormat() }
    /// JSON with an explicit layout.
    public static func json(layout: JSONContentFormat.Layout) -> JSONContentFormat { JSONContentFormat(layout: layout) }
}
