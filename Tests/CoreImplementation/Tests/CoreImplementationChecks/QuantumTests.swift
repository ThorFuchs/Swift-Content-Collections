import Testing
import JSON
@testable import ContentCollectionsCore

private func quantumRoot(_ quantum: UInt64) throws -> _ContentBudgetLedger {
    let defaults = ContentOperationalPolicy.defaults(for: .build)
    return _ContentBudgetLedger(policy: try .init(caps: defaults.caps, deadlineMilliseconds: 300000,
                                                 cancellationQuantum: quantum), phase: .decoding)
}
@Suite struct CoreQuantumContracts {
    @Test func M0_CORE_009_effectiveQuantumIsMinimumAndObservable() throws {
        let root = try quantumRoot(13), child = try root.child([:], cancellationQuantum: 5)
        let leaf = try child.child([:], cancellationQuantum: 1024)
        #expect(root.snapshot().cancellationQuantum == 13)
        #expect(child.snapshot().cancellationQuantum == 5); #expect(leaf.snapshot().cancellationQuantum == 5)
        #expect(try leaf.child([:], cancellationQuantum: 1).snapshot().cancellationQuantum == 1)
        for invalid in [UInt64(0),1025] {
            let fresh = try quantumRoot(1)
            #expect(throws: ContentFailure.self) { try fresh.child([:], cancellationQuantum: invalid) }
            #expect(fresh.snapshot().primary?.code == .invalidOperationalPolicy)
            #expect(fresh.snapshot().spent.isEmpty); #expect(fresh.snapshot().live.isEmpty)
        }
    }
    @Test func M0_CORE_010_actualParserUsesTightenedOptionsAndReport() throws {
        for quantum: UInt64 in [1,17,1024] {
            let root = try quantumRoot(quantum)
            let allowance = try root.beginAllowance([.workUnits:10000,.numericWorkUnits:4096])
            var requested = JSONLimits.balanced; requested[.retainedBytes] = 65536
            let result = try allowance.parseJSON(Array("12345678901234567890".utf8),limits:requested)
            let actual = try #require(allowance._lastParseLimits)
            #expect(actual[.cancellationQuantum] == quantum)
            let independent = try JSONParser(options:.init(limits:actual)).parseWithReport(Array("12345678901234567890".utf8))
            #expect(result.value == independent.result)
            #expect(root.snapshot().spent[.workUnits] == independent.statistics[.workUnits])
            #expect(root.snapshot().spent[.numericWorkUnits] == independent.statistics[.numericWorkUnits])
            #expect(root.snapshot().pending[.workUnits] == 0)
            result.retention.release()
        }
        let root = try quantumRoot(17), allowance = try root.beginAllowance([.workUnits:10000,.numericWorkUnits:4096])
        var requested = JSONLimits.balanced; requested[.retainedBytes]=65536; requested[.cancellationQuantum]=3
        let value = try allowance.parseJSON(Array("null".utf8),limits:requested)
        #expect(allowance._lastParseLimits?[.cancellationQuantum] == 3)
        value.retention.release()
    }
    @Test func M0_CORE_011_tightenedFailedCallStillConsumesFullEscrow() throws {
        let root = try quantumRoot(1), allowance = try root.beginAllowance([.workUnits:1000,.numericWorkUnits:1000])
        var requested = JSONLimits.balanced; requested[.retainedBytes]=65536; requested[.workUnits]=0
        #expect(throws: ContentFailure.self) { try allowance.parseJSON(Array("null".utf8),limits:requested) }
        #expect(allowance._lastParseLimits?[.cancellationQuantum] == 1)
        #expect(root.snapshot().primary?.code == .limitExceeded)
        #expect(root.snapshot().spent[.workUnits] == 1000)
        #expect(root.snapshot().pending[.workUnits] == 0); #expect(root.snapshot().live[.retainedBytes] == 0)
    }
    @Test func M0_CORE_012_actualSiblingCancellationUsesTightQuantum() async throws {
        let result = try await Task { () throws -> Bool in
            let root = try quantumRoot(1), allowance = try root.beginAllowance([.workUnits:1000,.numericWorkUnits:1000])
            var limits=JSONLimits.balanced; limits[.retainedBytes]=65536
            #expect(throws: ContentFailure.self) { try allowance._challengeParse(Array("null".utf8),limits:limits,challenge:.cancelAtSiblingBoundary) }
            #expect(allowance._lastParseLimits?[.cancellationQuantum] == 1)
            #expect(root.snapshot().primary?.code == .cancelled)
            #expect(root.snapshot().spent[.workUnits] == 1000)
            #expect(root.snapshot().pending[.workUnits] == 0); #expect(root.snapshot().live[.retainedBytes] == 0)
            return true
        }.value
        #expect(result)
    }
    @Test func M0_CORE_013_cleanupKeepsHostAndDescendantTightening() throws {
        let root = try quantumRoot(13), child = try root.child([:],cancellationQuantum:3)
        let cleanup = try child.beginCleanup()
        #expect(cleanup.snapshot().cancellationQuantum == 3)
        #expect(cleanup.finish(.completed,pendingNative:false) == .completed)
        #expect(root.snapshot().primary == nil)
    }
}
