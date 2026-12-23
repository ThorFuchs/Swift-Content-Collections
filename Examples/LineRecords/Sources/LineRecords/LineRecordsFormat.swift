import ContentCollections
import Foundation
import JSON

/// One JSON object per line. The loader hands over the complete, admitted file; nothing here is streamed.
///
/// - A line ends with LF, or with CRLF. The last line needs no end.
/// - Any other CR is refused. It could only stand between values, and editors do not agree on whether it starts a line.
/// - A line without a value is refused, also at the end of the file. A file without any byte has no records.
/// - A byte order mark is refused, as by Swift-JSON.
///
/// Every line is parsed by Swift-JSON, with the depth limit of the load. The first bad line ends the file.
public struct LineRecordsFormat: ContentFormat {
    public init() {}

    public var identity: String { "example-line-records-v1" }

    public func decode(_ bytes: [UInt8], context: ContentFormatContext) throws -> [ContentDecodedItem] {
        try Task.checkCancellation()
        guard context.mode == .records else { throw ContentError(.configuration, "line records need the mode 'records'") }
        guard !bytes.starts(with: [0xEF, 0xBB, 0xBF]) else { throw error(.decode, "the file starts with a byte order mark", context, line: 1) }
        var limits = JSONLimits.balanced
        limits[.inputBytes] = max(limits[.inputBytes], UInt64(context.limits.maxFileBytes))
        limits[.maxDepth] = UInt64(context.limits.maxDepth)
        let parser = JSONParser(options: JSONParsingOptions(limits: limits))

        var items: [ContentDecodedItem] = []
        var start = 0
        while start < bytes.count {
            let index = items.count, line = index + 1
            if index % 1024 == 0 { try Task.checkCancellation() }
            guard index < context.limits.maxEntries else {
                throw error(.limitExceeded, "more than \(context.limits.maxEntries) entries (maxEntries)", context, line: line, index: index)
            }
            let feed = bytes[start...].firstIndex(of: 0x0A)
            var end = feed ?? bytes.count
            if feed != nil, end > start, bytes[end - 1] == 0x0D { end -= 1 }
            let content = bytes[start..<end]
            guard !content.contains(0x0D) else { throw error(.decode, "a carriage return without a line feed", context, line: line, index: index) }
            guard content.contains(where: { $0 != 0x20 && $0 != 0x09 }) else { throw error(.decode, "a line without a record", context, line: line, index: index) }
            // The whole record is on this line, so the line is exact for every value in it and no source map is needed.
            items.append(ContentDecodedItem(data: try parse(Data(content), with: parser, context, line: line, index: index), line: line, index: index))
            start = feed.map { $0 + 1 } ?? bytes.count
        }
        return items
    }

    private func parse(_ record: Data, with parser: JSONParser, _ context: ContentFormatContext, line: Int, index: Int) throws -> JSON {
        do { return try parser.parse(record) } catch let failure {
            if failure.isCancellation { throw CancellationError() }
            if failure.category == .resource || failure.code == .limitExceeded {
                let depth = failure.resource?.metric == .maxDepth
                throw error(.limitExceeded, depth ? "nesting deeper than \(context.limits.maxDepth) (maxDepth)" : "JSON exceeds a parser resource limit",
                            context, line: line, index: index)
            }
            throw error(.decode, "invalid JSON (\(failure.code))", context, line: line, index: index)
        }
    }

    private func error(_ code: ContentError.Code, _ message: String, _ context: ContentFormatContext, line: Int, index: Int? = nil) -> ContentError {
        ContentError(code, message, location: ContentLocation(file: context.file, line: line, index: index))
    }
}

extension ContentFormatRegistry {
    /// Lets a manifest of this host say `"format": "lineRecords"`. Other hosts and the command-line tool do not know it.
    public func registeringLineRecords() -> Self {
        registering("lineRecords") { options in
            guard options == nil || options?.members.isEmpty == true else { throw ContentError(.configuration, "lineRecords has no options") }
            return LineRecordsFormat()
        }
    }
}
