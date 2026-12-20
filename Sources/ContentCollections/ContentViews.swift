import JSON

/// What a comparison does when the pointer is missing in an entry. Must be stated explicitly.
public enum ContentMissingPolicy: String, Sendable, Hashable {
    /// Treat the entry as matching.
    case include
    /// Treat the entry as not matching.
    case exclude
}

/// A view filter. Comparisons use exact JSON equality.
public indirect enum ContentFilter: Sendable, Hashable, CustomStringConvertible {
    /// The value at the pointer equals the given value.
    case equals(String, JSON, ifMissing: ContentMissingPolicy)
    /// The value at the pointer differs from the given value.
    case notEquals(String, JSON, ifMissing: ContentMissingPolicy)
    /// The value at the pointer equals one of the given values.
    case oneOf(String, [JSON], ifMissing: ContentMissingPolicy)
    /// The pointer is present (a `null` value counts as present).
    case exists(String)
    /// The pointer is absent.
    case missing(String)
    /// Every filter matches.
    case all([ContentFilter])
    /// At least one filter matches.
    case any([ContentFilter])
    /// The filter does not match.
    case not(ContentFilter)

    public var description: String {
        enum Frame { case filter(ContentFilter), text(String) }
        var pending: [Frame] = [.filter(self)]
        var result = ""
        while let frame = pending.popLast() {
            switch frame {
            case .text(let text): result += text
            case .filter(let filter):
                switch filter {
                case .equals(let p, let v, let m): result += "equals(\(p), \(ContentJSONText.render(v)), \(m.rawValue))"
                case .notEquals(let p, let v, let m): result += "notEquals(\(p), \(ContentJSONText.render(v)), \(m.rawValue))"
                case .oneOf(let p, let vs, let m): result += "oneOf(\(p), \(ContentJSONText.render(.array(vs))), \(m.rawValue))"
                case .exists(let p): result += "exists(\(p))"
                case .missing(let p): result += "missing(\(p))"
                case .not(let inner): result += "not("; pending.append(.text(")")); pending.append(.filter(inner))
                case .all(let filters), .any(let filters):
                    if case .all = filter { result += "all(" } else { result += "any(" }
                    pending.append(.text(")"))
                    for index in filters.indices.reversed() {
                        pending.append(.filter(filters[index]))
                        if index > 0 { pending.append(.text(", ")) }
                    }
                }
            }
        }
        return result
    }

    var pointers: [String] {
        var pending = [self]
        var result: [String] = []
        while let filter = pending.popLast() {
            switch filter {
            case .equals(let p, _, _), .notEquals(let p, _, _), .oneOf(let p, _, _), .exists(let p), .missing(let p): result.append(p)
            case .all(let filters), .any(let filters): pending.append(contentsOf: filters.reversed())
            case .not(let inner): pending.append(inner)
            }
        }
        return result
    }
}

/// One sort key.
public struct ContentSortKey: Sendable, Hashable, CustomStringConvertible {
    /// The sort direction.
    public enum Order: String, Sendable, Hashable { case ascending, descending }
    /// Where entries without the value go.
    public enum MissingPlacement: String, Sendable, Hashable { case first, last }

    /// The JSON Pointer of the sort value.
    public var pointer: String
    /// Ascending or descending.
    public var order: Order
    /// Where entries without this value go. Independent of `order`.
    public var missing: MissingPlacement

    /// Creates a sort key.
    public init(_ pointer: String, _ order: Order = .ascending, missing: MissingPlacement = .last) {
        self.pointer = pointer; self.order = order; self.missing = missing
    }
    /// Sorts by the value at `pointer`, smallest first.
    public static func ascending(_ pointer: String, missing: MissingPlacement = .last) -> Self { .init(pointer, .ascending, missing: missing) }
    /// Sorts by the value at `pointer`, largest first.
    public static func descending(_ pointer: String, missing: MissingPlacement = .last) -> Self { .init(pointer, .descending, missing: missing) }

    public var description: String { "\(pointer) \(order.rawValue) missing=\(missing.rawValue)" }
}

