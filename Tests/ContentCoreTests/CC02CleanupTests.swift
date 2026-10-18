import Testing
import Dispatch
import Synchronization
@testable import ContentCollectionsCore

@Suite struct CC02CleanupTests {
    private func root() -> _ContentBudgetLedger { .init(policy: .defaults(for: .read), phase: .reading) }
    @Test func CC02_CLEANUP_001_explicitTimeoutPreservesDispositionAndFirstCause() throws {
        for prior in [false, true] {
            let main = root(), first = prior ? main.observe(.sourceDataRejected) : nil
            let cleanup = try main.beginCleanup()
            #expect(cleanup.finish(.timedOut, pendingNative: false) == .timedOut)
            let snapshot = main.snapshot(), failure = prior ? snapshot.secondary.last : snapshot.primary
            #expect(snapshot.controlState == .quiescent)
            #expect(failure?.code == .deadlineExceeded); #expect(failure?.category == .resource)
            #expect(failure?.resource?.domain == .operationTimer)
            #expect(failure?.resource?.limit == 2000); #expect(failure?.resource?.attemptedUsage == nil)
            if prior { #expect(snapshot.primary == first) }
            #expect(ContentOperationDisposition(cleanup: .timedOut).exitCode(primary: snapshot.primary, complete: false) != 0)
            #expect(cleanup.finish(.completed, pendingNative: true) == .timedOut)
            #expect(main.snapshot().primary == snapshot.primary); #expect(main.snapshot().secondary == snapshot.secondary)
        }
    }
    @Test func CC02_CLEANUP_002_finalizationDeadlineBeforeExactAfterWithoutCheckpoint() throws {
        for prior in [false, true] {
            for milliseconds: Int64 in [1999, 2000, 2001] {
                let main = root(), first = prior ? main.observe(.sourceDataRejected) : nil
                let start = ContinuousClock.now, cleanup = try main.beginCleanup(at: start)
                let result = cleanup.finish(.completed, pendingNative: false, at: start.advanced(by: .milliseconds(milliseconds)))
                #expect(result == (milliseconds < 2000 ? .completed : .timedOut))
                let snapshot = main.snapshot()
                if milliseconds >= 2000 {
                    let failure = prior ? snapshot.secondary.last : snapshot.primary
                    #expect(failure?.code == .deadlineExceeded); #expect(failure?.resource?.attemptedUsage == UInt64(milliseconds))
                    #expect(failure?.resource?.limit == 2000)
                } else if !prior { #expect(snapshot.primary == nil) }
                if prior { #expect(snapshot.primary == first) }
                #expect(cleanup.finish(.failed, pendingNative: true, at: start.advanced(by: .seconds(10))) == result)
                #expect(main.snapshot().secondary == snapshot.secondary)
                #expect(main.snapshot().controlState == .quiescent)
            }
        }
    }
    @Test func CC02_CLEANUP_003_finishWinsAtActualAdmissionGate() throws {
        for reservation in [false, true] {
            let main = root(), cleanup = try main.beginCleanup()
            let arrived = DispatchSemaphore(value: 0), resume = DispatchSemaphore(value: 0), done = DispatchSemaphore(value: 0)
            let failure = Mutex<ContentFailureCode?>(nil)
            DispatchQueue.global().async {
                defer { done.signal() }
                do {
                    let rendezvous = { arrived.signal(); #expect(resume.wait(timeout: .now() + 10) == .success) }
                    if reservation { let lease = try cleanup._challengeReserve(bytes: 13, beforeAdmission: rendezvous); lease.release() }
                    else { try cleanup._challengeCharge(amount: 13, beforeAdmission: rendezvous) }
                    Issue.record("work accepted after finish")
                } catch let error as ContentFailure { failure.withLock { $0 = error.code } }
                catch { Issue.record("unexpected error") }
            }
            #expect(arrived.wait(timeout: .now() + 10) == .success)
            #expect(cleanup.finish(.completed, pendingNative: false) == .completed)
            let terminal = main.snapshot()
            resume.signal(); #expect(done.wait(timeout: .now() + 10) == .success)
            #expect(failure.withLock { $0 } == .readScopeClosed)
            #expect(cleanup.snapshot().spent[.workUnits, default: 0] == 0)
            #expect(cleanup.snapshot().live[.retainedBytes, default: 0] == 0)
            #expect(main.snapshot().primary == terminal.primary); #expect(main.snapshot().secondary == terminal.secondary)
            #expect(cleanup.snapshot().primary == nil)
        }
    }
    @Test func CC02_CLEANUP_004_admissionWinsLeaseSurvivesAndReleaseIsIdempotent() throws {
        let main = root(), cleanup = try main.beginCleanup()
        let admitted = DispatchSemaphore(value: 0), release = DispatchSemaphore(value: 0), done = DispatchSemaphore(value: 0)
        DispatchQueue.global().async {
            defer { done.signal() }
            do {
                try cleanup.charge(.workUnits, amount: 7)
                let lease = try cleanup.reserve(bytes: 13)
                admitted.signal(); #expect(release.wait(timeout: .now() + 10) == .success)
                lease.release(); lease.release()
            } catch { Issue.record("pre-finish admission failed"); admitted.signal() }
        }
        #expect(admitted.wait(timeout: .now() + 10) == .success)
        #expect(cleanup.finish(.completed, pendingNative: false) == .completed)
        #expect(cleanup.snapshot().spent[.workUnits] == 7); #expect(cleanup.snapshot().live[.retainedBytes] == 13)
        #expect(throws: ContentFailure.self) { try cleanup.reserve(bytes: 1) }
        #expect(throws: ContentFailure.self) { try cleanup.charge(.workUnits, amount: 1) }
        #expect(main.snapshot().primary == nil)
        release.signal(); #expect(done.wait(timeout: .now() + 10) == .success)
        #expect(cleanup.snapshot().live[.retainedBytes] == 0); #expect(cleanup.snapshot().peaks[.retainedBytes] == 13)
        #expect(cleanup.snapshot().spent[.workUnits] == 7)
    }
    @Test func CC02_CLEANUP_005_failureAndOwnerPendingNativeAreSeparateFacts() throws {
        let main = root(), first = main.observe(.sourceDataRejected), cleanup = try main.beginCleanup()
        #expect(cleanup.finish(.failed, pendingNative: false) == .failed)
        #expect(main.snapshot().primary == first); #expect(main.snapshot().secondary.last?.code == .cleanupFailed)
        let other = root(), pending = try other.beginCleanup()
        let lease = try pending.reserve(bytes: 17)
        #expect(pending.finish(.completed, pendingNative: true) == .timedOut)
        #expect(other.snapshot().controlState == .quarantined)
        #expect(pending.snapshot().live[.retainedBytes] == 17)
        lease.release(); #expect(pending.snapshot().live[.retainedBytes] == 0)
        #expect(pending.finish(.completed, pendingNative: false) == .timedOut)
        #expect(other.snapshot().controlState == .quarantined)
    }
}
