import ContentCollections
import Foundation
import JSON
import SQLiteSwift

/// One column of a record query: the member it becomes and the only storage class it accepts.
public struct RecordColumn: Sendable, Hashable {
    public enum Kind: Sendable, Hashable {
        /// INTEGER, kept exactly over the whole `Int64` range.
        case integer
        /// INTEGER 0 or 1.
        case boolean
        /// TEXT, kept as a string. `007` stays `"007"`.
        case text
        /// TEXT that holds one JSON value. Numbers keep their digits: `12.00` stays `12.00`.
        case json
    }

    /// What a record contains where SQL has NULL.
    public enum NullRule: Sendable, Hashable { case null, omit }

    public let name: String
    public let kind: Kind
    public let ifNull: NullRule

    public init(_ name: String, _ kind: Kind, ifNull: NullRule = .null) {
        self.name = name; self.kind = kind; self.ifNull = ifNull
    }
}

/// A query whose rows become one JSON array file of the captured project.
///
/// The host writes the SQL; it never comes from content. Values are bound, not inserted into the text. Select every
/// column by name and end `ORDER BY` with something unique, or the same content could load in another order.
///
/// REAL and BLOB are always refused. A decimal belongs in a TEXT column that is declared as `.json`.
public struct RecordQuery: Sendable {
    /// Names the query in errors.
    public let name: String
    /// Where the captured project finds the records, for example `records/posts.json`.
    public let file: String
    public let sql: String
    public let bindings: [SQLiteRawValue]
    public let columns: [RecordColumn]
    /// What a source opened by `ContentCapture` lets this query read and call.
    public let tables: Set<String>
    public let functions: Set<String>

    public init(_ name: String, file: String, sql: String, bindings: [SQLiteRawValue] = [], columns: [RecordColumn],
                tables: Set<String>, functions: Set<String> = []) {
        self.name = name; self.file = file; self.sql = sql; self.bindings = bindings; self.columns = columns
        self.tables = tables; self.functions = functions
    }

    /// Turns the rows into the bytes of `file`: one object per line, with members in column order.
    ///
    /// No rows are `[]`. They also carry no column labels, so a wrong declaration shows only once there is a row.
    public func project(_ rows: [SQLiteRawRow], maxBytes: Int = .max) throws -> [UInt8] {
        var names = Set<String>()
        for column in columns where column.name.isEmpty || !names.insert(column.name).inserted {
            throw error(.configuration, "declares the column '\(column.name)' twice or without a name")
        }
        let writer = JSONWriter(options: JSONWritingOptions(numberStyle: .preserved))
        var output = Array("[".utf8)
        for (index, row) in rows.enumerated() {
            try Task.checkCancellation()
            // Rows are read by position. The labels must match, so a changed SELECT list cannot shift the values.
            guard row.columnNames.map({ Array($0.utf8) }) == columns.map({ Array($0.name.utf8) }) else {
                throw error(.configuration, "returns the columns \(row.columnNames), but declares \(columns.map(\.name))")
            }
            var members: [JSONMember] = []
            for (column, value) in zip(columns, row.values) {
                if case .null = value {
                    if column.ifNull == .null { members.append(JSONMember(column.name, value: .null)) }
                } else {
                    members.append(JSONMember(column.name, value: try member(value, column, row: index)))
                }
            }
            output += Array((index == 0 ? "\n" : ",\n").utf8)
            output += try writer.write(.object(try JSONObject(members: members)))
            guard output.count <= maxBytes - 3 else { throw error(.limitExceeded, "produces more than maxTotalBytes", row: index) }
        }
        return output + Array((rows.isEmpty ? "]\n" : "\n]\n").utf8)
    }

    private func member(_ value: SQLiteRawValue, _ column: RecordColumn, row: Int) throws -> JSON {
        switch (column.kind, value) {
        case (.integer, .integer(let number)):
            return .number(JSONNumber(integer: number))
        case (.boolean, .integer(let number)) where number == 0 || number == 1:
            return .boolean(number == 1)
        case (.text, .text(let bytes)):
            guard let text = String(validating: bytes, as: UTF8.self) else {
                throw error(.decode, "invalid UTF-8", row: row, column: column.name)
            }
            return .string(text)
        case (.json, .text(let bytes)):
            do { return try JSONParser().parse(Data(bytes)) } catch let failure {
                if failure.isCancellation { throw CancellationError() }
                let code: ContentError.Code = failure.category == .resource ? .limitExceeded : .decode
                throw error(code, "invalid JSON (\(failure.code))", row: row, column: column.name)
            }
        default:
            // The kind only. The value could be private.
            throw error(.decode, "expected \(column.kind), found \(value.kind)", row: row, column: column.name)
        }
    }

    func error(_ code: ContentError.Code, _ message: String, row: Int? = nil, column: String? = nil) -> ContentError {
        ContentError(code, "query '\(name)': \(message)", location: ContentLocation(file: file, index: row),
                     pointer: column.map { "/" + $0.replacing("~", with: "~0").replacing("/", with: "~1") })
    }
}