/// A named, ordered selection over one records collection, evaluated at load time.
public struct ContentViewDefinition: Sendable, Hashable {
    /// How the groups of a grouped view are ordered.
    public enum GroupOrder: String, Sendable, Hashable {
        /// Groups appear in the order their key first appears in the sorted entries.
        case firstAppearance
        /// Groups are ordered by key (all keys must have the same kind).
        case key
    }

    /// The view name used with ``ContentSnapshot/view(_:)``.
    public var name: String
    /// The records collection or prepared collection the view reads.
    public var from: String
    /// Which entries the view keeps; nil keeps all.
    public var filter: ContentFilter?
    /// Sort keys, most significant first. Without keys, entries keep collection order.
    public var sort: [ContentSortKey]
    /// Entries skipped after sorting.
    public var offset: Int
    /// Maximum entries after the offset; nil for no limit.
    public var limit: Int?
    /// A pointer to a scalar, or a pattern ending in `/*` for an array of scalars.
    public var groupBy: String?
    /// How groups are ordered when `groupBy` is set.
    public var groupOrder: GroupOrder

    /// Declares a view. It is evaluated during every load.
    public init(_ name: String, from: String, filter: ContentFilter? = nil, sort: [ContentSortKey] = [],
                offset: Int = 0, limit: Int? = nil, groupBy: String? = nil, groupOrder: GroupOrder = .firstAppearance) {
        self.name = name; self.from = from; self.filter = filter; self.sort = sort
        self.offset = offset; self.limit = limit; self.groupBy = groupBy; self.groupOrder = groupOrder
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
    /// The entries that share one group key.
    public struct Group: Sendable {
        /// The group key.
        public let key: JSON
        /// The entries of this group, in view order.
        public let entries: [ContentEntry]
    }

    /// The view name.
    public let name: String
    /// The collection the view reads.
    public let collection: String
    /// Entries after filter, sort, offset and limit.
    public let entries: [ContentEntry]
    /// Groups, or nil when the view is not grouped.
    public let groups: [Group]?
}

// MARK: - Evaluation

struct ViewPreparationCounts {
    var work = 0
    var memberships = 0
}

enum ViewEvaluator {
    static func charge(_ counts: inout ViewPreparationCounts, limits: ContentLimits, view: ContentViewDefinition,
                       entry: ContentEntry? = nil, amount: Int = 1,
                       checkpoint: () throws -> Void = { try Task.checkCancellation() }) throws {
        try checkpoint()
        let (next, overflow) = counts.work.addingReportingOverflow(amount)
        guard amount >= 0, !overflow, next <= limits.maxViewWork else {
            throw ContentError(.limitExceeded, "view preparation exceeds maxViewWork", collection: view.from, location: entry?.location)
        }
        counts.work = next
    }

