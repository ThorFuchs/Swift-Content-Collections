import ContentCollections
import JSON
import SQLiteSwift

extension SQLitePredicate {
    /// Translates a content filter to SQL over a column that `StoredJSON` wrote.
    ///
    /// It selects the entries that a view with this filter selects: missing and `null` differ, and so do `true` and
    /// `1`. A filter is refused if SQLite could decide it differently: comparisons with arrays, objects, decimals and
    /// integers outside `Int64`. There is one difference: a pointer that leads through a scalar fails the load of a
    /// view, and here it is missing.
    public init(_ filter: ContentFilter, column: SQLiteIdentifier) throws(SQLiteError) {
        func compare(
            _ pointer: String, _ values: [JSON], _ missing: ContentMissingPolicy, negated: Bool = false
        ) throws(SQLiteError) -> SQLitePredicate {
            let paths = try Self.paths(pointer)
            var matches: [SQLitePredicate] = []
            for path in paths { for value in values { matches.append(try Self.equals(column, path, value)) } }
            let present: SQLitePredicate = negated
                ? .and([.or(paths.map { .exists(column, path: $0) }), .not(.or(matches))])
                : .or(matches)
            guard missing == .include else { return present }
            return .or([present, .and(paths.map { .missing(column, path: $0) })])
        }
        func translate(_ filters: [ContentFilter]) throws(SQLiteError) -> [SQLitePredicate] {
            var result: [SQLitePredicate] = []
            for filter in filters { result.append(try SQLitePredicate(filter, column: column)) }
            return result
        }
        switch filter {
        case .equals(let pointer, let value, let missing): self = try compare(pointer, [value], missing)
        case .notEquals(let pointer, let value, let missing): self = try compare(pointer, [value], missing, negated: true)
        case .oneOf(let pointer, let values, let missing): self = try compare(pointer, values, missing)
        case .exists(let pointer): self = .or(try Self.paths(pointer).map { .exists(column, path: $0) })
        case .missing(let pointer): self = .and(try Self.paths(pointer).map { .missing(column, path: $0) })
        case .all(let filters): self = .and(try translate(filters))
        case .any(let filters): self = .or(try translate(filters))
        case .not(let inner): self = .not(try SQLitePredicate(inner, column: column))
        }
    }

    /// The type is compared as well, so the condition is never NULL and can be negated.
    private static func equals(
        _ column: SQLiteIdentifier, _ path: SQLiteJSONPath, _ value: JSON
    ) throws(SQLiteError) -> SQLitePredicate {
        switch value {
        case .null: return .hasType(column, path: path, .null)
        case .boolean(let flag): return .hasType(column, path: path, flag ? .true : .false)
        case .string(let text) where !text.utf8.contains(0):
            return .and([.hasType(column, path: path, .text), .equals(column, path: path, .text(text))])
        case .number(let number):
            // SQLite reads the integer below Int64.min as that same number.
            if let integer = number.int64, integer != .min {
                return .and([.hasType(column, path: path, .integer), .equals(column, path: path, .integer(integer))])
            }
        default: break
        }
        throw .invalidArgument("content filter: only strings, Int64 integers, booleans and null can be compared in SQL")
    }

    /// A JSON Pointer as JSON paths. `/tags/0` is an array position or a member named "0"; a value has only one of them.
    private static func paths(_ pointer: String) throws(SQLiteError) -> [SQLiteJSONPath] {
        guard let tokens = try? JSONPointer(parsing: pointer).tokens else {
            throw .invalidArgument("content filter: malformed JSON Pointer \(pointer)")
        }
        var paths = ["$"]
        for token in tokens.map(\.string) {
            let isPosition = Int(token).map { String($0) == token && $0 >= 0 } ?? false
            guard !token.contains("\""), !isPosition || paths.count <= 4 else {
                throw .invalidArgument("content filter: the pointer \(pointer) has no JSON path")
            }
            paths = paths.flatMap { isPosition ? [$0 + ".\"\(token)\"", $0 + "[\(token)]"] : [$0 + ".\"\(token)\""] }
        }
        return paths.map { SQLiteJSONPath($0) }
    }
}
