import Testing
@testable import ContentCollectionsCore

private func topologyRoot(_ caps: [ContentBudgetMetric: UInt64] = [:]) throws -> _ContentBudgetLedger {
    var values = ContentOperationalPolicy.defaults(for: .build).caps
    for (metric, value) in caps { values[metric] = value }
    return _ContentBudgetLedger(policy: try .init(caps: values, deadlineMilliseconds: 300000), phase: .reading)
}
private func topologyFailure(_ body: () throws -> Void) -> ContentFailure? {
    do { try body(); Issue.record("expected refusal"); return nil }
    catch let failure as ContentFailure { return failure }
    catch { Issue.record("unexpected failure type"); return nil }
}

@Suite struct CoreTopologyContracts {
    @Test func M0_CORE_001_zeroScopeAdmissionIsAtomicForEachDimension() throws {
        for metric in [ContentBudgetMetric.workUnits, .operations, .retainedBytes] {
            let root = try topologyRoot([metric: 0])
            let failure = topologyFailure { _ = try root.child([:]) }
            #expect(failure?.code == .limitExceeded)
            #expect(failure?.resource?.metric == metric.rawValue)
            let state = root.snapshot()
            #expect(state.spent.isEmpty); #expect(state.pending.isEmpty); #expect(state.live.isEmpty)
            #expect(state.accountingProfile == "scc-budget-ledger-v2")
        }
    }
    @Test func M0_CORE_002_exactNodeAndChildCapAreInclusive() throws {
        let root = try topologyRoot([.workUnits: 1, .operations: 1, .retainedBytes: 8192])
        var child: _ContentBudgetLedger? = try root.child([.retainedBytes: 8192])
        #expect(root.snapshot().spent[.workUnits] == 1); #expect(root.snapshot().spent[.operations] == 1)
        #expect(root.snapshot().live[.retainedBytes] == 8192)
        #expect(child!.snapshot().live[.retainedBytes] == 8192)
        #expect(child!.snapshot().spent.isEmpty)
        #expect(topologyFailure { _ = try root.child([:]) }?.code == .limitExceeded)
        #expect(root.snapshot().spent[.workUnits] == 1); #expect(root.snapshot().live[.retainedBytes] == 8192)
        child = nil
        #expect(root.snapshot().live[.retainedBytes] == 0); #expect(root.snapshot().peaks[.retainedBytes] == 8192)
        let local = try topologyRoot()
        #expect(topologyFailure { _ = try local.child([.retainedBytes: 8191]) }?.resource?.limit == 8191)
        #expect(local.snapshot().spent.isEmpty); #expect(local.snapshot().live.isEmpty)
    }
    @Test func M0_CORE_003_overflowAndPendingCannotPartiallyAdmitNode() throws {
        let root = try topologyRoot([.workUnits: UInt64.max - 1]), child = try root.child([:])
        try root.charge(.workUnits, amount: UInt64.max - 2)
        let before = root.snapshot(), below = child.snapshot()
        let failure = topologyFailure { _ = try child.child([:]) }
        #expect(failure?.code == .counterOverflow); #expect(failure?.resource?.overflow == true)
        #expect(failure?.resource?.attemptedUsage == nil)
        #expect(root.snapshot().spent == before.spent); #expect(root.snapshot().live == before.live)
        #expect(child.snapshot().spent == below.spent); #expect(child.snapshot().live == below.live)
        let pending = try topologyRoot([.workUnits: 10])
        let allowance = try pending.beginAllowance([.workUnits: 10])
        #expect(topologyFailure { _ = try pending.child([:]) }?.code == .limitExceeded)
        #expect(pending.snapshot().spent.isEmpty); #expect(pending.snapshot().live.isEmpty)
        #expect(pending.snapshot().pending[.workUnits] == 10)
        allowance.close()
        #expect(pending.snapshot().spent[.workUnits] == 10)
    }
    @Test func M0_CORE_004_depth128AndIterativeAccountingAreFinite() throws {
        let root = try topologyRoot()
        var tip: _ContentBudgetLedger? = root
        for _ in 1..<128 { tip = try tip!.child([:]) }
        #expect(root.snapshot().spent[.operations] == 127)
        #expect(root.snapshot().spent[.workUnits] == 8128)
        #expect(root.snapshot().live[.retainedBytes] == 1040384)
        let before = root.snapshot()
        let failure = topologyFailure { _ = try tip!.child([:]) }
        #expect(failure?.code == .limitExceeded); #expect(failure?.resource == nil)
        #expect(root.snapshot().spent == before.spent); #expect(root.snapshot().live == before.live)
        tip = nil
        #expect(root.snapshot().live[.retainedBytes] == 0)
        #expect(root.snapshot().spent[.workUnits] == 8128)
    }
    @Test func M0_CORE_005_concurrentNodesShareOneLiveAdmission() async throws {
        let root = try topologyRoot([.retainedBytes: 32768])
        var nodes = await withTaskGroup(of: _ContentBudgetLedger?.self, returning: [_ContentBudgetLedger].self) { group in
            for _ in 0..<8 { group.addTask { try? root.child([:]) } }
            var result: [_ContentBudgetLedger] = []
            for await value in group { if let value { result.append(value) } }
            return result
        }
        // Admission precedes allocation. A concurrent terminal cause may revoke
        // an already-admitted node before handoff; it must then release metadata.
        #expect(root.snapshot().spent[.operations] == 4)
        #expect(root.snapshot().spent[.workUnits] == 4)
        #expect(nodes.count <= 4)
        #expect(root.snapshot().live[.retainedBytes] == UInt64(nodes.count) * 8192)
        #expect(root.snapshot().peaks[.retainedBytes] == 32768)
        #expect(root.snapshot().primary?.code == .limitExceeded)
        nodes.removeAll()
        #expect(root.snapshot().live[.retainedBytes] == 0)
    }
    @Test func M0_CORE_006_nodeLeaseFollowsActualAncestryAfterClose() throws {
        let root = try topologyRoot()
        var retention: ContentBudgetLease?
        do {
            let child = try root.child([:]), leaf = try child.child([:])
            retention = try leaf.reserve(.retainedBytes, amount: 13)
            child.close(); leaf.close()
        }
        root.close()
        #expect(root.snapshot().live[.retainedBytes] == 16397)
        retention!.release(); retention!.release()
        // A released handle still holds the control ancestry until it dies.
        #expect(root.snapshot().live[.retainedBytes] == 16384)
        retention = nil
        #expect(root.snapshot().live[.retainedBytes] == 0)
        #expect(root.snapshot().spent[.workUnits] == 3)
        #expect(root.snapshot().spent[.operations] == 2)
    }
    @Test func M0_CORE_007_scopeChurnNeverRefundsConsumption() throws {
        let root = try topologyRoot([.workUnits: 100, .operations: 100, .retainedBytes: 8192])
        func once() throws {
            let child = try root.child([:]); child.close(); withExtendedLifetime(child) {}
        }
        for _ in 0..<100 { try once() }
        #expect(root.snapshot().live[.retainedBytes] == 0)
        #expect(root.snapshot().peaks[.retainedBytes] == 8192)
        #expect(root.snapshot().spent[.operations] == 100); #expect(root.snapshot().spent[.workUnits] == 100)
        #expect(topologyFailure { try once() }?.code == .limitExceeded)
        #expect(root.snapshot().spent[.workUnits] == 100)
    }
    @Test func M0_CORE_008_closedAncestorAndFirstCauseDoNotIssueReplacement() throws {
        let root = try topologyRoot(), child = try root.child([:])
        root.close()
        let before = root.snapshot()
        let first = topologyFailure { _ = try child.child([:]) }
        #expect(first?.code == .readScopeClosed); #expect(first?.sequence == 1)
        #expect(topologyFailure { _ = try root.child([:]) } == first)
        #expect(root.snapshot().spent == before.spent); #expect(root.snapshot().live == before.live)
    }
    @Test func M0_CORE_014_admittedNodeRevocationBeforeHandoffReleasesMetadata() throws {
        for close in [false,true] {
            let root = try topologyRoot()
            var reached = false
            let failure = topologyFailure {
                _ = try root._challengeChildBeforePublication {
                    reached = true
                    #expect(root.snapshot().live[.retainedBytes] == 8192)
                    if close { root.close() } else { root.observe(.sourceDataRejected) }
                }
            }
            #expect(reached)
            #expect(failure?.code == (close ? .readScopeClosed : .sourceDataRejected))
            #expect(failure?.sequence == 1)
            #expect(root.snapshot().live[.retainedBytes] == 0)
            #expect(root.snapshot().spent[.workUnits] == 1)
            #expect(root.snapshot().spent[.operations] == 1)
            #expect(root.snapshot().secondary.isEmpty)
        }
    }

}
