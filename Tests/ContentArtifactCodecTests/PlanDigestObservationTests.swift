import Foundation
import Testing
import JSON
@testable import ContentCollectionsCore
@testable import ContentCollectionsStorage

private enum PlanDigestFixture {
    static func ledger(_ caps: [ContentBudgetMetric: UInt64] = [:]) throws -> _ContentBudgetLedger {
        var values = ContentOperationalPolicy.defaults(for:.build).caps
        for (metric, value) in caps { values[metric] = value }
        return .init(policy:try .init(caps:values,deadlineMilliseconds:300000,cancellationQuantum:7),phase:.admission)
    }
    static func hex(_ bytes: [UInt8]) -> String { bytes.map { String(format:"%02x",$0) }.joined() }
    static func bytes(_ hex: String) throws -> [UInt8] {
        guard hex.utf8.count.isMultiple(of:2) else { throw ContentFailure(code:.artifactEncodingInvalid,phase:.verification) }
        var result:[UInt8] = []; var cursor = hex.startIndex
        while cursor < hex.endIndex {
            let end = hex.index(cursor,offsetBy:2)
            guard let value = UInt8(hex[cursor..<end],radix:16) else { throw ContentFailure(code:.artifactEncodingInvalid,phase:.verification) }
            result.append(value); cursor = end
        }
        return result
    }
    static func vectors() throws -> [[String:Any]] {
        var dir = URL(fileURLWithPath:#filePath).deletingLastPathComponent()
        for _ in 0..<12 {
            let file = dir.appendingPathComponent("Documentation/Specification/S13/fixtures/canonical-order-vectors.json")
            if FileManager.default.fileExists(atPath:file.path) {
                let value = try JSONSerialization.jsonObject(with:Data(contentsOf:file)) as? [String:Any]
                return try #require(value?["vectors"] as? [[String:Any]])
            }
            dir.deleteLastPathComponent()
        }
        throw ContentFailure(code:.dependencyUnavailable,phase:.verification)
    }
}

@Suite struct PlanDigestObservationTests {
    @Test func PLAN_DIGEST_001_originalS13OrderedVectorsUseActualOwners() throws {
        let vectors = try PlanDigestFixture.vectors(); #expect(vectors.count == 2)
        for vector in vectors {
            let frame = try PlanDigestFixture.bytes(try #require(vector["SCCVHex"] as? String))
            let expected = try #require(vector["hash"] as? String)
            let budget = try PlanDigestFixture.ledger(), codec = try _SCCVCodec(budget:budget)
            let decoded = try codec.decode(frame), encoded = try codec.encode(decoded.value)
            #expect(encoded.wire.bytes == frame)
            let observed = try _SCCKOwner(budget:budget).planDigestObservation(encoded.wire.bytes)
            #expect("r1-" + PlanDigestFixture.hex(observed.bytes) == expected)
        }
    }
    @Test func PLAN_DIGEST_002_inclusiveLocalCapAndSharedAncestor() throws {
        let b = try PlanDigestFixture.ledger(); var limits = _SCCKLimits(); limits.totalBytes = 1
        let owner = try _SCCKOwner(budget:b,limits:limits)
        #expect(try owner.planDigestObservation([]).bytes.count == 32)
        #expect(try owner.planDigestObservation([1]).bytes.count == 32)
        let exceeded = try PlanDigestFixture.ledger(), denied = try _SCCKOwner(budget:exceeded,limits:limits)
        do { _ = try denied.planDigestObservation([1,2]); Issue.record("local cap exceeded") }
        catch let failure as ContentFailure { #expect(failure.code == .limitExceeded) }
        let parent = try PlanDigestFixture.ledger([.retainedBytes:8192]), child = try parent.child([:])
        do { _ = try _SCCKOwner(budget:child).planDigestObservation([]); Issue.record("ancestor cap bypassed") }
        catch let failure as ContentFailure { #expect(failure.code == .limitExceeded) }
        #expect(parent.snapshot().primary?.code == .limitExceeded)
    }
    @Test func PLAN_DIGEST_003_observationRetainsLeaseAfterClose() throws {
        let budget = try PlanDigestFixture.ledger()
        var observation: _SCCPlanDigestObservation? = try _SCCKOwner(budget:budget).planDigestObservation([1,2,3])
        let live = budget.snapshot().live[.retainedBytes,default:0]; #expect(live > 0)
        budget.close(); #expect(observation?.bytes.count == 32 && budget.snapshot().live[.retainedBytes,default:0] == live)
        observation = nil; #expect(budget.snapshot().live[.retainedBytes,default:0] == 0)
    }
    @Test func PLAN_SECTION_001_exactThreePartDomainAndClosedProfiles() throws {
        let vectors = try PlanDigestFixture.vectors()
        let input = try PlanDigestFixture.bytes(try #require(vectors[0]["SCCVHex"] as? String))
        let owner = try _SCCKOwner(budget:PlanDigestFixture.ledger())
        #expect(PlanDigestFixture.hex(try owner.planSectionDigestObservation(.resources,bytes:input).bytes) == "dd8f5018d727948f09e925c91154d48bafba8010dd2ebc084ffb47e71039a271")
        #expect(PlanDigestFixture.hex(try owner.planSectionDigestObservation(.sources,bytes:input).bytes) == "37096b74942e89b0914204e122600859bc08063d0c3ba8205ed9fab610463595")
        #expect(PlanDigestFixture.hex(try owner.planSectionDigestObservation(.resources,bytes:[]).bytes) == "75cfb17140d4e26b6d618fcc437573178e15fe141c096edd089f1ff3d4542ff0")
        #expect(_SCCPlanSection.allCases.map(\.rawValue) == ["resources","decoders","sources","targets","stages","semantics","views","publications","exposures","policies","registrations"])
        #expect(_SCCPlanSection.registrations.payloadProfile == "plan-registrations-v1")
    }
    @Test func PLAN_SECTION_002_inclusiveCapAndRetainedOwnership() throws {
        let budget = try PlanDigestFixture.ledger(); var limits = _SCCKLimits(); limits.totalBytes = 1
        let owner = try _SCCKOwner(budget:budget,limits:limits)
        var result: _SCCPlanSectionDigestObservation? = try owner.planSectionDigestObservation(.resources,bytes:[0])
        #expect(result?.bytes.count == 32 && budget.snapshot().live[.retainedBytes] == 128)
        budget.close(); #expect(result?.bytes.count == 32 && budget.snapshot().live[.retainedBytes] == 128)
        result = nil; #expect(budget.snapshot().live[.retainedBytes,default:0] == 0)
        let denied = try PlanDigestFixture.ledger(), limited = try _SCCKOwner(budget:denied,limits:limits)
        do { _ = try limited.planSectionDigestObservation(.resources,bytes:[0,1]); Issue.record("section payload exceeded cap") }
        catch let failure as ContentFailure { #expect(failure.code == .limitExceeded) }
        #expect(denied.snapshot().live[.retainedBytes,default:0] == 0)
        var zeroLimits = _SCCKLimits(); zeroLimits.totalBytes = 0
        let zero = try _SCCKOwner(budget:PlanDigestFixture.ledger(),limits:zeroLimits)
        #expect(try zero.planSectionDigestObservation(.resources,bytes:[]).bytes.count == 32)
        let parent = try PlanDigestFixture.ledger([.retainedBytes:8192]), child = try parent.child([:])
        do { _ = try _SCCKOwner(budget:child).planSectionDigestObservation(.resources,bytes:[]); Issue.record("ancestor cap bypassed") }
        catch let failure as ContentFailure { #expect(failure.code == .limitExceeded) }
        #expect(parent.snapshot().primary?.code == .limitExceeded)
    }
    #if DEBUG
    @Test func PLAN_SECTION_003_cancellationAfterAdmissionConsumesEscrow() throws {
        let budget = try PlanDigestFixture.ledger(), owner = try _SCCKOwner(budget:budget)
        var pending: UInt64 = 0, spent: UInt64 = 0
        owner._probe = { event in
            if event == .nodeAdmitted {
                let snapshot = budget.snapshot(); pending = snapshot.pending[.workUnits,default:0]
                spent = snapshot.spent[.workUnits,default:0]
                _ = budget.observe(.cancelled,phase:.admission,signal:.sigterm)
            }
        }
        do { _ = try owner.planSectionDigestObservation(.resources,bytes:[1,2,3]); Issue.record("cancelled section hash escaped") }
        catch let failure as ContentFailure { #expect(failure.code == .cancelled && failure.signal == .sigterm) }
        let final = budget.snapshot()
        #expect(pending > 0 && final.pending[.workUnits,default:0] == 0 && final.spent[.workUnits,default:0] >= spent + pending)
        #expect(final.live[.retainedBytes,default:0] == 0)
    }
    @Test func PLAN_DIGEST_004_cancelAfterCryptoAdmissionFullyDebits() throws {
        let budget = try PlanDigestFixture.ledger(), owner = try _SCCKOwner(budget:budget)
        var pending:UInt64 = 0, before:UInt64 = 0
        owner._probe = { event in
            if event == .nodeAdmitted {
                let snapshot = budget.snapshot(); pending = snapshot.pending[.workUnits,default:0]; before = snapshot.spent[.workUnits,default:0]
                _ = budget.observe(.cancelled,phase:.admission,signal:.sigterm)
            }
        }
        do { _ = try owner.planDigestObservation([1,2,3]); Issue.record("cancelled digest escaped") }
        catch let failure as ContentFailure { #expect(failure.code == .cancelled && failure.signal == .sigterm) }
        let final = budget.snapshot(); #expect(pending > 0)
        #expect(final.pending[.workUnits,default:0] == 0 && final.spent[.workUnits,default:0] >= before + pending)
        #expect(final.live[.retainedBytes,default:0] == 0)
    }
    #endif
}
