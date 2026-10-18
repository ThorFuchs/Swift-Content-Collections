// SPDX-License-Identifier: Apache-2.0
import Foundation
import Liquid

/// Bounded conversion of a *trusted* application Encodable model into Liquid's
/// typed context. Never converts through JSONSerialization, AnyCodable or JSON
/// numbers; intentionally rejects integers outside Int and nonfinite doubles.
/// Arbitrary custom Encodable code runs on the caller's executor; this is not a
/// sandbox for hostile Codable implementations.
public struct LiquidVaporContextEncoder: Sendable {
    public struct Limits: Sendable, Equatable {
        public var maxNodes: Int
        public var maxDepth: Int
        public var maxUTF8Bytes: Int
        public init(maxNodes: Int = 100_000, maxDepth: Int = 64, maxUTF8Bytes: Int = 8_388_608) {
            self.maxNodes = maxNodes
            self.maxDepth = maxDepth
            self.maxUTF8Bytes = maxUTF8Bytes
        }
    }

    public let limits: Limits
    public init(limits: Limits = .init()) { self.limits = limits }

    public func encode<T: Encodable>(_ value: T) throws -> LiquidObject {
        guard limits.maxNodes > 0, limits.maxDepth > 0, limits.maxDepth <= 128, limits.maxUTF8Bytes > 0 else {
            throw LiquidVaporError.invalidEncodingConfiguration
        }
        try Task.checkCancellation()
        let state = _LiquidEncodingState(limits: limits)
        let root = _LiquidBox()
        let encoder = _LiquidEncoder(node: root, state: state, codingPath: [])
        try encoder.encode(value)
        try Task.checkCancellation()
        if let failure = state.failure { throw failure }
        guard case .object = root.kind else { throw LiquidVaporError.modelNotKeyed }
        guard case .object(let result) = try root.finish(state: state, depth: 1) else {
            throw LiquidVaporError.modelNotKeyed
        }
        try Task.checkCancellation()
        return result
    }
}

// The following references are strictly invocation-local. They are intentionally
// not Sendable and are never retained in a completed LiquidObject.
private struct _LiquidEntry {
    let name: String
    let value: _LiquidBox
}

private final class _LiquidObjectStorage {
    var entries: [_LiquidEntry] = []
    var keys: Set<[UInt8]> = []
}

private final class _LiquidArrayStorage {
    var elements: [_LiquidBox] = []
}

private final class _LiquidBox {
    enum Kind {
        case unset
        case value(LiquidValue)
        case object(_LiquidObjectStorage)
        case array(_LiquidArrayStorage)
    }

    var kind: Kind = .unset

    func prepareObject(state: _LiquidEncodingState) {
        guard state.failure == nil else { return }
        if case .unset = kind {
            kind = .object(_LiquidObjectStorage())
        } else if case .object = kind {
        } else {
            state.record(LiquidVaporError.invalidContainer("conflicting keyed container"))
        }
    }

    func prepareArray(state: _LiquidEncodingState) {
        guard state.failure == nil else { return }
        if case .unset = kind {
            kind = .array(_LiquidArrayStorage())
        } else if case .array = kind {
        } else {
            state.record(LiquidVaporError.invalidContainer("conflicting unkeyed container"))
        }
    }

    func put(key: String, value: _LiquidBox, state: _LiquidEncodingState) throws {
        guard case .object(let storage) = kind else {
            throw LiquidVaporError.invalidContainer("attempt to append keyed entry to non-object")
        }
        try state.chargeString(key)
        guard storage.keys.insert(Array(key.utf8)).inserted else {
            throw LiquidVaporError.duplicateModelKey(key)
        }
        storage.entries.append(.init(name: key, value: value))
    }

    func append(_ value: _LiquidBox) throws {
        guard case .array(let storage) = kind else {
            throw LiquidVaporError.invalidContainer("attempt to append array item to non-array")
        }
        storage.elements.append(value)
    }

