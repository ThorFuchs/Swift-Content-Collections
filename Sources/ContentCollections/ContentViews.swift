import JSON

/// What a comparison does when the pointer is missing in an entry. Must be stated explicitly.
public enum ContentMissingPolicy: String, Sendable, Hashable {
    case include
    case exclude
}

/// A view filter. Comparisons use exact JSON equality.
public indirect enum ContentFilter: Sendable, Hashable, CustomStringConvertible {
    case equals(String, JSON, ifMissing: ContentMissingPolicy)
    case notEquals(String, JSON, ifMissing: ContentMissingPolicy)
    case oneOf(String, [JSON], ifMissing: ContentMissingPolicy)
    /// The pointer is present (a `null` value counts as present).
    case exists(String)
    /// The pointer is absent.
    case missing(String)
    case all([ContentFilter])
    case any([ContentFilter])
    case not(ContentFilter)

    public var description: String {
        switch self {
        case .equals(let p, let v, let m): "equals(\(p), \(ContentJSONText.render(v)), \(m.rawValue))"
        case .notEquals(let p, let v, let m): "notEquals(\(p), \(ContentJSONText.render(v)), \(m.rawValue))"
        case .oneOf(let p, let vs, let m): "oneOf(\(p), \(ContentJSONText.render(.array(vs))), \(m.rawValue))"
        case .exists(let p): "exists(\(p))"
        case .missing(let p): "missing(\(p))"
        case .all(let fs): "all(\(fs.map(\.description).joined(separator: ", ")))"
        case .any(let fs): "any(\(fs.map(\.description).joined(separator: ", ")))"
        case .not(let f): "not(\(f))"
        }
    }

    var pointers: [String] {
        switch self {
        case .equals(let p, _, _), .notEquals(let p, _, _), .oneOf(let p, _, _), .exists(let p), .missing(let p): [p]
        case .all(let fs), .any(let fs): fs.flatMap(\.pointers)
        case .not(let f): f.pointers
        }
    }
}

/// One sort key.
public struct ContentSortKey: Sendable, Hashable, CustomStringConvertible {
    public enum Order: String, Sendable, Hashable { case ascending, descending }
    public enum MissingPlacement: String, Sendable, Hashable { case first, last }

    public var pointer: String
    public var order: Order
    /// Where entries without this value go. Independent of `order`.
    public var missing: MissingPlacement

    public init(_ pointer: String, _ order: Order = .ascending, missing: MissingPlacement = .last) {
        self.pointer = pointer; self.order = order; self.missing = missing
    }
    public static func ascending(_ pointer: String, missing: MissingPlacement = .last) -> Self { .init(pointer, .ascending, missing: missing) }
    public static func descending(_ pointer: String, missing: MissingPlacement = .last) -> Self { .init(pointer, .descending, missing: missing) }

    public var description: String { "\(pointer) \(order.rawValue) missing=\(missing.rawValue)" }
}

/// A named, ordered selection over one records collection, evaluated at load time.
public struct ContentViewDefinition: Sendable, Hashable {
    public enum GroupOrder: String, Sendable, Hashable {
        /// Groups appear in the order their key first appears in the sorted entries.
        case firstAppearance
        /// Groups are ordered by key (all keys must have the same kind).
        case key
    }

    public var name: String
    public var from: String
    public var filter: ContentFilter?
    public var sort: [ContentSortKey]
    public var offset: Int
    public var limit: Int?
    /// A pointer to a scalar, or a pattern ending in `/*` for an array of scalars.
    public var groupBy: String?
    public var groupOrder: GroupOrder

    public init(_ name: String, from: String, filter: ContentFilter? = nil, sort: [ContentSortKey] = [],
                offset: Int = 0, limit: Int? = nil, groupBy: String? = nil, groupOrder: GroupOrder = .firstAppearance) {
        self.name = name; self.from = from; self.filter = filter; self.sort = sort
        self.offset = offset; self.limit = limit; self.groupBy = groupBy; self.groupOrder = groupOrder
    }

