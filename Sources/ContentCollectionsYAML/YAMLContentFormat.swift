import ContentCollections
import JSON
import YAML

/// YAML 1.2 (core schema) via Swift-YAML, mapped to exact JSON: string keys only, duplicate keys and custom tags
/// are errors, timestamps stay strings, numbers keep their exact text, anchors are expanded within limits.
public struct YAMLContentFormat: ContentFormat {
    /// How a YAML file maps to records.
    public enum Layout: String, Sendable {
        /// Records: every document in the file (`---` separated) is one record. Documents: exactly one YAML document.
        case perFile
        /// Records: the file holds one document whose root is an array; each element is one record.
        case array
    }

    /// How each file maps to records.
    public let layout: Layout

    /// Creates the YAML format with a layout.
    public init(layout: Layout = .perFile) { self.layout = layout }

    public var identity: String { "yaml-v1/\(layout.rawValue)" }

    public func decode(_ bytes: [UInt8], context: ContentFormatContext) throws -> [ContentDecodedItem] {
        let parser = YAMLParser(limits: YAMLLimitsMapping.limits(context.limits))
        switch (context.mode, layout) {
        case (.document, _):
            return [ContentDecodedItem(data: try YAMLLimitsMapping.run(file: context.file) { () throws(YAMLError) in try parser.parse(bytes) }, line: 1)]
        case (.records, .perFile):
            let documents = try YAMLLimitsMapping.run(file: context.file) { () throws(YAMLError) in try parser.parseStream(bytes) }
            if documents.count == 1 { return [ContentDecodedItem(data: documents[0], line: 1)] }
            return documents.enumerated().map { ContentDecodedItem(data: $1, index: $0) }
        case (.records, .array):
            let root = try YAMLLimitsMapping.run(file: context.file) { () throws(YAMLError) in try parser.parse(bytes) }
            guard case .array(let elements) = root else {
                throw ContentError(.decode, "expected a top-level sequence (layout: array)", location: ContentLocation(file: context.file, line: 1))
            }
            return elements.enumerated().map { ContentDecodedItem(data: $1, index: $0) }
        }
    }
}

/// Decodes YAML frontmatter for the Markdown format: `.markdown(frontmatter: .yaml)`.
public struct YAMLFrontmatterDecoder: ContentFrontmatterDecoder {
    /// Creates the YAML frontmatter decoder.
    public init() {}

    public var identity: String { "yaml-v1" }

    public func decode(_ text: String, firstLine: Int, context: ContentFormatContext) throws -> JSON {
        let parser = YAMLParser(limits: YAMLLimitsMapping.limits(context.limits))
        return try YAMLLimitsMapping.run(file: context.file, lineOffset: firstLine - 1) { () throws(YAMLError) in try parser.parse(text) }
    }
}

extension ContentFormat where Self == YAMLContentFormat {
    /// YAML data files; each document in a file is one record.
    public static var yaml: YAMLContentFormat { YAMLContentFormat() }
    /// YAML data files with the given layout.
    public static func yaml(layout: YAMLContentFormat.Layout) -> YAMLContentFormat { YAMLContentFormat(layout: layout) }
}

extension ContentFrontmatterDecoder where Self == YAMLFrontmatterDecoder {
    /// YAML frontmatter.
    public static var yaml: YAMLFrontmatterDecoder { YAMLFrontmatterDecoder() }
}

extension ContentFormatRegistry {
    /// Adds the `yaml` manifest format, with option `layout` (`perFile` or `array`).
    public func registeringYAML() -> Self {
        registering("yaml") { options in
            var layout = YAMLContentFormat.Layout.perFile
            for member in options?.members ?? [] {
                guard member.key.string == "layout" else {
                    throw ContentError(.configuration, "unknown yaml format option '\(member.key.string)'")
                }
                guard case .string(let text) = member.value, let parsed = YAMLContentFormat.Layout(rawValue: text) else {
                    throw ContentError(.configuration, "yaml layout must be \"perFile\" or \"array\"")
                }
                layout = parsed
            }
            return YAMLContentFormat(layout: layout)
        }
    }
}

/// Content limits → Swift-YAML limits, and Swift-YAML errors → Content errors.
enum YAMLLimitsMapping {
    static func limits(_ limits: ContentLimits) -> YAMLLimits {
        YAMLLimits(maxInputBytes: limits.maxFileBytes, maxDepth: limits.maxDepth)
    }

    static func run<T>(file: String, lineOffset: Int = 0, _ body: () throws(YAMLError) -> T) throws -> T {
        do { return try body() } catch {
            let shifted = error.shifted(byLines: lineOffset)
            let location = ContentLocation(file: file, line: shifted.line)
            switch error.code {
            case .cancelled:
                throw CancellationError()
            case .inputTooLarge, .depthLimitExceeded, .nodeLimitExceeded, .aliasExpansionLimitExceeded:
                throw ContentError(.limitExceeded, "YAML \(shifted.message)", location: location)
            default:
                throw ContentError(.decode, "invalid YAML: \(shifted.message) (column \(shifted.column))", location: location)
            }
        }
    }
}