    func finish(state: _LiquidEncodingState, depth: Int) throws -> LiquidValue {
        try Task.checkCancellation()
        guard depth <= state.limits.maxDepth else { throw LiquidVaporError.modelDepthExceeded }
        switch kind {
        case .unset:
            throw LiquidVaporError.modelEncodedNothing("(no Encodable value)")
        case .value(let value):
            return value
        case .array(let storage):
            let elements = storage.elements
            var built: [LiquidValue] = []
            built.reserveCapacity(elements.count)
            for element in elements { built.append(try element.finish(state: state, depth: depth + 1)) }
            return .array(built)
        case .object(let storage):
            let entries = storage.entries
            var built: [LiquidObject.Entry] = []
            built.reserveCapacity(entries.count)
            for entry in entries {
                let value = try entry.value.finish(state: state, depth: depth + 1)
                built.append(.init(entry.name, value))
            }
            return .object(LiquidObject(built))
        }
    }
}

private final class _LiquidEncodingState {
    let limits: LiquidVaporContextEncoder.Limits
    var nodes = 0
    var activeEncodings = 0
    var bytes = 0
    var failure: (any Error)?

    init(limits: LiquidVaporContextEncoder.Limits) { self.limits = limits }

    func record(_ error: any Error) {
        if failure == nil { failure = error }
    }

    func chargeNode(depth: Int) throws {
        if let failure { throw failure }
        try Task.checkCancellation()
        guard depth <= limits.maxDepth else { throw LiquidVaporError.modelDepthExceeded }
        guard nodes < limits.maxNodes else { throw LiquidVaporError.modelValueCapacityExceeded }
        nodes += 1
    }

    func enterEncoding() throws {
        if let failure { throw failure }
        guard activeEncodings < limits.maxDepth else { throw LiquidVaporError.modelDepthExceeded }
        activeEncodings += 1
    }

    func chargeString(_ string: String) throws {
        if let failure { throw failure }
        let n = string.utf8.count
        guard n <= limits.maxUTF8Bytes - bytes else {
            throw LiquidVaporError.modelStringCapacityExceeded
        }
        bytes += n
    }
}

private struct _LiquidEncoder: Encoder {
    let node: _LiquidBox
    let state: _LiquidEncodingState
    let codingPath: [any CodingKey]
    var userInfo: [CodingUserInfoKey: Any] { [:] }

    func container<Key: CodingKey>(keyedBy type: Key.Type) -> KeyedEncodingContainer<Key> {
        node.prepareObject(state: state)
        return KeyedEncodingContainer(_LiquidKeyed<Key>(node: node, state: state, codingPath: codingPath))
    }

    func unkeyedContainer() -> any UnkeyedEncodingContainer {
        node.prepareArray(state: state)
        return _LiquidUnkeyed(node: node, state: state, codingPath: codingPath)
    }

    func singleValueContainer() -> any SingleValueEncodingContainer {
        _LiquidSingle(node: node, state: state, codingPath: codingPath)
    }

    func encode<T: Encodable>(_ value: T) throws {
        do {
            try state.enterEncoding()
            defer { state.activeEncodings -= 1 }
            try encodeValue(value)
        } catch {
            state.record(error)
            throw error
        }
    }

    private func encodeValue<T: Encodable>(_ value: T) throws {
        try state.chargeNode(depth: codingPath.count + 1)
        guard case .unset = node.kind else {
            throw LiquidVaporError.invalidContainer("single value already written")
        }
        try Task.checkCancellation()
        let at = codingPath.map(\.stringValue).joined(separator: ".")
        if let scalar = try scalarValue(value, at: at) {
            node.kind = .value(scalar)
        } else {
            try value.encode(to: self)
            if case .unset = node.kind { throw LiquidVaporError.modelEncodedNothing(at) }
        }
    }