    var identityDescription: String {
        "\(name) from=\(from) filter=\(filter.map(\.description) ?? "-") sort=[\(sort.map(\.description).joined(separator: ", "))] "
            + "offset=\(offset) limit=\(limit.map(String.init) ?? "-") groupBy=\(groupBy ?? "-") groupOrder=\(groupOrder.rawValue)"
    }

    static func isValidName(_ name: String) -> Bool {
        let scalars = Array(name.unicodeScalars)
        guard let first = scalars.first, ("a"..."z").contains(first) || ("A"..."Z").contains(first) else { return false }
        return scalars.allSatisfy { ("a"..."z").contains($0) || ("A"..."Z").contains($0) || ("0"..."9").contains($0) || $0 == "_" || $0 == "-" }
    }

    func validate(collections: [ContentCollectionDefinition], preparedNames: Set<String> = []) -> [ContentError] {
        var errors: [ContentError] = []
        let label = "view '\(name)'"
        if !Self.isValidName(name) {
            errors.append(ContentError(.configuration, "\(label): name must match [A-Za-z][A-Za-z0-9_-]*"))
        }
        if let source = collections.first(where: { $0.name == from }) {
            if source.mode != .records { errors.append(ContentError(.configuration, "\(label): source '\(from)' is not a records collection")) }
        } else if !preparedNames.contains(from) {
            errors.append(ContentError(.configuration, "\(label): unknown collection '\(from)'"))
        }
        if offset < 0 { errors.append(ContentError(.configuration, "\(label): offset must not be negative")) }
        if let limit, limit < 0 { errors.append(ContentError(.configuration, "\(label): limit must not be negative")) }
        for pointer in (filter?.pointers ?? []) + sort.map(\.pointer) where ContentPointer.parse(pointer) == nil {
            errors.append(ContentError(.invalidPointer, "\(label): malformed JSON Pointer", pointer: pointer))
        }
        if let groupBy, ReferencePattern(groupBy) == nil {
            errors.append(ContentError(.invalidPointer, "\(label): malformed groupBy pattern", pointer: groupBy))
        }
        return errors
    }
}

/// The result of a view: its entries, and its groups when the view declares `groupBy`.
public struct ContentView: Sendable {
    public struct Group: Sendable {
        public let key: JSON
        public let entries: [ContentEntry]
    }

    public let name: String
    public let collection: String
    /// Entries after filter, sort, offset and limit.
    public let entries: [ContentEntry]
    /// Groups, or nil when the view is not grouped.
    public let groups: [Group]?
}

// MARK: - Evaluation

enum ViewEvaluator {
    static func evaluate(_ view: ContentViewDefinition, records: ContentRecords) throws(ContentError) -> ContentView {
        var selected: [ContentEntry] = []
        for entry in records {
            if let filter = view.filter {
                guard try matches(filter, entry, view: view) else { continue }
            }
            selected.append(entry)
        }
        if !view.sort.isEmpty { selected = try sorted(selected, by: view.sort, view: view) }
        let start = min(view.offset, selected.count)
        var window = Array(selected[start...])
        if let limit = view.limit, window.count > limit { window = Array(window.prefix(limit)) }
        let groups = try view.groupBy.map { pattern throws(ContentError) in try group(window, by: pattern, view: view) }
        return ContentView(name: view.name, collection: view.from, entries: window, groups: groups)
    }

    static func failure(_ view: ContentViewDefinition, _ entry: ContentEntry, _ message: String, pointer: String) -> ContentError {
        ContentError(.viewEvaluation, "view '\(view.name)': \(message)", collection: entry.collection, location: entry.location, pointer: pointer)
    }

    static func presence(_ pointer: String, _ entry: ContentEntry, view: ContentViewDefinition) throws(ContentError) -> JSONPresence<JSON> {
        do { return try entry.value(at: pointer) } catch {
            throw failure(view, entry, error.message, pointer: pointer)
        }
    }

