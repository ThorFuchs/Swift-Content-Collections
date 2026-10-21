import ContentCollectionsCore
import JSON

extension _SCCVCodec {
    /// Caller retains/accounted input during this synchronous borrowed operation.
    package func encode(_ value: JSON) throws -> _SCCVEncoded {
        try event(.entry)
        let region = try budget.reserve(.retainedBytes, amount: regionBytes)
        var transferred = false
        defer { if !transferred { region.release() } }
        do {
            let admitted = try admit(value)
            let writer = SCCVWriter(owner: self)
            try writer.append([0x53, 0x43, 0x43, 0x56, 0, 1])
            try writer.value(admitted, parentDepth: 0)
            try budget.checkCancellation()
            let bytes = _SCCVBytes(writer.bytes, region: region)
            // Region has transferred even if subsequent hashing fails; the local
            // byte bundle then releases it on actual destruction, with no alias out.
            transferred = true
            let blob = try rawBlob(bytes)
            return _SCCVEncoded(wire: bytes, blob: blob)
        } catch { throw map(error) }
    }
    package func decode(_ bytes: [UInt8]) throws -> _SCCVDecoded {
        try event(.entry)
        try cap(UInt64(bytes.count), limits.wireBytes)
        let region = try budget.reserve(.retainedBytes, amount: regionBytes)
        var transferred = false
        defer { if !transferred { region.release() } }
        do {
            let reader = SCCVReader(owner: self, bytes: bytes)
            for expected: UInt8 in [0x53,0x43,0x43,0x56,0,1] {
                guard try reader.byte() == expected else { throw fail() }
            }
            let provisional = try reader.value(parentDepth: 0)
            guard reader.index == bytes.count else { throw fail() }
            // No provisional enum/array/String escapes. This actual finite public
            // call admits the complete graph, including all constructed arrays.
            let value = try admit(provisional)
            try budget.checkCancellation()
            transferred = true
            return _SCCVDecoded(value, region: region)
        } catch { throw map(error) }
    }
}