    // Keep the many checked cast temporaries off the recursive encoding frame,
    // including sanitizer builds whose instrumented frames are substantially larger.
    @inline(never)
    private func scalarValue<T: Encodable>(_ value: T, at: String) throws -> LiquidValue? {
        switch value {
        case let value as Bool:
            return .bool(value)
        case let value as String:
            try state.chargeString(value)
            return .string(value)
        case let value as Int:
            return .integer(value)
        case let value as Int8:
            return .integer(Int(value))
        case let value as Int16:
            return .integer(Int(value))
        case let value as Int32:
            return .integer(Int(value))
        case let value as Int64:
            guard let exact = Int(exactly: value) else { throw LiquidVaporError.modelNumberOutOfRange(at) }
            return .integer(exact)
        case let value as UInt:
            guard let exact = Int(exactly: value) else { throw LiquidVaporError.modelNumberOutOfRange(at) }
            return .integer(exact)
        case let value as UInt8:
            return .integer(Int(value))
        case let value as UInt16:
            return .integer(Int(value))
        case let value as UInt32:
            guard let exact = Int(exactly: value) else { throw LiquidVaporError.modelNumberOutOfRange(at) }
            return .integer(exact)
        case let value as UInt64:
            guard let exact = Int(exactly: value) else { throw LiquidVaporError.modelNumberOutOfRange(at) }
            return .integer(exact)
        case let value as Int128:
            guard let exact = Int(exactly: value) else { throw LiquidVaporError.modelNumberOutOfRange(at) }
            return .integer(exact)
        case let value as UInt128:
            guard let exact = Int(exactly: value) else { throw LiquidVaporError.modelNumberOutOfRange(at) }
            return .integer(exact)
        case let value as Float:
            guard value.isFinite else { throw LiquidVaporError.nonfiniteModelNumber(at) }
            return .number(Double(value))
        case let value as Double:
            guard value.isFinite else { throw LiquidVaporError.nonfiniteModelNumber(at) }
            return .number(value)
        case is Date:
            throw LiquidVaporError.unsupportedModelType("Date requires an explicit application strategy")
        case is Data:
            throw LiquidVaporError.unsupportedModelType("Data requires an explicit application strategy")
        case is Decimal:
            throw LiquidVaporError.unsupportedModelType("Decimal is not a Liquid exact-decimal value")
        default:
            return nil
        }
    }
}

private struct _LiquidKeyed<Key: CodingKey>: KeyedEncodingContainerProtocol {
    let node: _LiquidBox
    let state: _LiquidEncodingState
    let codingPath: [any CodingKey]

    mutating func encodeNil(forKey key: Key) throws {
        let child = try insert(forKey: key)
        try _LiquidEncoder(node: child, state: state, codingPath: codingPath + [key]).encodeNil()
    }

    mutating func encode<T: Encodable>(_ value: T, forKey key: Key) throws {
        let child = try insert(forKey: key)
        try _LiquidEncoder(node: child, state: state, codingPath: codingPath + [key]).encode(value)
    }

    func nestedContainer<NestedKey: CodingKey>(keyedBy keyType: NestedKey.Type, forKey key: Key)
        -> KeyedEncodingContainer<NestedKey>
    {
        let child = nonthrowingInsert(key: key)
        return _LiquidEncoder(node: child, state: state, codingPath: codingPath + [key]).container(keyedBy: keyType)
    }

    func nestedUnkeyedContainer(forKey key: Key) -> any UnkeyedEncodingContainer {
        let child = nonthrowingInsert(key: key)
        return _LiquidEncoder(node: child, state: state, codingPath: codingPath + [key]).unkeyedContainer()
    }

    func superEncoder() -> any Encoder {
        let key = _LiquidKey(stringValue: "super", intValue: nil)
        let child = nonthrowingInsert(key: key)
        return _LiquidEncoder(node: child, state: state, codingPath: codingPath + [key])
    }

    func superEncoder(forKey key: Key) -> any Encoder {
        let child = nonthrowingInsert(key: key)
        return _LiquidEncoder(node: child, state: state, codingPath: codingPath + [key])
    }

    private func insert(forKey key: Key) throws -> _LiquidBox {
        do { return try insertValue(forKey: key) } catch {
            state.record(error)
            throw error
        }
    }

    private func insertValue(forKey key: Key) throws -> _LiquidBox {
        try state.chargeNode(depth: codingPath.count + 2)
        let child = _LiquidBox()
        try node.put(key: key.stringValue, value: child, state: state)
        return child
    }