    static func matches(_ filter: ContentFilter, _ entry: ContentEntry, view: ContentViewDefinition) throws(ContentError) -> Bool {
        func compare(_ pointer: String, _ missing: ContentMissingPolicy, _ test: (JSON) -> Bool) throws(ContentError) -> Bool {
            switch try presence(pointer, entry, view: view) {
            case .absent: return missing == .include
            case .null: return test(.null)
            case .value(let value): return test(value)
            }
        }
        switch filter {
        case .equals(let p, let v, let m): return try compare(p, m) { $0 == v }
        case .notEquals(let p, let v, let m): return try compare(p, m) { $0 != v }
        case .oneOf(let p, let vs, let m): return try compare(p, m) { vs.contains($0) }
        case .exists(let p): return try presence(p, entry, view: view) != .absent
        case .missing(let p): return try presence(p, entry, view: view) == .absent
        case .all(let fs):
            for f in fs where !(try matches(f, entry, view: view)) { return false }
            return true
        case .any(let fs):
            for f in fs where try matches(f, entry, view: view) { return true }
            return false
        case .not(let f): return !(try matches(f, entry, view: view))
        }
    }

    /// A value that can be ordered: numbers exactly, strings by Unicode scalars, booleans false < true.
    enum SortValue {
        case number(ExactDecimal), string([UInt32]), boolean(Bool)

        var kind: String {
            switch self { case .number: "number"; case .string: "string"; case .boolean: "boolean" }
        }

        init?(_ value: JSON) {
            switch value {
            case .number(let n): guard let d = ExactDecimal(n) else { return nil }; self = .number(d)
            case .string(let s): self = .string(s.unicodeScalars.map(\.value))
            case .boolean(let b): self = .boolean(b)
            default: return nil
            }
        }

        static func compare(_ a: SortValue, _ b: SortValue) -> Int {
            switch (a, b) {
            case (.number(let x), .number(let y)): return ExactDecimal.compare(x, y)
            case (.string(let x), .string(let y)): return x == y ? 0 : (x.lexicographicallyPrecedes(y) ? -1 : 1)
            case (.boolean(let x), .boolean(let y)): return x == y ? 0 : (!x ? -1 : 1)
            default: return 0
            }
        }
    }

    static func sortValue(_ entry: ContentEntry, _ key: ContentSortKey, view: ContentViewDefinition) throws(ContentError) -> SortValue? {
        switch try presence(key.pointer, entry, view: view) {
        case .absent: return nil
        case .null: throw failure(view, entry, "cannot sort by null; omit the field instead", pointer: key.pointer)
        case .value(let value):
            guard let sortable = SortValue(value) else {
                throw failure(view, entry, "cannot sort by a \(ContentPointer.kindName(value)) value", pointer: key.pointer)
            }
            return sortable
        }
    }

    static func sorted(_ entries: [ContentEntry], by keys: [ContentSortKey], view: ContentViewDefinition) throws(ContentError) -> [ContentEntry] {
        var table: [[SortValue?]] = []
        for entry in entries {
            var row: [SortValue?] = []
            for key in keys { row.append(try sortValue(entry, key, view: view)) }
            table.append(row)
        }
        // Every present value of one key must have the same kind.
        for (column, key) in keys.enumerated() {
            var kind: String?
            for (row, values) in table.enumerated() {
                guard let value = values[column] else { continue }
                if let kind, kind != value.kind {
                    throw failure(view, entries[row], "sort key mixes \(kind) and \(value.kind) values", pointer: key.pointer)
                }
                kind = value.kind
            }
        }
        let order = entries.indices.sorted { a, b in
            for (column, key) in keys.enumerated() {
                switch (table[a][column], table[b][column]) {
                case (nil, nil): continue
                case (nil, _): return key.missing == .first
                case (_, nil): return key.missing == .last
                case (let x?, let y?):
                    let result = SortValue.compare(x, y)
                    if result != 0 { return key.order == .ascending ? result < 0 : result > 0 }
                }
            }
            return a < b   // stable: ties keep collection order
        }
        return order.map { entries[$0] }
    }

