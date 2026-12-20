import ContentCollections
import JSON
import TOML

/// TOML 1.0 via Swift-TOML, mapped to exact JSON: exact integers and floats, date-times as strings with their
/// exact source text, tables in source order, `inf`/`nan` and every TOML-spec violation are errors.
public struct TOMLContentFormat: ContentFormat {
    /// Records only: the name of a top-level array of tables whose elements are the records
    /// (e.g. `products` for `[[products]]`). Nil means each file's root table is one record.
    public let arrayKey: String?

    /// Creates the TOML format, optionally reading records from the array of tables `arrayKey`.
    public init(arrayKey: String? = nil) { self.arrayKey = arrayKey }

    public var identity: String { "toml-v1/\(arrayKey.map { "array=\($0)" } ?? "perFile")" }

    public func decode(_ bytes: [UInt8], context: ContentFormatContext) throws -> [ContentDecodedItem] {
        let limits = TOMLLimits(maxInputBytes: context.limits.maxFileBytes, maxDepth: context.limits.maxDepth)
        let root: JSON
        do { root = try TOMLParser(limits: limits).parse(bytes) } catch {
            let location = ContentLocation(file: context.file, line: error.line)
            switch error.code {
            case .cancelled: throw CancellationError()
            case .inputTooLarge, .depthLimitExceeded, .nodeLimitExceeded:
                throw ContentError(.limitExceeded, "TOML \(error.message)", location: location)
            default:
                throw ContentError(.decode, "invalid TOML: \(error.message) (column \(error.column))", location: location)
            }
        }
        guard context.mode == .records, let arrayKey else { return [ContentDecodedItem(data: root, line: 1)] }
        guard case .object(let table) = root, let value = table[arrayKey] else {
            throw ContentError(.decode, "expected a top-level array of tables '\(arrayKey)'", location: ContentLocation(file: context.file, line: 1))
        }
        guard case .array(let elements) = value else {
            throw ContentError(.decode, "'\(arrayKey)' is not an array", location: ContentLocation(file: context.file, line: 1))
        }
        return elements.enumerated().map { ContentDecodedItem(data: $1, index: $0) }
    }
}

extension ContentFormat where Self == TOMLContentFormat {
    /// TOML; each file's root table is one record (or the document).
    public static var toml: TOMLContentFormat { TOMLContentFormat() }
    /// TOML records from a top-level array of tables, e.g. `[[products]]`.
    public static func toml(arrayKey: String) -> TOMLContentFormat { TOMLContentFormat(arrayKey: arrayKey) }
}

extension ContentFormatRegistry {
    /// Adds the `toml` manifest format, with option `arrayKey` (string).
    public func registeringTOML() -> Self {
        registering("toml") { options in
            var arrayKey: String?
            for member in options?.members ?? [] {
                guard member.key.string == "arrayKey" else {
                    throw ContentError(.configuration, "unknown toml format option '\(member.key.string)'")
                }
                guard case .string(let key) = member.value, !key.isEmpty else {
                    throw ContentError(.configuration, "toml arrayKey must be a non-empty string")
                }
                arrayKey = key
            }
            return TOMLContentFormat(arrayKey: arrayKey)
        }
    }
}