private class SCCVTraversal {
    let owner: _SCCVCodec
    var nodes: UInt64 = 0, items: UInt64 = 0, textBytes: UInt64 = 0
    init(owner: _SCCVCodec) { self.owner = owner }
    func node() throws {
        nodes = try owner.adding(nodes, 1); try owner.cap(nodes, owner.limits.nodes, .visitedEntries); try owner.work()
    }
    func children(_ count: UInt64) throws {
        items = try owner.adding(items, count); try owner.cap(items, owner.limits.items, .visitedEntries)
        // Check the minimum required remaining nodes before container growth.
        try owner.cap(try owner.adding(nodes, count), owner.limits.nodes, .visitedEntries)
    }
    func depth(_ parent: UInt64) throws -> UInt64 {
        let depth = try owner.adding(parent, 1)
        try owner.cap(depth, min(owner.limits.depth, owner.budget.snapshot().caps[.valueDepth]!), .valueDepth)
        return depth
    }
    func text(_ count: UInt64, key: Bool, number: Bool = false) throws {
        let maximum = number ? owner.limits.numberTokenBytes : key ? min(owner.limits.keyBytes, owner.budget.snapshot().caps[.persistedJSONKeyBytes]!) : owner.limits.stringBytes
        try owner.cap(count, maximum, key ? .persistedJSONKeyBytes : .outputBytes)
        textBytes = try owner.adding(textBytes, count)
        try owner.cap(textBytes, owner.limits.textBytes, .outputBytes)
    }
}
private final class SCCVWriter: SCCVTraversal {
    var bytes: [UInt8] = []
    func byte(_ byte: UInt8) throws {
        try owner.cap(try owner.adding(UInt64(bytes.count), 1), owner.limits.wireBytes)
        try owner.work(); bytes.append(byte)
    }
    func append(_ input: [UInt8]) throws { for value in input { try byte(value) } }
    func integer(_ value: UInt64) throws {
        // No host endian or variable-width encoding.
        for shift in stride(from: 56, through: 0, by: -8) { try byte(UInt8(truncatingIfNeeded: value >> shift)) }
    }
    func string(_ value: String, key: Bool = false, number: Bool = false) throws {
        var count: UInt64 = 0
        // Measurement is real owned traversal and charged independently of writing.
        for _ in value.utf8 {
            try owner.work(); count = try owner.adding(count, 1)
            try owner.cap(count, number ? owner.limits.numberTokenBytes : key ? owner.limits.keyBytes : owner.limits.stringBytes)
        }
        try text(count, key: key, number: number)
        try integer(count)
        for byte in value.utf8 { try self.byte(byte) }
    }
    func value(_ value: JSON, parentDepth: UInt64) throws {
        try node()
        switch value {
        case .null: try byte(0)
        case .boolean(let value): try byte(value ? 2 : 1)
        case .number(let value):
            let text = try owner.json(.numberRender) { try value.numericText(style: .normalized, limits: $0) }
            try byte(3); try string(text, number: true)
        case .string(let value): try byte(4); try string(value)
        case .array(let array):
            let next = try depth(parentDepth); try children(UInt64(array.count))
            try byte(5); try integer(UInt64(array.count))
            for value in array { try self.value(value, parentDepth: next) }
        case .object(let object):
            let next = try depth(parentDepth); try children(UInt64(object.count))
            try byte(6); try integer(UInt64(object.count))
            for member in object { try string(member.key.string, key: true); try self.value(member.value, parentDepth: next) }
        }
    }
}
private final class SCCVReader: SCCVTraversal {
    let bytes: [UInt8]
    var index = 0
    init(owner: _SCCVCodec, bytes: [UInt8]) { self.bytes = bytes; super.init(owner: owner) }
    func byte() throws -> UInt8 {
        guard index < bytes.count else { throw owner.fail() }
        try owner.work(); defer { index += 1 }; return bytes[index]
    }
    func integer() throws -> UInt64 {
        var value: UInt64 = 0
        for _ in 0..<8 { value = (value << 8) | UInt64(try byte()) }
        return value
    }
    func string(key: Bool = false, number: Bool = false) throws -> String {
        let length = try integer()
        // Framing precedence: a lie about remaining input is malformed, before
        // target conversion, local cap admission or allocation from that length.
        guard length <= UInt64(bytes.count - index) else { throw owner.fail() }
        try text(length, key: key, number: number)
        guard let count = Int(exactly: length) else { throw owner.fail(.counterOverflow) }
        let start = index
        for _ in 0..<count { _ = try byte() }
        // Finite stdlib UTF8 conversion, pre-reserved overlap, checked on both
        // sides. This opaque conversion is bounded by the admitted field length.
        // sccv-owner-logical-v1: pre-debit two byte units for the opaque
        // stdlib UTF8 validation/copy, in addition to the charged wire scan.
        // This is a finite logical cost, not a measured stdlib operation report.
        for _ in 0..<2 {
            var remaining = count
            while remaining > 0 {
                let step = min(remaining, 1024); try owner.work(UInt64(step)); remaining -= step
            }
        }
        try owner.budget.checkCancellation()
        guard let text = String(validating: bytes[start..<index], as: UTF8.self) else { throw owner.fail() }
        try owner.budget.checkCancellation()
        return text
    }
    func value(parentDepth: UInt64) throws -> JSON {
        try node()
        switch try byte() {
        case 0: return .null
        case 1: return .boolean(false)
        case 2: return .boolean(true)
        case 3:
            let token = try string(number: true)
            let number = try owner.json(.numberParse) { try JSONNumber(parsing: token, limits: $0) }
            let normalized = try owner.json(.numberRender) { try number.numericText(style: .normalized, limits: $0) }
            // Exact bytes; Swift's canonical-equivalent String == is insufficient.
            var left = token.utf8.makeIterator(), right = normalized.utf8.makeIterator()
            while let byte = left.next() { try owner.work(); guard byte == right.next() else { throw owner.fail() } }
            guard right.next() == nil else { throw owner.fail() }
            return .number(number)
        case 4: return .string(try string())
        case 5:
            let next = try depth(parentDepth), count = try integer()
            guard count <= UInt64(bytes.count - index) else { throw owner.fail() }
            try children(count)
            guard let capacity = Int(exactly: count) else { throw owner.fail(.counterOverflow) }
            var array: [JSON] = []; array.reserveCapacity(capacity)
            for _ in 0..<capacity { array.append(try value(parentDepth: next)) }
            return .array(array)
        case 6:
            let next = try depth(parentDepth), count = try integer()
            // Each member needs an eight-byte key length plus a value tag.
            // Division avoids unchecked count*9 overflow on hostile U64 claims.
            guard count <= UInt64((bytes.count - index) / 9) else { throw owner.fail() }
            try children(count)
            guard let capacity = Int(exactly: count) else { throw owner.fail(.counterOverflow) }
            var members: [(String, JSON)] = []; members.reserveCapacity(capacity)
            for _ in 0..<capacity { let key = try string(key: true); members.append((key, try value(parentDepth: next))) }
            let object = try owner.json(.objectBuild) { options in
                try JSONObject.build(limits: options) { accumulator in
                    for (key, value) in members {
                        try owner.work()
                        // Exact key construction/index/duplicates and all child
                        // re-traversal occur inside this finite public call.
                        try accumulator.append(key, value: value)
                    }
                }
            }
            return .object(object)
        default: throw owner.fail()
        }
    }
}