    private func nonthrowingInsert(key: any CodingKey) -> _LiquidBox {
        let child = _LiquidBox()
        do {
            try state.chargeNode(depth: codingPath.count + 2)
            try node.put(key: key.stringValue, value: child, state: state)
        } catch { state.record(error) }
        return child
    }
}

private struct _LiquidUnkeyed: UnkeyedEncodingContainer {
    let node: _LiquidBox
    let state: _LiquidEncodingState
    let codingPath: [any CodingKey]

    var count: Int {
        if case .array(let values) = node.kind { values.elements.count } else { 0 }
    }

    mutating func encodeNil() throws {
        let child = try append()
        let index = _LiquidKey(stringValue: "Index \(count - 1)", intValue: count - 1)
        try _LiquidEncoder(node: child, state: state, codingPath: codingPath + [index]).encodeNil()
    }

    mutating func encode<T: Encodable>(_ value: T) throws {
        let child = try append()
        let index = _LiquidKey(stringValue: "Index \(count - 1)", intValue: count - 1)
        try _LiquidEncoder(node: child, state: state, codingPath: codingPath + [index]).encode(value)
    }

    mutating func nestedContainer<NestedKey: CodingKey>(keyedBy keyType: NestedKey.Type) -> KeyedEncodingContainer<
        NestedKey
    > {
        let child = nonthrowingAppend()
        let index = _LiquidKey(stringValue: "Index \(max(0, count - 1))", intValue: max(0, count - 1))
        return _LiquidEncoder(node: child, state: state, codingPath: codingPath + [index]).container(keyedBy: keyType)
    }

    mutating func nestedUnkeyedContainer() -> any UnkeyedEncodingContainer {
        let child = nonthrowingAppend()
        let index = _LiquidKey(stringValue: "Index \(max(0, count - 1))", intValue: max(0, count - 1))
        return _LiquidEncoder(node: child, state: state, codingPath: codingPath + [index]).unkeyedContainer()
    }

    mutating func superEncoder() -> any Encoder {
        let child = nonthrowingAppend()
        let index = _LiquidKey(stringValue: "Index \(max(0, count - 1))", intValue: max(0, count - 1))
        return _LiquidEncoder(node: child, state: state, codingPath: codingPath + [index])
    }

    private func append() throws -> _LiquidBox {
        // Reserve before retaining the child, including explicit nil values.
        // Counts are conservative quotas, not serialized node counts.
        do { try state.chargeNode(depth: codingPath.count + 2) } catch {
            state.record(error)
            throw error
        }
        let child = _LiquidBox()
        try node.append(child)
        return child
    }

    private func nonthrowingAppend() -> _LiquidBox {
        let child = _LiquidBox()
        do {
            try state.chargeNode(depth: codingPath.count + 2)
            try node.append(child)
        } catch { state.record(error) }
        return child
    }
}

private struct _LiquidSingle: SingleValueEncodingContainer {
    let node: _LiquidBox
    let state: _LiquidEncodingState
    let codingPath: [any CodingKey]

    mutating func encodeNil() throws {
        do {
            try state.chargeNode(depth: codingPath.count + 1)
            guard case .unset = node.kind else {
                throw LiquidVaporError.invalidContainer("single value already written")
            }
            node.kind = .value(.null)
        } catch {
            state.record(error)
            throw error
        }
    }

    mutating func encode<T: Encodable>(_ value: T) throws {
        do {
            guard case .unset = node.kind else {
                throw LiquidVaporError.invalidContainer("single value already written")
            }
            try _LiquidEncoder(node: node, state: state, codingPath: codingPath).encode(value)
        } catch {
            state.record(error)
            throw error
        }
    }
}

private struct _LiquidKey: CodingKey {
    let stringValue: String
    let intValue: Int?
    init(stringValue: String, intValue: Int?) {
        self.stringValue = stringValue
        self.intValue = intValue
    }
    init?(stringValue: String) { self.init(stringValue: stringValue, intValue: nil) }
    init?(intValue: Int) { self.init(stringValue: "Index \(intValue)", intValue: intValue) }
}

extension _LiquidEncoder {
    fileprivate func encodeNil() throws {
        var single = singleValueContainer()
        try single.encodeNil()
    }
}
