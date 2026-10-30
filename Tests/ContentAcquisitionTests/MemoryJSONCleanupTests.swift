import Testing
import JSON
@testable import ContentCollectionsCore
@testable import ContentCollectionsAcquisition
@testable import ContentCollectionsFormats

private func cleanupBudget() throws -> _ContentBudgetLedger {
    .init(policy:try .init(caps:ContentOperationalPolicy.defaults(for:.build).caps,deadlineMilliseconds:300000,cancellationQuantum:7),phase:.acquisition)
}
private func cleanupSession(_ b: _ContentBudgetLedger, _ text: String = "null") throws -> (_ContentMemorySourceCoordinator<_ContentMemoryJSONSessionDriver>,_ContentMemoryJSONSessionDriver) {
    let attempt = try _ContentMemorySourceAttempt.open(source:.init(exact:"source"),bytes:Array(text.utf8),maxUnit:2,budget:b)
    let driver = try _ContentMemoryJSONSessionDriver(attempt:attempt,budget:b)
    return (try .init(driver:driver,budget:b),driver)
}
private actor CleanupRendezvous {
    private var entered = false
    private var arrival: CheckedContinuation<Void,Never>?
    private var release: CheckedContinuation<Void,Never>?
    func pause() async { entered = true; arrival?.resume(); arrival = nil; await withCheckedContinuation { release = $0 } }
    func wait() async { if entered { return }; await withCheckedContinuation { arrival = $0 } }
    func resume() { release?.resume(); release = nil }
}
@Suite struct MemoryJSONCleanupContracts {
    @Test func SOURCE_CLEANUP_001_completedAndIdempotent() async throws {
        let b = try cleanupBudget(), (session,_) = try cleanupSession(b)
        let first = await session.abort(), second = await session.abort()
        #expect(first.state == .completed && second.state == .completed && first.primaryFailure == nil)
        do { _ = try await session.next(); Issue.record("aborted session read") }
        catch let f as ContentFailure { #expect(f.code == .sourceSessionAborted) }
    }
    @Test func SOURCE_CLEANUP_002_pendingDuringActualAbort() async throws {
        let b = try cleanupBudget(), (session,driver) = try cleanupSession(b), rendezvous = CleanupRendezvous()
        await driver._setBeforeAbort { await rendezvous.pause() }
        let task = Task { await session.abort() }; await rendezvous.wait()
        let pending = await session.abort(); #expect(pending.state == .pending)
        await rendezvous.resume(); let finished = await task.value
        let repeated = await session.abort()
        #expect(finished.state == .completed && repeated.state == .completed)
    }
    @Test func SOURCE_CLEANUP_003_pendingUntilReadReturns() async throws {
        let b = try cleanupBudget(), (session,_) = try cleanupSession(b), rendezvous = CleanupRendezvous()
        await session._setAfterRead { await rendezvous.pause() }
        let task = Task { try await session.next() }; await rendezvous.wait()
        let pending = await session.abort(); #expect(pending.state == .pending)
        await rendezvous.resume()
        do { _ = try await task.value; Issue.record("revoked read returned") }
        catch let f as ContentFailure { #expect(f.code == .sourceSessionAborted) }
        let done = await session.abort(); #expect(done.state == .completed)
    }
    @Test func SOURCE_CLEANUP_004_primaryFailureSurvivesCleanup() async throws {
        let b = try cleanupBudget(), (session,_) = try cleanupSession(b,"null !")
        do { _ = try await session.next(); Issue.record("invalid input accepted") }
        catch let f as ContentFailure { #expect(f.code == .sourceDataRejected) }
        let report = await session.abort()
        #expect(report.state == .completed && report.primaryFailure?.code == .sourceDataRejected)
    }
    @Test func SOURCE_CLEANUP_005_cancelledInFlightRetainsCause() async throws {
        let b = try cleanupBudget(), (session,_) = try cleanupSession(b), rendezvous = CleanupRendezvous()
        await session._setAfterRead { await rendezvous.pause() }
        let task = Task { try await session.next() }; await rendezvous.wait()
        _ = b.observe(.cancelled,phase:.acquisition,signal:.sigterm)
        let pending = await session.abort(); #expect(pending.state == .pending && pending.primaryFailure?.signal == .sigterm)
        await rendezvous.resume()
        do { _ = try await task.value; Issue.record("cancelled output returned") }
        catch let f as ContentFailure { #expect(f.code == .cancelled && f.signal == .sigterm) }
        let done = await session.abort(); #expect(done.state == .completed && done.primaryFailure?.signal == .sigterm)
    }
    @Test func SOURCE_CLEANUP_006_finishDoesNotRevokeCoverage() async throws {
        let b = try cleanupBudget(), (session,_) = try cleanupSession(b)
        let record = try #require(try await session.next()); #expect(try await session.next() == nil)
        let coverage = try await session.finish(), report = await session.abort()
        #expect(report.state == .notRequired); try coverage.verify(record:record,budget:b)
    }
    @Test func SOURCE_CLEANUP_007_reportRetainsRegionAfterClose() async throws {
        let b = try cleanupBudget()
        func obtain() async throws -> ContentCleanupReport {
            let (session,_) = try cleanupSession(b)
            return await session.abort()
        }
        var report: ContentCleanupReport? = try await obtain()
        b.close(); #expect(report?.state == .completed && b.snapshot().live[.retainedBytes,default:0] > 0)
        report = nil; #expect(b.snapshot().live[.retainedBytes,default:0] == 0)
    }
}