    static func evaluate(_ view: ContentViewDefinition, records: ContentRecords, counts: inout ViewPreparationCounts,
                         traversal: inout ReferenceTraversalCounts, limits: ContentLimits) throws -> ContentView {
        var selected: [ContentEntry] = []
        for entry in records {
            try charge(&counts, limits: limits, view: view, entry: entry)
            if let filter = view.filter {
                guard try matches(filter, entry, view: view, counts: &counts, limits: limits) else { continue }
            }
            selected.append(entry)
        }
        if !view.sort.isEmpty { selected = try sorted(selected, by: view.sort, view: view, counts: &counts, limits: limits) }
        let start = min(view.offset, selected.count)
        let length = min(view.limit ?? selected.count, selected.count - start)
        try charge(&counts, limits: limits, view: view, amount: length)
        let window = Array(selected[start..<(start + length)])
        let groups: [ContentView.Group]?
        if let pattern = view.groupBy {
            groups = try group(window, by: pattern, view: view, counts: &counts, traversal: &traversal, limits: limits)
        } else { groups = nil }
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

    static func matches(_ filter: ContentFilter, _ entry: ContentEntry, view: ContentViewDefinition,
                        counts: inout ViewPreparationCounts, limits: ContentLimits) throws -> Bool {
        func compare(_ pointer: String, _ missing: ContentMissingPolicy, _ test: (JSON) -> Bool) throws(ContentError) -> Bool {
            switch try presence(pointer, entry, view: view) {
            case .absent: return missing == .include
            case .null: return test(.null)
            case .value(let value): return test(value)
            }
        }
        enum Frame { case evaluate(ContentFilter), all([ContentFilter], Int), any([ContentFilter], Int), invert }
        var pending: [Frame] = [.evaluate(filter)]
        var result = false
        while let frame = pending.popLast() {
            try charge(&counts, limits: limits, view: view, entry: entry)
            switch frame {
            case .evaluate(let filter):
                switch filter {
                case .equals(let p, let v, let m): result = try compare(p, m) { $0 == v }
                case .notEquals(let p, let v, let m): result = try compare(p, m) { $0 != v }
                case .oneOf(let p, let values, let missing):
                    func contains(_ value: JSON) throws -> Bool {
                        for candidate in values {
                            try charge(&counts, limits: limits, view: view, entry: entry)
                            if candidate == value { return true }
                        }
                        return false
                    }
                    switch try presence(p, entry, view: view) {
                    case .absent: result = missing == .include
                    case .null: result = try contains(.null)
                    case .value(let value): result = try contains(value)
                    }
                case .exists(let p): result = try presence(p, entry, view: view) != .absent
                case .missing(let p): result = try presence(p, entry, view: view) == .absent
                case .all(let filters):
                    if filters.isEmpty { result = true }
                    else { pending.append(.all(filters, 1)); pending.append(.evaluate(filters[0])) }
                case .any(let filters):
                    if filters.isEmpty { result = false }
                    else { pending.append(.any(filters, 1)); pending.append(.evaluate(filters[0])) }
                case .not(let inner): pending.append(.invert); pending.append(.evaluate(inner))
                }
            case .all(let filters, let index):
                if result && index < filters.count { pending.append(.all(filters, index + 1)); pending.append(.evaluate(filters[index])) }
            case .any(let filters, let index):
                if !result && index < filters.count { pending.append(.any(filters, index + 1)); pending.append(.evaluate(filters[index])) }
            case .invert: result = !result
            }
        }
        return result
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

    static func chargeScalar(_ value: JSON, counts: inout ViewPreparationCounts, limits: ContentLimits,
                             view: ContentViewDefinition, entry: ContentEntry? = nil) throws {
        switch value {
        case .string(let text): try charge(&counts, limits: limits, view: view, entry: entry, amount: text.utf8.count)
        case .number(let number):
            let text = number.originalLexeme ?? (try? number.numericText(style: .normalized))
            try Task.checkCancellation()
            if let text { try charge(&counts, limits: limits, view: view, entry: entry, amount: text.utf8.count) }
        default: break
        }
    }

    static func sortValue(_ entry: ContentEntry, _ key: ContentSortKey, view: ContentViewDefinition,
                          counts: inout ViewPreparationCounts, limits: ContentLimits) throws -> SortValue? {
        switch try presence(key.pointer, entry, view: view) {
        case .absent: return nil
        case .null: throw failure(view, entry, "cannot sort by null; omit the field instead", pointer: key.pointer)
        case .value(let value):
            try chargeScalar(value, counts: &counts, limits: limits, view: view, entry: entry)
            guard let sortable = SortValue(value) else {
                throw failure(view, entry, "cannot sort by a \(ContentPointer.kindName(value)) value", pointer: key.pointer)
            }
            return sortable
        }
    }

    static func sorted(_ entries: [ContentEntry], by keys: [ContentSortKey], view: ContentViewDefinition,
                       counts: inout ViewPreparationCounts, limits: ContentLimits) throws -> [ContentEntry] {
        var table: [[SortValue?]] = []
        for entry in entries {
            var row: [SortValue?] = []
            for key in keys {
                try charge(&counts, limits: limits, view: view, entry: entry)
                row.append(try sortValue(entry, key, view: view, counts: &counts, limits: limits))
            }
            table.append(row)
        }
        // Every present value of one key must have the same kind.
        for (column, key) in keys.enumerated() {
            var kind: String?
            for (row, values) in table.enumerated() {
                try charge(&counts, limits: limits, view: view, entry: entries[row])
                guard let value = values[column] else { continue }
                if let kind, kind != value.kind {
                    throw failure(view, entries[row], "sort key mixes \(kind) and \(value.kind) values", pointer: key.pointer)
                }
                kind = value.kind
            }
        }
        let order = try sortedIndices(entries.count, view: view, counts: &counts, limits: limits) { a, b, comparisonCounts in
            for (column, key) in keys.enumerated() {
                try charge(&comparisonCounts, limits: limits, view: view)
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

    /// Stable iterative merge sort with checked work and cancellation between comparisons.
    static func sortedIndices(_ count: Int, view: ContentViewDefinition, counts: inout ViewPreparationCounts,
                              limits: ContentLimits, less: (Int, Int, inout ViewPreparationCounts) throws -> Bool) throws -> [Int] {
        try charge(&counts, limits: limits, view: view, amount: count)
        var order = Array(0..<count)
        var width = 1
        while width < count {
            try charge(&counts, limits: limits, view: view, amount: count)
            var output: [Int] = []
            output.reserveCapacity(count)
            var start = 0
            while start < count {
                let middle = start + min(width, count - start)
                let end = middle + min(width, count - middle)
                var left = start, right = middle
                while left < middle && right < end {
                    try charge(&counts, limits: limits, view: view)
                    if try less(order[right], order[left], &counts) { output.append(order[right]); right += 1 }
                    else { output.append(order[left]); left += 1 }
                }
                while left < middle {
                    if left % 1024 == 0 { try Task.checkCancellation() }
                    output.append(order[left]); left += 1
                }
                while right < end {
                    if right % 1024 == 0 { try Task.checkCancellation() }
                    output.append(order[right]); right += 1
                }
                start = end
            }
            order = output
            width = width > count / 2 ? count : width * 2
        }
        return order
    }

    static func group(_ entries: [ContentEntry], by text: String, view: ContentViewDefinition,
                      counts: inout ViewPreparationCounts, traversal: inout ReferenceTraversalCounts,
                      limits: ContentLimits) throws -> [ContentView.Group] {
        guard let pattern = ReferencePattern(text) else {
            throw ContentError(.invalidPointer, "view '\(view.name)': malformed groupBy pattern", pointer: text)
        }
        var keys: [JSON] = []
        var members: [[ContentEntry]] = []
        var indexes: [JSON: Int] = [:]
        for entry in entries {
            var seenForEntry: Set<JSON> = []
            try pattern.visit(in: entry.data, counts: &traversal, limits: limits, collection: entry.collection, location: entry.location) { match in
                try charge(&counts, limits: limits, view: view, entry: entry)
                switch match {
                case .null(let pointer):
                    throw failure(view, entry, "cannot group by null; omit the field instead", pointer: pointer)
                case .wrongKind(let pointer, let found):
                    throw failure(view, entry, "groupBy cannot look inside a \(found) value", pointer: pointer)
                case .value(let pointer, let value):
                    try chargeScalar(value, counts: &counts, limits: limits, view: view, entry: entry)
                    guard SortValue(value) != nil else {
                        throw failure(view, entry, "cannot group by a \(ContentPointer.kindName(value)) value", pointer: pointer)
                    }
                    guard seenForEntry.insert(value).inserted else { return }   // an entry joins each group once
                    let (next, overflow) = counts.memberships.addingReportingOverflow(1)
                    guard !overflow, next <= limits.maxGroupMemberships else {
                        throw ContentError(.limitExceeded, "view preparation exceeds maxGroupMemberships", collection: entry.collection, location: entry.location, pointer: pointer)
                    }
                    counts.memberships = next
                    if let index = indexes[value] { members[index].append(entry) } else {
                        indexes[value] = keys.count
                        keys.append(value); members.append([entry])
                    }
                }
            }
        }
        var groups = zip(keys, members).map { ContentView.Group(key: $0, entries: $1) }
        if view.groupOrder == .key {
            for key in keys { try chargeScalar(key, counts: &counts, limits: limits, view: view) }
            let values = keys.compactMap(SortValue.init)
            if let first = values.first, let mixed = values.first(where: { $0.kind != first.kind }) {
                throw ContentError(.viewEvaluation, "view '\(view.name)': group keys mix \(first.kind) and \(mixed.kind) values",
                                   collection: view.from, pointer: text)
            }
            let indices = try sortedIndices(groups.count, view: view, counts: &counts, limits: limits) { a, b, _ in SortValue.compare(values[a], values[b]) < 0 }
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
