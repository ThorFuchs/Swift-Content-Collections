import ContentCollections
import JSON
import SwiftGFM

/// Markdown files with optional frontmatter. The frontmatter becomes the entry's data,
/// the rest becomes its body, rendered to HTML by Swift-GFM.
///
/// - Frontmatter starts with a `---` line at the very beginning of the file (after an optional UTF-8 BOM)
///   and ends with the next `---` or `...` line. Trailing spaces on fence lines are allowed.
/// - A file without frontmatter has data `{}` (or is an error when `requireFrontmatter` is set).
///   Empty frontmatter is also `{}`.
/// - Raw HTML in the Markdown is filtered unless `allowRawHTML` is set.
public struct MarkdownContentFormat: ContentFormat {
    /// Decodes the text between the frontmatter fences.
    public let frontmatter: any ContentFrontmatterDecoder
    /// The Swift-GFM rendering configuration.
    public let configuration: MarkdownConfiguration
    /// Whether a file without frontmatter is a decode error.
    public let requireFrontmatter: Bool

    /// - Parameters:
    ///   - frontmatter: Decoder for the text between the fences (YAML in practice).
    ///   - extensions: GFM extensions; tables, strikethrough, autolinks, tag filter and task lists by default.
    ///   - allowRawHTML: Pass raw HTML through. Off by default; even when off this is not a full sanitizer.
    ///   - requireFrontmatter: Treat a file without frontmatter as a decode error.
    public init(frontmatter: any ContentFrontmatterDecoder, extensions: MarkdownExtensions = .gfm,
                allowRawHTML: Bool = false, requireFrontmatter: Bool = false) {
        self.frontmatter = frontmatter
        self.configuration = MarkdownConfiguration(extensions: extensions, options: allowRawHTML ? [.allowUnsafeHTML] : [])
        self.requireFrontmatter = requireFrontmatter
    }

    public var identity: String {
        "markdown-v1/\(frontmatter.identity)/ext=\(configuration.extensions.rawValue)/opt=\(configuration.options.rawValue)"
            + "/require=\(requireFrontmatter)/gfm=\(MarkdownEngine.backendRevision)"
    }

    public func decode(_ bytes: [UInt8], context: ContentFormatContext) throws -> [ContentDecodedItem] {
        guard let text = String(validating: bytes, as: UTF8.self) else {
            throw ContentError(.decode, "Markdown file is not valid UTF-8", location: ContentLocation(file: context.file))
        }
        let parts = try Frontmatter.split(text, file: context.file)
        var data: JSON = .object(try JSONObject())
        if let block = parts.frontmatter {
            if !block.text.allSatisfy(\.isWhitespace) {
                data = try frontmatter.decode(block.text, firstLine: block.firstLine, context: context)
            }
        } else if requireFrontmatter {
            throw ContentError(.decode, "file has no frontmatter (requireFrontmatter)", location: ContentLocation(file: context.file, line: 1))
        }
        let html: String
        do { html = try MarkdownEngine(configuration: configuration).render(parts.body, as: .html) } catch {
            throw ContentError(.decode, "Markdown could not be rendered", location: ContentLocation(file: context.file, line: parts.bodyLine))
        }
        return [ContentDecodedItem(data: data, body: ContentBody(markdown: parts.body, html: html), line: 1)]
    }
}

/// Splits a Markdown source into frontmatter and body.
enum Frontmatter {
    struct Parts {
        var frontmatter: (text: String, firstLine: Int)?
        var body: String
        /// 1-based line where the body starts.
        var bodyLine: Int
    }

    static func split(_ source: String, file: String) throws(ContentError) -> Parts {
        var text = Substring(source)
        if text.unicodeScalars.first == "\u{FEFF}" { text = Substring(text.unicodeScalars.dropFirst()) }
        // Split on LF bytes: "\r\n" is a single Character in Swift, so a Character split would miss CRLF lines.
        let lines = text.utf8.split(separator: 0x0A, omittingEmptySubsequences: false).map { Substring($0) }
        guard let first = lines.first, isFence(first, closing: false) else {
            return Parts(frontmatter: nil, body: String(text), bodyLine: 1)
        }
        guard let closing = lines.indices.dropFirst().first(where: { isFence(lines[$0], closing: true) }) else {
            throw ContentError(.decode, "frontmatter starting on line 1 is not closed by '---' or '...'", location: ContentLocation(file: file, line: 1))
        }
        let inner = lines[1..<closing].joined(separator: "\n")
        let body = lines[(closing + 1)...].joined(separator: "\n")
        return Parts(frontmatter: (inner, 2), body: body, bodyLine: closing + 2)
    }

    private static func isFence(_ line: Substring, closing: Bool) -> Bool {
        var trimmed = line
        while let last = trimmed.last, last == " " || last == "\t" || last == "\r" { trimmed = trimmed.dropLast() }
        return trimmed == "---" || (closing && trimmed == "...")
    }
}

extension ContentFormat where Self == MarkdownContentFormat {
    /// Markdown with frontmatter decoded by `frontmatter` (e.g. `.markdown(frontmatter: .yaml)` with the YAML target).
    public static func markdown(frontmatter: any ContentFrontmatterDecoder, allowRawHTML: Bool = false,
                                requireFrontmatter: Bool = false) -> MarkdownContentFormat {
        MarkdownContentFormat(frontmatter: frontmatter, allowRawHTML: allowRawHTML, requireFrontmatter: requireFrontmatter)
    }
}

extension ContentFormatRegistry {
    /// Adds the `markdown` manifest format.
    ///
    /// Manifest options: `frontmatter` (one of the given decoder names, required), `rawHTML` (bool),
    /// `requireFrontmatter` (bool). Example: `{ "markdown": { "frontmatter": "yaml" } }`.
    public func registeringMarkdown(frontmatter decoders: [String: any ContentFrontmatterDecoder]) -> Self {
        registering("markdown") { options in
            var decoderName: String?
            var rawHTML = false, require = false
            for member in options?.members ?? [] {
                switch (member.key.string, member.value) {
                case ("frontmatter", .string(let name)): decoderName = name
                case ("rawHTML", .boolean(let flag)): rawHTML = flag
                case ("requireFrontmatter", .boolean(let flag)): require = flag
                case ("frontmatter", _), ("rawHTML", _), ("requireFrontmatter", _):
                    throw ContentError(.configuration, "markdown option '\(member.key.string)' has the wrong type")
                default:
                    throw ContentError(.configuration, "unknown markdown format option '\(member.key.string)'")
                }
            }
            guard let decoderName else {
                throw ContentError(.configuration, "markdown format needs a 'frontmatter' option; known: \(decoders.keys.sorted().joined(separator: ", "))")
            }
            guard let decoder = decoders[decoderName] else {
                throw ContentError(.configuration, "unknown frontmatter decoder '\(decoderName)'; known: \(decoders.keys.sorted().joined(separator: ", "))")
            }
            return MarkdownContentFormat(frontmatter: decoder, allowRawHTML: rawHTML, requireFrontmatter: require)
        }
    }
}
