import Testing
import JSON
@testable import ContentCollectionsCore
@testable import ContentCollectionsStorage

@Suite struct JSON19AccountingCandidateTests {
    @Test func JSON19_ACCOUNT_001_exactNullBoundaryAndNoPrecallRetry() throws {
        let frame = CC03.bytes("53434356000100")
        let region = try _SCCVCodec(budget:CC03.root()).regionBytes
        for (work,live,accepted) in [(UInt64(59),region+456,true),(58,region+456,false),(59,region+455,false)] {
            let root = try CC03.root([.workUnits:work,.numericWorkUnits:1,.retainedBytes:live])
            let codec = try _SCCVCodec(budget:root,compositionAccounting:.json19Candidate)
            var entries = 0
            codec._probe = { if case .jsonEntered(.admission) = $0 { entries += 1 } }
            if accepted {
                let decoded = try codec.decode(frame)
                #expect(decoded.value == .null && entries == 1)
                #expect(root.snapshot().spent[.workUnits] == 59)
                #expect(root.snapshot().spent[.numericWorkUnits] == 1)
                withExtendedLifetime(decoded) {}
            } else {
                _ = try CC03.failure(.limitExceeded) { _ = try codec.decode(frame) }
                #expect(entries == 0 && root.snapshot().pending[.workUnits,default:0] == 0)
                #expect(root.snapshot().spent[.numericWorkUnits,default:0] == 0)
                #expect(root.snapshot().live[.retainedBytes,default:0] == 0)
                let spent = root.snapshot().spent
                _ = try CC03.failure(.limitExceeded) { _ = try codec.decode(frame) }
                #expect(root.snapshot().spent == spent && entries == 0)
            }
        }
    }
    @Test func JSON19_ACCOUNT_002_childClampReachesSharedAncestor() throws {
        let root = try CC03.root(), child = try root.child([.workUnits:58,.numericWorkUnits:1])
        let codec = try _SCCVCodec(budget:child,compositionAccounting:.json19Candidate)
        var entered = false
        codec._probe = { if case .jsonEntered = $0 { entered = true } }
        _ = try CC03.failure(.limitExceeded) { _ = try codec.decode(CC03.bytes("53434356000100")) }
        #expect(!entered)
        #expect(child.snapshot().primary?.code == .limitExceeded && root.snapshot().primary?.code == .limitExceeded)
        #expect(root.snapshot().pending[.workUnits,default:0] == 0 && child.snapshot().pending[.workUnits,default:0] == 0)
        #expect(child.snapshot().spent[.numericWorkUnits,default:0] == 0)
    }
    @Test func JSON19_ACCOUNT_003_failedNativeCallConsumesFullEscrow() throws {
        let root = try CC03.root(), codec = try _SCCVCodec(budget:root,compositionAccounting:.json19Candidate)
        var entered = false
        codec._probe = { if case .jsonEntered(.admission) = $0 { entered = true } }
        _ = try CC03.failure(.sourceDataRejected) {
            let _: JSON = try codec.json(.admission) { _ in throw ContentFailure(code:.sourceDataRejected,phase:.decoding) }
        }
        #expect(entered && root.snapshot().spent[.workUnits,default:0] == 65536)
        #expect(root.snapshot().spent[.numericWorkUnits,default:0] == 4096)
        #expect(root.snapshot().pending[.workUnits,default:0] == 0 && root.snapshot().live[.retainedBytes,default:0] == 0)
        #expect(root.snapshot().primary?.code == .sourceDataRejected)
    }
    @Test func JSON19_ACCOUNT_004_cancellationAfterEntryPreservesCauseAndDebit() throws {
        let root = try CC03.root(), codec = try _SCCVCodec(budget:root,compositionAccounting:.json19Candidate)
        var reached = false
        codec._probe = { event in
            if case .jsonEntered(.admission) = event {
                reached = true
                _ = root.observe(.cancelled,phase:.decoding,signal:.sigterm)
            }
        }
        do { _ = try codec.decode(CC03.bytes("53434356000100")); Issue.record("cancelled call published a value") }
        catch let failure as ContentFailure { #expect(failure.code == .cancelled && failure.signal == .sigterm) }
        #expect(reached && root.snapshot().primary?.signal == .sigterm)
        #expect(root.snapshot().spent[.workUnits,default:0] >= 65536 && root.snapshot().spent[.numericWorkUnits,default:0] == 4096)
        #expect(root.snapshot().pending[.workUnits,default:0] == 0 && root.snapshot().live[.retainedBytes,default:0] == 0)
    }
}
