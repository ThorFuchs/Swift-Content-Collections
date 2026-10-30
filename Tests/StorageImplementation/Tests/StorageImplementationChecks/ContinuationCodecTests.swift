import Foundation
import Testing
import JSON
@testable import ContentCollectionsCore
@testable import ContentCollectionsStorage

private enum ContinuationFixture {
    static func ledger(_ caps: [ContentBudgetMetric: UInt64] = [:]) throws -> _ContentBudgetLedger {
        var c = ContentOperationalPolicy.defaults(for: .build).caps
        for (k,v) in caps { c[k] = v }
        return .init(policy: try .init(caps:c,deadlineMilliseconds:300000,cancellationQuantum:7),phase:.reading)
    }
    static func binding(_ selection: ContentPageContinuation.Selection = .records(.init(exact:"c")), gen: UInt8 = 2, scope: JSONKey = "s") throws -> _ContentPageBinding {
        try .init(storeID:.init(verifiedBytes:Array(repeating:1,count:16)), generationID:.init(verifiedBytes:Array(repeating:gen,count:16)),
                  scopeID:.init(exact:scope), selection:selection, definitionRevision:.init(verifiedBytes:Array(repeating:3,count:32)),
                  orderRevision:.init(verifiedBytes:Array(repeating:4,count:32)), readProfileRevision:.init(verifiedBytes:Array(repeating:5,count:32)))
    }
    static func failure(_ code: ContentFailureCode, _ body: () throws -> Void) {
        do { try body(); Issue.record("expected refusal") } catch let f as ContentFailure { #expect(f.code == code) }
        catch { Issue.record("unexpected failure") }
    }
    static func hex(_ bytes: [UInt8]) -> String { bytes.map { String(format:"%02x",$0) }.joined() }
    static let vector = "5343434300010101010101010101010101010101010102020202020202020202020202020202000000000000000173010000000000000001630303030303030303030303030303030303030303030303030303030303030303040404040404040404040404040404040404040404040404040404040404040400000000000000070505050505050505050505050505050505050505050505050505050505050505e7900eae95b83251a025799ac36db1ab11108aa6974146ccd22c2bcd84a93d48"
}
@Suite struct ContinuationCodecContracts {
    @Test func SCCC_001_exactIndependentVectorAndRoundTrip() throws {
        let b = try ContinuationFixture.ledger(), binding = try ContinuationFixture.binding(), codec = try _SCCContinuationCodec(budget:b)
        let encoded = try codec.encode(binding:binding,nextPosition:7,population:8)
        #expect(ContinuationFixture.hex(encoded.bytes) == ContinuationFixture.vector)
        let decoded = try codec.decode(encoded.bytes,expected:binding,population:8)
        #expect(decoded.nextPosition == 7 && decoded.bytes == encoded.bytes)
    }
    @Test func SCCC_002_catalogViewAndExactUnicodeBinding() throws {
        for selection: ContentPageContinuation.Selection in [.catalog,.view(.init(exact:"é")),.records(.init(exact:"e\u{301}"))] {
            let b = try ContinuationFixture.ledger(), binding = try ContinuationFixture.binding(selection), codec = try _SCCContinuationCodec(budget:b)
            let token = try codec.encode(binding:binding,nextPosition:0,population:1)
            #expect(try codec.decode(token.bytes,expected:binding,population:1).nextPosition == 0)
        }
        let a = try ContinuationFixture.binding(.records(.init(exact:"é"))), b = try ContinuationFixture.binding(.records(.init(exact:"e\u{301}")))
        let root = try ContinuationFixture.ledger(), token = try _SCCContinuationCodec(budget:root).encode(binding:a,nextPosition:0,population:1)
        let receiver = try ContinuationFixture.ledger()
        ContinuationFixture.failure(.continuationInvalid) { _ = try _SCCContinuationCodec(budget:receiver).decode(token.bytes,expected:b,population:1) }
    }
    @Test func SCCC_003_allTruncationsTamperAndForeignGenerationFail() throws {
        let source = try ContinuationFixture.ledger(), expected = try ContinuationFixture.binding()
        let token = try _SCCContinuationCodec(budget:source).encode(binding:expected,nextPosition:7,population:8)
        for end in 0..<token.bytes.count {
            let b = try ContinuationFixture.ledger()
            ContinuationFixture.failure(.continuationInvalid) { _ = try _SCCContinuationCodec(budget:b).decode(Array(token.bytes.prefix(end)),expected:expected,population:8) }
        }
        for offset in token.bytes.indices {
            var bytes = token.bytes; bytes[offset] ^= 1
            let b = try ContinuationFixture.ledger()
            ContinuationFixture.failure((22..<38).contains(offset) ? .generationMismatch : .continuationInvalid) { _ = try _SCCContinuationCodec(budget:b).decode(bytes,expected:expected,population:8) }
        }
        let extra = try ContinuationFixture.ledger()
        ContinuationFixture.failure(.continuationInvalid) { _ = try _SCCContinuationCodec(budget:extra).decode(token.bytes + [0],expected:expected,population:8) }
        let b = try ContinuationFixture.ledger()
        ContinuationFixture.failure(.generationMismatch) { _ = try _SCCContinuationCodec(budget:b).decode(token.bytes,expected:ContinuationFixture.binding(gen:9),population:8) }
    }
    @Test func SCCC_004_positionLimitsCancelAndRetainedToken() throws {
        let binding = try ContinuationFixture.binding(), b = try ContinuationFixture.ledger()
        var t: ContentPageContinuation? = try _SCCContinuationCodec(budget:b).encode(binding:binding,nextPosition:7,population:8)
        var alias = t; let live = b.snapshot().live[.retainedBytes,default:0]
        #expect(live > 0); b.close(); t = nil
        #expect(alias?.nextPosition == 7 && b.snapshot().live[.retainedBytes,default:0] == live)
        alias = nil; #expect(b.snapshot().live[.retainedBytes,default:0] == 0)
        let zero = try ContinuationFixture.ledger([.retainedBytes:0])
        ContinuationFixture.failure(.limitExceeded) { _ = try _SCCContinuationCodec(budget:zero).encode(binding:binding,nextPosition:0,population:1) }
        let end = try ContinuationFixture.ledger()
        ContinuationFixture.failure(.continuationInvalid) { _ = try _SCCContinuationCodec(budget:end).encode(binding:binding,nextPosition:1,population:1) }
        let cancel = try ContinuationFixture.ledger(); _ = cancel.observe(.cancelled,phase:.reading,signal:.sigterm)
        ContinuationFixture.failure(.cancelled) { _ = try _SCCContinuationCodec(budget:cancel).encode(binding:binding,nextPosition:0,population:1) }
        #expect(cancel.snapshot().primary?.signal == .sigterm)
    }
    @Test func SCCC_006_checksumIsNotPositionAuthority() throws {
        let binding = try ContinuationFixture.binding(), b = try ContinuationFixture.ledger()
        let codec = try _SCCContinuationCodec(budget:b)
        let first = try codec.encode(binding:binding,nextPosition:1,population:8)
        let second = try codec.encode(binding:binding,nextPosition:6,population:8)
        #expect(first.bytes != second.bytes)
        #expect(try codec.decode(second.bytes,expected:binding,population:8).nextPosition == 6)
        // Both positions are byte-valid; only a real authorized scope can decide
        // whether this binding and population are available to a caller.
    }
    #if DEBUG
    @Test func SCCC_005_cancelAfterCryptoAdmissionConsumesEscrow() throws {
        let b = try ContinuationFixture.ledger(), codec = try _SCCContinuationCodec(budget:b)
        var pending: UInt64 = 0
        codec._installProbe { event in
            if event == .nodeAdmitted {
                pending = b.snapshot().pending[.workUnits,default:0]
                _ = b.observe(.cancelled,phase:.reading,signal:.sigterm)
            }
        }
        ContinuationFixture.failure(.cancelled) { _ = try codec.encode(binding:ContinuationFixture.binding(),nextPosition:0,population:1) }
        #expect(pending > 0 && b.snapshot().pending[.workUnits,default:0] == 0)
        #expect(b.snapshot().spent[.workUnits,default:0] >= pending)
        #expect(b.snapshot().live[.retainedBytes,default:0] == 0)
        #expect(b.snapshot().primary?.signal == .sigterm)
    }
    #endif
}