/// One resident canonical-wire coordinate per value, not encoded row storage.
package struct _SCCVCoordinate {
    package let parent:Int?
    package let kind:UInt8
    package let start:Int
    package var end:Int
    package let count:UInt64
    package let key:Range<Int>?
    package let ordinal:UInt64
    package var after:Int
}
package final class _SCCVCoordinates {
    package let nodes:[_SCCVCoordinate]
    package let members:UInt64
    package let rowCount:UInt64
    package let wire:_SCCVBytes
    private let region:ContentBudgetLease
    fileprivate init(_ nodes:[_SCCVCoordinate],members:UInt64,rows:UInt64,wire:_SCCVBytes,region:ContentBudgetLease){self.nodes=nodes;self.members=members;rowCount=rows;self.wire=wire;self.region=region}
}
extension _SCCVCodec {
    /// Same framing primitives as decode. Caller has fully admitted this wire;
    /// this pass inspects lengths/tags only, never decimal meaning or JSON text.
    func coordinates(_ wire:_SCCVBytes,table:_SCCTOwner)throws->_SCCVCoordinates {
        try event(.entry);try table.cap(UInt64(wire.bytes.count),limits.wireBytes)
        let size=try table.add(try table.multiply(limits.nodes,256),try table.add(try table.multiply(limits.depth,128),65536))
        let region=try budget.reserve(.retainedBytes,amount:size)
        struct Frame {let node:Int;var remaining:UInt64;var ordinal:UInt64}
        var nodes:[_SCCVCoordinate]=[];nodes.reserveCapacity(Int(limits.nodes))
        var stack:[Frame]=[];stack.reserveCapacity(Int(limits.depth))
        let r=SCCVReader(owner:self,bytes:wire.bytes)
        for expected:UInt8 in [83,67,67,86,0,1] {guard try r.byte()==expected else {throw fail()}}
        func span(key:Bool=false,number:Bool=false)throws->Range<Int> {
            let length=try r.integer();guard length <= UInt64(r.bytes.count-r.index) else {throw fail()}
            try r.text(length,key:key,number:number);let start=r.index
            for _ in 0..<Int(length){_ = try r.byte()}
            return start..<r.index
        }
        var members:UInt64=0
        repeat {
            var parent:Int?,key:Range<Int>?,ordinal:UInt64=0
            if !stack.isEmpty {
                let last=stack.count-1;parent=stack[last].node;ordinal=stack[last].ordinal
                stack[last].remaining -= 1;stack[last].ordinal += 1
                if nodes[parent!].kind == 6 {key=try span(key:true);try table.cap(UInt64(key!.count),8182);members=try table.add(members,1)}
            }
            try r.node();let start=r.index,kind=try r.byte();var count:UInt64=0
            switch kind {
            case 0...2:break
            case 3:_ = try span(number:true)
            case 4:_ = try span()
            case 5,6:
                _ = try r.depth(UInt64(stack.count));count=try r.integer()
                guard count <= UInt64(r.bytes.count-r.index)/(kind == 6 ? 9:1) else {throw fail()}
                try r.children(count)
            default:throw fail()
            }
            let current=nodes.count
            nodes.append(.init(parent:parent,kind:kind,start:start,end:r.index,count:count,key:key,ordinal:ordinal,after:current+1))
            if count > 0 {stack.append(.init(node:current,remaining:count,ordinal:0))}
            while let frame=stack.last,frame.remaining == 0 {
                nodes[frame.node].end=r.index;nodes[frame.node].after=nodes.count;stack.removeLast();try work()
            }
        } while !stack.isEmpty
        guard r.index == wire.bytes.count,!nodes.isEmpty else {throw fail()}
        let rows=try table.add(try table.multiply(UInt64(nodes.count),2)-1,members)
        try table.cap(rows,table.limits.rows);try budget.checkCancellation()
        return .init(nodes,members:members,rows:rows,wire:wire,region:region)
    }
}
