import JSON
import SQLiteSwift

/// Entry data as text that SQLite's JSON functions read without changing a comparison.
enum StoredJSON {
    /// `1.0` and `1e3` become `1` and `1000`, because equal numbers must have the same SQLite type.
    static func text(of value: JSON) throws -> String {
        try JSONWriter().writeString(normalized(value))
    }

    private static func normalized(_ value: JSON) throws -> JSON {
        switch value {
        case .number(let number): return .number(number.int64.map { JSONNumber(integer: $0) } ?? number)
        case .string(let text): try refuseNUL(text); return value
        case .array(let items): return .array(try items.map(normalized))
        case .object(let object):
            return .object(try JSONObject(members: object.map { member in
                try refuseNUL(member.key.string)
                return JSONMember(member.key, value: try normalized(member.value))
            }))
        case .boolean, .null: return value
        }
    }

    /// SQLite's JSON functions end a text at NUL, so two different texts would be equal.
    private static func refuseNUL(_ text: String) throws(SQLiteError) {
        if text.utf8.contains(0) { throw .invalidArgument("content search: a text contains NUL") }
    }
}

extension JSONNumber {
    /// The number if it is an integer within `Int64`, however it was written.
    var int64: Int64? {
        if isZero { return 0 }
        guard isInteger, let text = try? numericText(style: .normalized) else { return nil }
        let parts = text.split(separator: "e")
        guard let mantissa = parts.first, let zeros = parts.count == 2 ? Int(parts[1]) : 0, (0...18).contains(zeros) else {
            return nil
        }
        return Int64(mantissa + String(repeating: "0", count: zeros))
    }
}
