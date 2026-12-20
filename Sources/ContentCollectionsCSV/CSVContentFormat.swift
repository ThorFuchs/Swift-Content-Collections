import ContentCollections
import CSV
import JSON

/// RFC 4180 CSV via Swift-CSV. Records collections only; the header row names the fields of every record.
///
/// Tab-separated values use this format with `delimiter: .tab`; quoting follows the same RFC 4180 rules
/// (a field containing a tab, quote or line break is quoted, `""` escapes a quote, no backslash escapes).
///
/// Cells are strings. `emptyCell` decides what an empty cell becomes. With `typing: .schema`, a cell becomes an
/// integer, number or boolean only when that column's property schema (`properties.<column>.type` at the schema
/// root) names exactly one of those types; a cell that does not convert is a `decode` error, never kept as a string.
public struct CSVContentFormat: ContentFormat {
    /// What an empty cell becomes.
    public enum EmptyCell: String, Sendable, Hashable {
        /// Omit the key (the default).
        case missing
        case null
        case emptyString
    }

    /// Whether cells stay strings or are typed by the schema.
    public enum Typing: String, Sendable, Hashable {
        /// Every cell stays a string (the default).
        case strings
        /// Convert cells by the column's schema type, see the type documentation.
        case schema
    }

    /// The field separator: comma, semicolon, tab or pipe.
    public let delimiter: CSVDelimiter
    /// What an empty cell becomes.
    public let emptyCell: EmptyCell
    /// Whether cells stay strings or are typed by the schema.
    public let typing: Typing

    /// Creates the CSV format.
    public init(delimiter: CSVDelimiter = .comma, emptyCell: EmptyCell = .missing, typing: Typing = .strings) {
        self.delimiter = delimiter; self.emptyCell = emptyCell; self.typing = typing
    }

    public var identity: String { "csv-v1/\(delimiter)/\(emptyCell.rawValue)/\(typing.rawValue)" }

    public func decode(_ bytes: [UInt8], context: ContentFormatContext) throws -> [ContentDecodedItem] {
        guard context.mode == .records else {
            throw ContentError(.configuration, "the CSV format supports records collections only", location: ContentLocation(file: context.file))
        }
        let limits = CSVLimits(maxInputBytes: context.limits.maxFileBytes, maxRecords: context.limits.maxEntries)
        let table: CSVTable
        do { table = try CSVParser(options: CSVOptions(delimiter: delimiter, header: .required), limits: limits).parse(bytes) } catch {
            let location = ContentLocation(file: context.file, line: error.line)
            switch error.code {
            case .cancelled: throw CancellationError()
            case .inputTooLarge, .tooManyRecords, .tooManyFields, .fieldTooLarge:
                throw ContentError(.limitExceeded, "CSV \(error.message)", location: location)
            default:
                throw ContentError(.decode, "invalid CSV: \(error.message) (column \(error.column))", location: location)
            }
        }
        let header = table.header ?? []
        let types = typing == .schema ? Self.columnTypes(header, schema: context.schema) : [:]
        var items: [ContentDecodedItem] = []
        for (index, record) in table.records.enumerated() {
            if index % 1024 == 0 { try Task.checkCancellation() }
            var members: [JSONMember] = []
            for (name, cell) in zip(header, record.fields) {
                let value: JSON
                if cell.isEmpty {
                    switch emptyCell {
                    case .missing: continue
                    case .null: value = .null
                    case .emptyString: value = .string("")
                    }
                } else if let type = types[name] {
                    value = try Self.convert(cell, to: type, column: name, location: ContentLocation(file: context.file, line: record.line, index: index))
                } else {
                    value = .string(cell)
                }
                members.append(JSONMember(name, value: value))
            }
            items.append(ContentDecodedItem(data: .object(try JSONObject(members: members)), line: record.line, index: index))
        }
        return items
    }

    enum ColumnType: String { case integer, number, boolean }

    /// Columns whose root-level property schema has exactly one of the convertible types.
    static func columnTypes(_ header: [String], schema: JSON?) -> [String: ColumnType] {
        guard case .object(let root)? = schema, case .object(let properties)? = root["properties"] else { return [:] }
        var result: [String: ColumnType] = [:]
        for name in header {
            guard case .object(let property)? = properties[name] else { continue }
            let declared: String?
            switch property["type"] {
            case .string(let type)?: declared = type
            case .array(let types)? where types.count == 1: if case .string(let type) = types[0] { declared = type } else { declared = nil }
            default: declared = nil
            }
            if let declared, let type = ColumnType(rawValue: declared) { result[name] = type }
        }
        return result
    }

    static func convert(_ cell: String, to type: ColumnType, column: String, location: ContentLocation) throws -> JSON {
        switch type {
        case .boolean:
            if cell == "true" { return .boolean(true) }
            if cell == "false" { return .boolean(false) }
        case .integer, .number:
            // Strict JSON number grammar: no leading '+', no thousands separators, no 'NaN'.
            if let parsed = try? JSON.parse(cell), case .number(let number) = parsed, type == .number || number.isInteger {
                return parsed
            }
        }
        let shown = cell.count <= 40 ? cell : String(cell.prefix(37)) + "..."
        throw ContentError(.decode, "cell '\(shown)' in column '\(column)' is not a valid \(type.rawValue)", location: location)
    }
}

extension ContentFormat where Self == CSVContentFormat {
    /// CSV with a header row; cells are strings unless `typing: .schema`.
    public static func csv(delimiter: CSVDelimiter = .comma, emptyCell: CSVContentFormat.EmptyCell = .missing,
                           typing: CSVContentFormat.Typing = .strings) -> CSVContentFormat {
        CSVContentFormat(delimiter: delimiter, emptyCell: emptyCell, typing: typing)
    }
}

extension ContentFormatRegistry {
    /// Adds the `csv` manifest format with options `delimiter` (`comma`, `semicolon`, `tab`, `pipe`),
    /// `emptyCell` (`missing`, `null`, `emptyString`) and `typing` (`strings`, `schema`).
    public func registeringCSV() -> Self {
        registering("csv") { options in
            var format = CSVContentFormat()
            for member in options?.members ?? [] {
                guard case .string(let text) = member.value else {
                    throw ContentError(.configuration, "csv option '\(member.key.string)' must be a string")
                }
                switch member.key.string {
                case "delimiter":
                    guard let delimiter = CSVDelimiter.allCases.first(where: { "\($0)" == text }) else {
                        throw ContentError(.configuration, "csv delimiter must be comma, semicolon, tab or pipe")
                    }
                    format = CSVContentFormat(delimiter: delimiter, emptyCell: format.emptyCell, typing: format.typing)
                case "emptyCell":
                    guard let value = CSVContentFormat.EmptyCell(rawValue: text) else {
                        throw ContentError(.configuration, "csv emptyCell must be missing, null or emptyString")
                    }
                    format = CSVContentFormat(delimiter: format.delimiter, emptyCell: value, typing: format.typing)
                case "typing":
                    guard let value = CSVContentFormat.Typing(rawValue: text) else {
                        throw ContentError(.configuration, "csv typing must be strings or schema")
                    }
                    format = CSVContentFormat(delimiter: format.delimiter, emptyCell: format.emptyCell, typing: value)
                default:
                    throw ContentError(.configuration, "unknown csv format option '\(member.key.string)'")
                }
            }
            return format
        }
    }
}
