import JSON

/// Decodes a block of frontmatter text (e.g. YAML between `---` fences) into exact JSON.
///
/// Lives in the core so that format targets (YAML, TOML, …) can provide decoders without depending on Markdown.
/// Throw `ContentError` with code `decode` (or `limitExceeded`), using absolute file lines where possible.
public protocol ContentFrontmatterDecoder: Sendable {
    /// Stable identity included in the snapshot generation.
    var identity: String { get }
    /// - Parameters:
    ///   - text: The frontmatter text without its fences.
    ///   - firstLine: 1-based line in the file where `text` starts, for error locations.
    ///   - context: The file being decoded, including the load's limits.
    func decode(_ text: String, firstLine: Int, context: ContentFormatContext) throws -> JSON
}
