import Testing
import Foundation
import JSON
import Dispatch
import Synchronization
@testable import ContentCollectionsCore
@testable import ContentCollectionsStorage

enum CC03 {
    static func root(_ caps: [ContentBudgetMetric: UInt64] = [:], start: ContinuousClock.Instant = .now) throws -> _ContentBudgetLedger {
        var policy = ContentOperationalPolicy.defaults(for: .build).caps
        for (key, value) in caps { policy[key] = value }
        return _ContentBudgetLedger(policy: try .init(caps: policy, deadlineMilliseconds: 300000), phase: .materialization, start: start)
    }
    static func fixture(_ name: String) throws -> [String: Any] {
        let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("Fixtures/" + name)
        return try JSONSerialization.jsonObject(with: Data(contentsOf: url)) as! [String: Any]
    }
    static func bytes(_ text: String) -> [UInt8] {
        let text = Array(text.utf8)
        return stride(from: 0, to: text.count, by: 2).map { UInt8(String(decoding: text[$0..<$0+2], as: UTF8.self), radix: 16)! }
    }
    static func hex(_ bytes: [UInt8]) -> String { bytes.map { String(format: "%02x", $0) }.joined() }
    static func parsed(_ text: String) throws -> JSON { try JSONParser(options: .init(limits: .balanced)).parse(Array(text.utf8)) }
    static func emit(_ id: String, _ fields: [String: Any] = [:]) throws {
        var row = fields; row["assertion"] = id
        print("CC03 " + String(decoding: try JSONSerialization.data(withJSONObject: row, options: [.sortedKeys]), as: UTF8.self))
    }
    static func snapshot(_ root: _ContentBudgetLedger) -> [String: Any] {
        let s = root.snapshot()
        return ["accountingProfile":s.accountingProfile,"cancellationQuantum":s.cancellationQuantum,"workSpent":s.spent[.workUnits, default: 0],"numericSpent":s.spent[.numericWorkUnits, default: 0],
                "workPending":s.pending[.workUnits, default: 0],"numericPending":s.pending[.numericWorkUnits, default: 0],
                "live":s.live[.retainedBytes, default: 0],"peak":s.peaks[.retainedBytes, default: 0],
                "primary":s.primary?.code.rawValue as Any? ?? NSNull()]
    }
    static func failure(_ expected: ContentFailureCode, _ body: () throws -> Void) throws -> ContentFailure {
        do { try body(); Issue.record("operation unexpectedly succeeded"); throw ContentFailure(code: .upstreamFailure, phase: .verification) }
        catch let f as ContentFailure { #expect(f.code == expected); return f }
    }
    static func vectors() throws -> [(String, String, [UInt8], String)] {
        let historic = try fixture("S08-encoding-vectors.json")["vectors"] as! [[String: Any]]
        let extra = try fixture("supplemental-sccv-v1.json")["vectors"] as! [[String: Any]]
        return historic.map { ($0["id"] as! String,$0["input_json"] as! String,bytes($0["sccv_hex"] as! String),$0["blob_sha256"] as! String) }
            + extra.map { ($0["id"] as! String,$0["inputJSON"] as! String,bytes($0["expectedWireHex"] as! String),$0["expectedRawSHA256"] as! String) }
    }
}

@Suite struct CC03CodecTests {
    @Test func CC03_001_actualPublicFiniteAPIAnd49ValueBase() throws {
        let base = try CC03.fixture("sibling-call-allowances-v1.json")["JSONBaseLimits"] as! [String:NSNumber]
        #expect(base.count == 49); #expect(JSONResourceMetric.allCases.count == 49)
        for metric in JSONResourceMetric.allCases { #expect(JSONLimits.balanced[metric] == base[metric.rawValue]!.uint64Value) }
        let root = try CC03.root(), codec = try _SCCVCodec(budget: root)
        let decoded = try codec.decode(CC03.bytes("53434356000103000000000000000731653130303030"))
        #expect(try codec.encode(decoded.value).wire.bytes.count == 22)
        try CC03.emit("CC03_API_actual_public_routes",["routes":["JSONNumber.init(parsing:limits:)","JSONNumber.numericText(style:limits:)","JSONObject.build(limits:_:)","JSON.withComposition(limits:_:)/admitTrusted"],"baseLimits":base,"successReportSettlement":false])
    }
    @Test func CC03_002_allHistoricalAndSupplementalExactFramesAndRawHashes() throws {
        let vectors = try CC03.vectors(); #expect(vectors.count == 32)
        var frames: [String:[UInt8]] = [:]
        for (id, text, wire, hash) in vectors {
            let root = try CC03.root(), codec = try _SCCVCodec(budget: root)
            let input = try CC03.parsed(text)
            let encoded = try codec.encode(input)
            #expect(encoded.wire.bytes == wire); #expect(encoded.blob.id.description == "sha256:" + hash)
            let decoded = try codec.decode(wire), inverse = try codec.encode(decoded.value)
            #expect(inverse.wire.bytes == wire); #expect(inverse.blob.id == encoded.blob.id)
            #expect(root.snapshot().pending[.workUnits, default: 0] == 0)
            frames[id] = encoded.wire.bytes
            try CC03.emit("CC03_VECTOR_" + id,["wireHex":CC03.hex(encoded.wire.bytes),"rawBlobID":encoded.blob.id.description,"inverseHex":CC03.hex(inverse.wire.bytes),"snapshot":CC03.snapshot(root)])
        }
        #expect(frames["W-one"] == frames["W-one-spelling"])
        #expect(frames["W-object-ab"] != frames["W-object-ba"])
        #expect(frames["C09-string-composed"] != frames["C10-string-decomposed"])
        #expect(frames["C13-escaped-key"] == frames["C14-literal-key"])
        #expect(frames["C09-string-composed"] == frames["C15-escaped-string"])
    }
    @Test func CC03_003_allHostileInputsHavePreciseSafeRefusals() throws {
        let cases = try CC03.fixture("hostile-sccv-v1.json")["cases"] as! [[String: Any]]
        for row in cases {
            let root = try CC03.root(), codec = try _SCCVCodec(budget: root)
            let error = try CC03.failure(.artifactEncodingInvalid) { _ = try codec.decode(CC03.bytes(row["wireHex"] as! String)) }
            #expect(error.category == .integrity); #expect(error == root.snapshot().primary)
            #expect(root.snapshot().live[.retainedBytes, default: 0] == 0)
            let spent = root.snapshot().spent
            let repeated = try CC03.failure(.artifactEncodingInvalid) { _ = try codec.decode([0]) }
            #expect(repeated == error); #expect(root.snapshot().spent == spent)
            try CC03.emit("CC03_HOSTILE_" + (row["id"] as! String),["code":error.code.rawValue,"category":error.category.rawValue,"snapshot":CC03.snapshot(root)])
        }
    }
    @Test func CC03_004_exhaustiveStrictPrefixesNeverExposePartialValue() throws {
        var total = 0
        for (id, _, bytes, _) in try CC03.vectors() where bytes.count <= 512 {
            for count in 0..<bytes.count {
                let root = try CC03.root(), codec = try _SCCVCodec(budget: root)
                _ = try CC03.failure(.artifactEncodingInvalid) { _ = try codec.decode(Array(bytes.prefix(count))) }
                #expect(root.snapshot().live[.retainedBytes, default: 0] == 0); total += 1
                try CC03.emit("CC03_PREFIX_" + id + "_\(count)",["code":"artifactEncodingInvalid"])
            }
        }
        #expect(total > 500); try CC03.emit("CC03_PREFIX_TOTAL",["count":total])
    }
    @Test func CC03_005_localCapsExactOneOverAndZero() throws {
        let wire = CC03.bytes("5343435600010600000000000000010000000000000001610400000000000000026263")
        // One key byte + two string bytes, two nodes, one item, one container.
        let cases: [(String, WritableKeyPath<_SCCVLimits,UInt64>,UInt64)] = [
            ("wire",\.wireBytes,UInt64(wire.count)),("key",\.keyBytes,1),("string",\.stringBytes,2),
            ("text",\.textBytes,3),("nodes",\.nodes,2),("items",\.items,1),("depth",\.depth,1)]
        for (name, key, exact) in cases {
            var good = _SCCVLimits(); good[keyPath:key] = exact
            let root = try CC03.root(), codec = try _SCCVCodec(budget: root, limits: good)
            let value = try codec.decode(wire); #expect(try codec.encode(value.value).wire.bytes == wire)
            for value in Set([UInt64(0),exact-1]) {
                var tight = _SCCVLimits(); tight[keyPath:key] = value
                let other = try CC03.root()
                let code: ContentFailureCode = name == "depth" && value == 0 ? .invalidProfileConfiguration : .limitExceeded
                _ = try CC03.failure(code) { let codec = try _SCCVCodec(budget: other, limits: tight); _ = try codec.decode(wire) }
            }
            try CC03.emit("CC03_CAP_" + name,["exact":exact,"exactAccepted":true,"oneOverAndZeroRefused":true])
        }
        let nested = try CC03.parsed("[[null]]")
        var one = _SCCVLimits(); one.depth = 1
        _ = try CC03.failure(.limitExceeded) { _ = try _SCCVCodec(budget: CC03.root(), limits: one).encode(nested) }
        var two = one; two.depth = 2
        _ = try _SCCVCodec(budget: CC03.root(), limits: two).encode(nested)
        let scope = try CC03.root([.persistedJSONKeyBytes:0])
        _ = try CC03.failure(.limitExceeded) { _ = try _SCCVCodec(budget: scope).decode(wire) }
    }
    @Test func CC03_016_numericCapsAndStructuredOverflow() throws {
        let bytes = CC03.bytes("534343560001030000000000000003316533")
        var limits = _SCCVLimits(); limits.numberDigits = 1; limits.numberTokenBytes = 3; limits.absoluteExponent = 3
        let codec = try _SCCVCodec(budget: CC03.root(),limits:limits)
        #expect(try codec.encode(codec.decode(bytes).value).wire.bytes == bytes)
        for (name,key,cap) in [("digits",\_SCCVLimits.numberDigits,UInt64(0)),("token",\_SCCVLimits.numberTokenBytes,2),("exponent",\_SCCVLimits.absoluteExponent,2)] {
            var tight = limits; tight[keyPath:key] = cap
            let root = try CC03.root()
            let failure = try CC03.failure(.limitExceeded) { _ = try _SCCVCodec(budget:root,limits:tight).decode(bytes) }
            #expect(failure.category == .resource)
            try CC03.emit("CC03_NUMERIC_CAP_" + name,["code":failure.code.rawValue,"metric":failure.resource?.metric as Any? ?? NSNull(),"snapshot":CC03.snapshot(root)])
        }
        var overflow = _SCCVLimits(); overflow.wireBytes = UInt64(Int.max)-1
        let error = try CC03.failure(.counterOverflow) { _ = try _SCCVCodec(budget:CC03.root(),limits:overflow) }
        #expect(error.resource?.overflow == true); #expect(error.resource?.attemptedUsage == nil)
        overflow.wireBytes = UInt64(Int.max)/8
        let width = try CC03.failure(.limitExceeded) { _ = try _SCCVCodec(budget:CC03.root(),limits:overflow) }
        #expect(width.resource?.overflow == false); #expect(width.resource?.attemptedUsage != nil)
        try CC03.emit("CC03_STRUCTURED_REGION_LIMITS",["u64":"counterOverflow/overflow=true/attempted=null","target":"limitExceeded/overflow=false/known attempted"])
    }
    @Test func CC03_006_widthOverflowAndImpossibleClaimsDoNotAllocateFromWire() throws {
        for amount in [UInt64(Int.max), UInt64.max] {
            var limits = _SCCVLimits(); limits.wireBytes = amount
            _ = try CC03.failure(.invalidProfileConfiguration) { _ = try _SCCVCodec(budget: CC03.root(), limits: limits) }
        }
        var huge = _SCCVLimits(); huge.wireBytes = UInt64(Int.max)-1
        _ = try CC03.failure(.counterOverflow) { _ = try _SCCVCodec(budget: CC03.root(), limits: huge) }
        let root = try CC03.root(), codec = try _SCCVCodec(budget: root)
        _ = try CC03.failure(.counterOverflow) { _ = try codec.adding(UInt64.max, 1) }
        for suffix in ["04ffffffffffffffff","05ffffffffffffffff","06ffffffffffffffff"] {
            let root = try CC03.root()
            _ = try CC03.failure(.artifactEncodingInvalid) { _ = try _SCCVCodec(budget: root).decode(CC03.bytes("534343560001" + suffix)) }
            #expect(root.snapshot().peaks[.retainedBytes, default:0] < 5000000)
        }
        try CC03.emit("CC03_WIDTH_OVERFLOW",["impossibleWire":"malformed before claim-based capacity conversion","counterOverflow":true])
    }
}
