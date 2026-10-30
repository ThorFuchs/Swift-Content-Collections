import Testing
import JSON
@testable import ContentCollectionsCore
@testable import ContentCollectionsAcquisition
@testable import ContentCollectionsFormats

private func finalBudget() throws -> _ContentBudgetLedger {
    .init(policy:try .init(caps:ContentOperationalPolicy.defaults(for:.build).caps,deadlineMilliseconds:300000,cancellationQuantum:7),phase:.acquisition)
}
private func finalSession(_ b: _ContentBudgetLedger, _ text: String = "null") throws -> (_ContentMemorySourceCoordinator<_ContentMemoryJSONSessionDriver>,_ContentMemoryJSONSessionDriver) {
    let a = try _ContentMemorySourceAttempt.open(source:.init(exact:"source"),bytes:Array(text.utf8),maxUnit:2,budget:b)
    let driver = try _ContentMemoryJSONSessionDriver(attempt:a,budget:b)
    return (try .init(driver:driver,budget:b),driver)
}
private actor FinalRendezvous {
    private var entered = false
    private var arrival: CheckedContinuation<Void,Never>?
    private var release: CheckedContinuation<Void,Never>?
    func pause() async { entered = true; arrival?.resume(); arrival = nil; await withCheckedContinuation { release = $0 } }
    func wait() async { if entered { return }; await withCheckedContinuation { arrival = $0 } }
    func resume() { release?.resume(); release = nil }
}
@Suite struct MemoryJSONFinalCleanupContracts {
    @Test func SOURCE_FINAL_001_completedCachedReport() async throws {
        let b = try finalBudget(), (session,_) = try finalSession(b)
        let first = try await session.abortFinal(), again = try await session.abortFinal()
        #expect(first.state == .completed && again.state == .completed && first.primaryFailure == nil)
        #expect(b.snapshot().controlState == .quiescent)
    }
    @Test func SOURCE_FINAL_002_timeoutRetainsThenReleasesOwnedWork() async throws {
        let b = try finalBudget(), (session,driver) = try finalSession(b), r = FinalRendezvous()
        await driver._setBeforeAbort { await r.pause() }
        let task = Task { try await session.abortFinal() }; await r.wait()
        let report = try await task.value
        #expect(report.state == .timedOut && report.cleanupFailure?.code == .deadlineExceeded)
        #expect(report.cleanupFailure?.resource?.limit == 2000 && (report.cleanupFailure?.resource?.attemptedUsage ?? 0) >= 2000)
        #expect(b.snapshot().controlState == .quarantined)
        let again = try await session.abortFinal(); #expect(again.state == .timedOut)
        await r.resume(); await session._waitForOwnedCleanupReturn()
        #expect(b.snapshot().controlState == .quiescent)
        let after = try await session.abortFinal(); #expect(after.state == .timedOut)
    }
    @Test func SOURCE_FINAL_003_cancelPrimaryAndLateRead() async throws {
        let b = try finalBudget(), (session,_) = try finalSession(b), r = FinalRendezvous()
        await session._setAfterRead { await r.pause() }
        let read = Task { try await session.next() }; await r.wait()
        _ = b.observe(.cancelled,phase:.acquisition,signal:.sigterm)
        let report = try await session.abortFinal()
        #expect(report.state == .timedOut && report.primaryFailure?.code == .cancelled && report.primaryFailure?.signal == .sigterm)
        #expect(report.cleanupFailure?.code == .deadlineExceeded && b.snapshot().controlState == .quarantined)
        await r.resume()
        do { _ = try await read.value; Issue.record("cancelled late record returned") }
        catch let f as ContentFailure { #expect(f.code == .cancelled && f.signal == .sigterm) }
        await session._waitForOwnedCleanupReturn(); #expect(b.snapshot().controlState == .quiescent)
        let again = try await session.abortFinal(); #expect(again.state == .timedOut && again.primaryFailure?.signal == .sigterm)
    }
    @Test func SOURCE_FINAL_004_concurrentFinalCallersShareResult() async throws {
        let b = try finalBudget(), (session,driver) = try finalSession(b), r = FinalRendezvous()
        await driver._setBeforeAbort { await r.pause() }
        let first = Task { try await session.abortFinal() }; await r.wait()
        let second = Task { try await session.abortFinal() }
        await session._waitForFinalWaiters(2); await r.resume()
        let a = try await first.value, c = try await second.value
        #expect(a.state == .completed && c.state == .completed && b.snapshot().controlState == .quiescent)
    }
    @Test func SOURCE_FINAL_005_syntaxFailureRemainsPrimary() async throws {
        let b = try finalBudget(), (session,_) = try finalSession(b,"null !")
        do { _ = try await session.next(); Issue.record("invalid input accepted") }
        catch let f as ContentFailure { #expect(f.code == .sourceDataRejected) }
        let report = try await session.abortFinal()
        #expect(report.state == .completed && report.primaryFailure?.code == .sourceDataRejected && report.cleanupFailure == nil)
    }
    @Test func SOURCE_FINAL_006_successfulResultNotRevoked() async throws {
        let b = try finalBudget(), (session,_) = try finalSession(b)
        let record = try #require(try await session.next()); #expect(try await session.next() == nil)
        let coverage = try await session.finish(), report = try await session.abortFinal()
        #expect(report.state == .notRequired); try coverage.verify(record:record,budget:b)
    }
    @Test func SOURCE_FINAL_007_waiterLimitRejectsWithoutInterruptingCleanup() async throws {
        let b = try finalBudget(), (session,driver) = try finalSession(b), r = FinalRendezvous()
        await driver._setBeforeAbort { await r.pause() }
        let calls = (0..<16).map { _ in Task { try await session.abortFinal() } }
        await r.wait(); await session._waitForFinalWaiters(16)
        do { _ = try await session.abortFinal(); Issue.record("excess waiter admitted") }
        catch let f as ContentFailure { #expect(f.code == .concurrentSourceOperation && f.phase == .cleanup) }
        await r.resume()
        for call in calls { let report = try await call.value; #expect(report.state == .completed) }
        #expect(b.snapshot().controlState == .quiescent)
    }
}