    static func group(_ entries: [ContentEntry], by text: String, view: ContentViewDefinition) throws(ContentError) -> [ContentView.Group] {
        guard let pattern = ReferencePattern(text) else {
            throw ContentError(.invalidPointer, "view '\(view.name)': malformed groupBy pattern", pointer: text)
        }
        var keys: [JSON] = []
        var members: [[ContentEntry]] = []
        for entry in entries {
            var seenForEntry: [JSON] = []
            for match in pattern.matches(in: entry.data) {
                switch match {
                case .null(let pointer):
                    throw failure(view, entry, "cannot group by null; omit the field instead", pointer: pointer)
                case .wrongKind(let pointer, let found):
                    throw failure(view, entry, "groupBy cannot look inside a \(found) value", pointer: pointer)
                case .value(let pointer, let value):
                    guard SortValue(value) != nil else {
                        throw failure(view, entry, "cannot group by a \(ContentPointer.kindName(value)) value", pointer: pointer)
                    }
                    guard !seenForEntry.contains(value) else { continue }   // an entry joins each group once
                    seenForEntry.append(value)
                    if let index = keys.firstIndex(of: value) { members[index].append(entry) } else {
                        keys.append(value); members.append([entry])
                    }
                }
            }
        }
        var groups = zip(keys, members).map { ContentView.Group(key: $0, entries: $1) }
        if view.groupOrder == .key {
            let values = keys.compactMap(SortValue.init)
            if let first = values.first, let mixed = values.first(where: { $0.kind != first.kind }) {
                throw ContentError(.viewEvaluation, "view '\(view.name)': group keys mix \(first.kind) and \(mixed.kind) values",
                                   collection: view.from, pointer: text)
            }
            let indices = groups.indices.sorted { SortValue.compare(values[$0], values[$1]) < 0 }
            groups = indices.map { groups[$0] }
        }
        return groups
    }
}

/// An exact decimal for ordering, built from Swift-JSON's normalized numeric text (`[-]digits[e exponent]`).
struct ExactDecimal {
    let negative: Bool
    /// Significant digits without leading or trailing zeros; empty for zero.
    let digits: [UInt8]
    /// Position of the decimal point relative to the first digit: value = 0.d1d2... × 10^magnitude.
    let magnitude: Int64

    init?(_ number: JSONNumber) {
        guard let text = try? number.numericText(style: .normalized) else { return nil }
        var mantissa = Substring(text)
        var exponent: Int64 = 0
        if let e = text.firstIndex(where: { $0 == "e" || $0 == "E" }) {
            guard let parsed = Int64(text[text.index(after: e)...]) else { return nil }
            exponent = parsed; mantissa = text[..<e]
        }
        negative = mantissa.hasPrefix("-")
        if negative { mantissa = mantissa.dropFirst() }
        var integerPart = mantissa, fraction: Substring = ""
        if let dot = mantissa.firstIndex(of: ".") {
            integerPart = mantissa[..<dot]; fraction = mantissa[mantissa.index(after: dot)...]
        }
        var all = Array((integerPart + fraction).utf8).map { $0 - 48 }
        var pointPosition = Int64(integerPart.count) + exponent
        while let first = all.first, first == 0 { all.removeFirst(); pointPosition -= 1 }
        while let last = all.last, last == 0 { all.removeLast() }
        digits = all
        magnitude = all.isEmpty ? 0 : pointPosition
    }

    static func compare(_ a: ExactDecimal, _ b: ExactDecimal) -> Int {
        let aZero = a.digits.isEmpty, bZero = b.digits.isEmpty
        if aZero && bZero { return 0 }
        let aSign = aZero ? 0 : (a.negative ? -1 : 1), bSign = bZero ? 0 : (b.negative ? -1 : 1)
        if aSign != bSign { return aSign < bSign ? -1 : 1 }
        var result: Int
        if a.magnitude != b.magnitude {
            result = a.magnitude < b.magnitude ? -1 : 1
        } else if a.digits == b.digits {
            result = 0
        } else {
            result = a.digits.lexicographicallyPrecedes(b.digits) ? -1 : 1
        }
        return aSign < 0 ? -result : result
    }
}
