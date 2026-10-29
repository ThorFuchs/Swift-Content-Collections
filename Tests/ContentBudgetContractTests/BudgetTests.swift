import Testing
import JSON
@testable import ContentCollectionsCore

private func ledger(_ caps: [ContentBudgetMetric: UInt64] = [:], start: ContinuousClock.Instant = .now) throws -> _ContentBudgetLedger {
    var policy = ContentOperationalPolicy.defaults(for: .build).caps
    for (metric, value) in caps { policy[metric] = value }
    return _ContentBudgetLedger(policy: try .init(caps: policy, deadlineMilliseconds: 300_000), phase: .materialization, start: start)
}
private func expectCode(_ code: ContentFailureCode, _ body: () throws -> Void) {
    do { try body(); Issue.record("expected \(code)") }
    catch let failure as ContentFailure { #expect(failure.code == code) }
    catch { Issue.record("unexpected error type") }
}
@Suite struct CoreBudgetTests {
    @Test func BUD_001_zeroDeniesConsumptionAndReservation() throws {
        let a = try ledger([.workUnits: 0]), b = try ledger([.retainedBytes: 0])
        expectCode(.limitExceeded) { try a.charge(.workUnits, amount: 1) }
        expectCode(.limitExceeded) { _ = try b.reserve(.retainedBytes, amount: 1) }
        #expect(a.snapshot().spent.isEmpty); #expect(b.snapshot().live.isEmpty)
    }
    @Test func BUD_002_exactCapAndOverflowAreAtomic() throws {
        let a = try ledger([.workUnits: 7]); try a.charge(.workUnits, amount: 7)
        expectCode(.limitExceeded) { try a.charge(.workUnits, amount: 1) }
        #expect(a.snapshot().spent[.workUnits] == 7)
        let b = try ledger([.workUnits: UInt64.max - 1]); try b.charge(.workUnits, amount: UInt64.max - 1)
        expectCode(.counterOverflow) { try b.charge(.workUnits, amount: 2) }
        #expect(b.snapshot().spent[.workUnits] == UInt64.max - 1)
        #expect(b.snapshot().primary?.resource?.overflow == true); #expect(b.snapshot().primary?.resource?.attemptedUsage == nil)
    }
    @Test func BUD_003_childFailureLatchesSharedOperation() throws {
        let root = try ledger([.workUnits: 12]), a = try root.child([.workUnits: 3]), b = try root.child([.workUnits: 10])
        try a.charge(.workUnits, amount: 3)
        expectCode(.limitExceeded) { try a.charge(.workUnits, amount: 1) }
        #expect(root.snapshot().spent[.workUnits] == 5); #expect(a.snapshot().spent[.workUnits] == 3)
        expectCode(.limitExceeded) { try b.charge(.workUnits, amount: 1) }
        expectCode(.limitExceeded) { _ = try root.child([.workUnits: 100]) }
        #expect(b.snapshot().spent.isEmpty)
    }
    @Test func BUD_004_parentFailureDoesNotAdvanceChild() throws {
        let root = try ledger([.workUnits: 7]), a = try root.child([:]), b = try root.child([:])
        try a.charge(.workUnits, amount: 4)
        expectCode(.limitExceeded) { try b.charge(.workUnits, amount: 2) }
        #expect(root.snapshot().spent[.workUnits] == 6); #expect(b.snapshot().spent.isEmpty)
    }
    @Test func BUD_005_concurrentAdmissionLinearizes() async throws {
        let root = try ledger([.workUnits: 32])
        let accepted = await withTaskGroup(of: Bool.self, returning: Int.self) { group in
            for _ in 0..<64 { group.addTask { do { try root.charge(.workUnits, amount: 1); return true } catch { return false } } }
            var count = 0; for await success in group { if success { count += 1 } }; return count
        }
        #expect(accepted == 32); #expect(root.snapshot().spent[.workUnits] == 32)
    }
    @Test func BUD_006_leasesRetainAncestorsAndReleaseIdempotently() throws {
        let root = try ledger([.retainedBytes: 8204])
        var lease: ContentBudgetLease?
        do { let child = try root.child([.retainedBytes: 8204]); lease = try child.reserve(.retainedBytes, amount: 12); child.close() }
        root.close(); #expect(root.snapshot().live[.retainedBytes] == 8204)
        lease!.release(); lease!.release()
        #expect(root.snapshot().live[.retainedBytes] == 8192)
        lease = nil
        #expect(root.snapshot().live[.retainedBytes] == 0); #expect(root.snapshot().peaks[.retainedBytes] == 8204)
    }
    @Test func BUD_007_pendingEscrowCountsAcrossSiblings() throws {
        let root = try ledger([.workUnits: 12]), a = try root.child([:]), b = try root.child([:])
        let allowance = try a.beginAllowance([.workUnits: 7])
        expectCode(.limitExceeded) { try b.charge(.workUnits, amount: 4) }
        #expect(root.snapshot().pending[.workUnits] == 7); #expect(root.snapshot().spent[.workUnits] == 2)
        allowance.close(); allowance.close()
        #expect(root.snapshot().pending[.workUnits] == 0); #expect(root.snapshot().spent[.workUnits] == 9)
    }
    @Test func BUD_008_multiMetricEscrowFailureIsAtomic() throws {
        let root = try ledger([.workUnits: 5, .operations: 1])
        expectCode(.limitExceeded) { _ = try root.beginAllowance([.workUnits: 4, .operations: 2]) }
        #expect(root.snapshot().pending.isEmpty); #expect(root.snapshot().spent.isEmpty)
    }
    @Test func BUD_009_droppedAllowanceConsumesFullAmount() throws {
        let root = try ledger([.workUnits: 100])
        do { let allowance = try root.beginAllowance([.workUnits: 60]); withExtendedLifetime(allowance) {} }
        #expect(root.snapshot().spent[.workUnits] == 60); #expect(root.snapshot().pending[.workUnits] == 0)
    }
    @Test func BUD_010_realReportSettlesOnceAndRetainsConservativeLiveBound() throws {
        let root = try ledger([.workUnits: 1000, .retainedBytes: 65536])
        let allowance = try root.beginAllowance([.workUnits: 1000, .numericWorkUnits: 1000])
        var limits = JSONLimits.balanced; limits[.retainedBytes] = 65536
        let result = try allowance.parseJSON(Array("null".utf8), limits: limits)
        #expect(result.value.isNull); #expect(root.snapshot().spent[.workUnits, default: 0] > 0)
        #expect(root.snapshot().spent[.workUnits, default: 1000] < 1000); #expect(root.snapshot().pending[.workUnits] == 0)
        #expect(root.snapshot().live[.retainedBytes] == 65536)
        let spent = root.snapshot().spent
        allowance.close(); allowance.consumeRemaining(); #expect(root.snapshot().spent == spent)
        expectCode(.accountingFailure) { _ = try allowance.parseJSON(Array("true".utf8), limits: limits) }
        #expect(root.snapshot().spent == spent); #expect(root.snapshot().live[.retainedBytes] == 65536)
        result.retention.release(); #expect(root.snapshot().live[.retainedBytes] == 0)
    }
    @Test func BUD_011_failedCallDebitsFullEscrow() throws {
        let root = try ledger([.workUnits: 1000, .retainedBytes: 65536]), allowance = try root.beginAllowance([.workUnits: 1000, .numericWorkUnits: 1000])
        var limits = JSONLimits.balanced; limits[.retainedBytes] = 65536
        expectCode(.sourceDataRejected) { _ = try allowance.parseJSON(Array("{secret-invalid".utf8), limits: limits) }
        #expect(root.snapshot().spent[.workUnits] == 1000); #expect(root.snapshot().pending[.workUnits] == 0)
        #expect(root.snapshot().live[.retainedBytes] == 0)
    }
    @Test func BUD_012_firstCauseAndBoundedSecondaries() throws {
        let root = try ledger(); let first = root.observe(.sourceDataRejected)
        _ = root.observe(.cancelled, signal: .sigint)
        for _ in 0..<200 { _ = root.observe(.cleanupFailed, phase: .cleanup) }
        #expect(root.snapshot().primary == first); #expect(first.sequence == 1)
        #expect(root.snapshot().secondary.count == 127); #expect(root.snapshot().droppedSecondaryCount == 74)
        expectCode(.sourceDataRejected) { try root.checkCancellation() }
    }
    @Test func BUD_013_unknownMutationThenKnownOutputExitPrecedence() throws {
        let failure = ContentFailure(code: .sourceDataRejected, phase: .decoding)
        #expect(ContentOperationDisposition(activation: .unknown).exitCode(primary: failure, knownOutputFailure: true, complete: false) == 8)
        #expect(ContentOperationDisposition(candidate: .sealedInactive, activation: .committed, output: .partial).exitCode(primary: failure, knownOutputFailure: true, complete: false) == 7)
        #expect(ContentOperationDisposition(output: .publishedDurabilityUnknown).exitCode(primary: failure, knownOutputFailure: true, complete: false) == 7)
        #expect(ContentOperationDisposition().exitCode(primary: failure, complete: false) == 5)
        #expect(ContentOperationDisposition().exitCode(primary: .init(code: .cancelled, phase: .output, signal: .sigterm), complete: false) == 143)
        #expect(ContentOperationDisposition(cleanup: .failed).exitCode(primary: nil, complete: true) == 7)
    }
    @Test func BUD_014_expiredInheritedDeadlineDoesNotRenew() throws {
        let root = try ledger(start: ContinuousClock.now.advanced(by: .seconds(-301)))
        expectCode(.deadlineExceeded) { _ = try root.child([:]) }
        #expect(root.snapshot().primary?.resource?.domain == .operationTimer)
    }
    @Test func BUD_015_cancellationCheckpointLatchesCause() async throws {
        let root = try ledger()
        let task = Task { withUnsafeCurrentTask { $0?.cancel() }; expectCode(.cancelled) { try root.checkCancellation() } }
        await task.value
        #expect(root.snapshot().primary?.code == .cancelled)
    }
    @Test func BUD_016_policiesRequireCompleteFiniteCaps() throws {
        #expect(throws: ContentFailure.self) { try ContentOperationalPolicy(caps: [:], deadlineMilliseconds: 1) }
        let defaults = ContentOperationalPolicy.defaults(for: .read)
        #expect(throws: ContentFailure.self) { try ContentOperationalPolicy(caps: defaults.caps, deadlineMilliseconds: 0) }
        #expect(throws: ContentFailure.self) { try ContentOperationalPolicy(caps: defaults.caps, deadlineMilliseconds: 1, cancellationQuantum: 1025) }
        var caps = defaults.caps; caps[.retainedBytes] = UInt64.max
        #expect(throws: ContentFailure.self) { try ContentOperationalPolicy(caps: caps, deadlineMilliseconds: 1) }
        for root in ContentOperationalPolicy.Root.allCases { #expect(ContentOperationalPolicy.defaults(for: root).caps.count == ContentBudgetMetric.allCases.count) }
    }
    @Test func BUD_017_metricKindsAreNotInterchangeable() throws {
        let a = try ledger(), b = try ledger()
        expectCode(.accountingFailure) { try a.charge(.retainedBytes, amount: 1) }
        expectCode(.accountingFailure) { _ = try b.reserve(.workUnits, amount: 1) }
        #expect(a.snapshot().spent.isEmpty); #expect(b.snapshot().live.isEmpty)
    }
}

extension CoreBudgetTests {
    @Test func BUD_018_concurrentLiveReservationsAreAtomic() async throws {
        let root = try ledger([.retainedBytes: 16])
        let leases = await withTaskGroup(of: ContentBudgetLease?.self, returning: [ContentBudgetLease].self) { group in
            for _ in 0..<32 { group.addTask { try? root.reserve(.retainedBytes, amount: 1) } }
            var result: [ContentBudgetLease] = []
            for await lease in group { if let lease { result.append(lease) } }; return result
        }
        #expect(leases.count == 16); #expect(root.snapshot().live[.retainedBytes] == 16)
        #expect(root.snapshot().peaks[.retainedBytes] == 16)
        for lease in leases { lease.release() }
        #expect(root.snapshot().live[.retainedBytes] == 0)
    }
    @Test func BUD_019_actualResourceReportFailureKeepsStructuredCauseAndFullDebit() throws {
        let root = try ledger([.workUnits: 1000]), allowance = try root.beginAllowance([.workUnits: 1000, .numericWorkUnits: 1000])
        var limits = JSONLimits.balanced; limits[.workUnits] = 0; limits[.retainedBytes] = 65536
        expectCode(.limitExceeded) { _ = try allowance.parseJSON(Array("null".utf8), limits: limits) }
        #expect(root.snapshot().spent[.workUnits] == 1000); #expect(root.snapshot().pending[.workUnits] == 0)
        #expect(root.snapshot().primary?.resource?.domain == .json(.parsing))
        #expect(root.snapshot().primary?.resource?.metric == "workUnits")
        #expect(root.snapshot().primary?.resource?.limit == 0)
    }
    @Test func BUD_020_diagnosticDoesNotRetainRejectedSource() throws {
        let secrets = ["{private-key-value", "https://user:pass@host.invalid/?secret=yes", "SELECT private FROM secrets", "private/template/absolute/path"]
        for secret in secrets {
            let root = try ledger(), allowance = try root.beginAllowance([.workUnits: 1000, .numericWorkUnits: 1000])
            var limits = JSONLimits.balanced; limits[.retainedBytes] = 65536
            expectCode(.sourceDataRejected) { _ = try allowance.parseJSON(Array(secret.utf8), limits: limits) }
            let diagnostic = try ContentDiagnostic(failure: root.snapshot().primary!, operationToken: Array(repeating: 1, count: 16),
                disposition: .init(), secondaryCount: 0)
            #expect(diagnostic.messageReference == "scc.error.sourceDataRejected")
            #expect(diagnostic.operation == String(repeating: "01", count: 16))
            #expect(!String(reflecting: diagnostic).contains(secret))
        }
    }
}
