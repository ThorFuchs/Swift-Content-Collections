import Testing
import JSON
@testable import ContentCollectionsCore
@testable import ContentCollectionsAcquisition
@testable import ContentCollectionsFormats

private func coordinatorBudget() throws -> _ContentBudgetLedger {
    .init(policy:try .init(caps:ContentOperationalPolicy.defaults(for:.build).caps,deadlineMilliseconds:300000,cancellationQuantum:7),phase:.acquisition)
}
private func coordinatorDriver(_ budget: _ContentBudgetLedger, _ bytes: String = "null", hash: Bool = false) throws -> _ContentMemoryJSONSessionDriver {
    let attempt = try _ContentMemorySourceAttempt.open(source:.init(exact:"source"),bytes:Array(bytes.utf8),maxUnit:2,budget:budget,hashBytes:hash)
    return try .init(attempt:attempt,budget:budget)
}
private func coordinator(_ budget: _ContentBudgetLedger, _ bytes: String = "null", hash: Bool = false) throws -> _ContentMemorySourceCoordinator<_ContentMemoryJSONSessionDriver> {
    try .init(driver:coordinatorDriver(budget,bytes,hash:hash),budget:budget)
}
private actor SessionRendezvous {
    private var entered = false
    private var arrival: CheckedContinuation<Void,Never>?
    private var release: CheckedContinuation<Void,Never>?
    func pause() async { entered = true; arrival?.resume(); arrival = nil; await withCheckedContinuation { release = $0 } }
    func wait() async { if entered { return }; await withCheckedContinuation { arrival = $0 } }
    func resume() { release?.resume(); release = nil }
}
@Suite struct MemoryJSONCoordinatorContracts {
    @Test func SOURCE_COORDINATOR_001_actualRootCoverageAndHash() async throws {
        let b = try coordinatorBudget(), session = try coordinator(b,hash:true)
        do { _ = try await session.finish(); Issue.record("early finish") }
        catch let f as ContentFailure { #expect(f.code == .sourceNotExhausted) }
        let record = try #require(try await session.next()); #expect(record.value == .null)
        do { _ = try await session.finish(); Issue.record("undrained finish") }
        catch let f as ContentFailure { #expect(f.code == .sourceNotExhausted) }
        #expect(try await session.next() == nil); #expect(try await session.next() == nil)
        let coverage = try await session.finish(); try coverage.verify(record:record,budget:b)
        #expect(coverage.sourceBytes == 4 && coverage.providerUnits == 2 && coverage.selectedRecords == 1)
        #expect(coverage.observedBlob?.description == "sha256:74234e98afe7498fb5daf1f36ac2d78acc339464f950703b8c019892f982b90b")
        do { _ = try await session.finish(); Issue.record("repeat finish") }
        catch let f as ContentFailure { #expect(f.code == .sourceSessionFinished) }
    }
    @Test func SOURCE_COORDINATOR_002_lateInvalidInputRemainsFailure() async throws {
        let b = try coordinatorBudget(), session = try coordinator(b,"null !",hash:true)
        do { _ = try await session.next(); Issue.record("invalid root returned") }
        catch let f as ContentFailure { #expect(f.code == .sourceDataRejected) }
        do { _ = try await session.finish(); Issue.record("invalid source completed") }
        catch let f as ContentFailure { #expect(f.code == .sourceDataRejected) }
    }
    @Test func SOURCE_COORDINATOR_003_abortSuppressesSuspendedRead() async throws {
        let b = try coordinatorBudget(), session = try coordinator(b), r = SessionRendezvous()
        await session._setAfterRead { await r.pause() }
        let task = Task { try await session.next() }; await r.wait()
        do { _ = try await session.next(); Issue.record("concurrent read") }
        catch let f as ContentFailure { #expect(f.code == .concurrentSourceOperation) }
        do { _ = try await session.finish(); Issue.record("concurrent finish") }
        catch let f as ContentFailure { #expect(f.code == .concurrentSourceOperation) }
        await session.abort(); await r.resume()
        do { _ = try await task.value; Issue.record("aborted record returned") }
        catch let f as ContentFailure { #expect(f.code == .sourceSessionAborted) }
    }
    @Test func SOURCE_COORDINATOR_004_cancelKeepsFirstCause() async throws {
        let b = try coordinatorBudget(), session = try coordinator(b), r = SessionRendezvous()
        await session._setAfterRead { await r.pause() }
        let task = Task { try await session.next() }; await r.wait()
        _ = b.observe(.cancelled,phase:.acquisition,signal:.sigterm); await session.abort(); await r.resume()
        do { _ = try await task.value; Issue.record("cancelled record returned") }
        catch let f as ContentFailure { #expect(f.code == .cancelled && f.signal == .sigterm) }
    }
    @Test func SOURCE_COORDINATOR_005_abortSuppressesSuspendedCompletion() async throws {
        let b = try coordinatorBudget(), session = try coordinator(b), r = SessionRendezvous()
        _ = try #require(try await session.next()); #expect(try await session.next() == nil)
        await session._setAfterFinish { await r.pause() }
        let task = Task { try await session.finish() }; await r.wait()
        await session.abort(); await r.resume()
        do { _ = try await task.value; Issue.record("aborted coverage returned") }
        catch let f as ContentFailure { #expect(f.code == .sourceSessionAborted) }
    }
    @Test func SOURCE_COORDINATOR_006_coverageRetainsRecordAfterClose() async throws {
        let b = try coordinatorBudget(); weak var heldRecord: _ContentMemoryJSONRootRecord?
        func obtain() async throws -> _ContentMemoryJSONRootCoverage {
            let session = try coordinator(b); let record = try #require(try await session.next())
            heldRecord = record; #expect(try await session.next() == nil)
            return try await session.finish()
        }
        var coverage: _ContentMemoryJSONRootCoverage? = try await obtain()
        b.close(); #expect(coverage?.sourceBytes == 4 && heldRecord?.value == .null && b.snapshot().live[.retainedBytes,default:0] > 0)
        coverage = nil; #expect(heldRecord == nil && b.snapshot().live[.retainedBytes,default:0] == 0)
    }
    @Test func SOURCE_COORDINATOR_007_foreignLedgerRejected() throws {
        let b = try coordinatorBudget(), foreign = try coordinatorBudget(), driver = try coordinatorDriver(b)
        do { _ = try _ContentMemorySourceCoordinator(driver:driver,budget:foreign); Issue.record("foreign ledger accepted") }
        catch let f as ContentFailure { #expect(f.code == .evidenceMismatch) }
        #expect(b.snapshot().primary == nil)
    }
    @Test func SOURCE_COORDINATOR_008_exactControlRetention() async throws {
        for remaining: UInt64 in [9471,9472] {
            let b = try coordinatorBudget(), driver = try coordinatorDriver(b)
            let snapshot = b.snapshot(), cap = try #require(snapshot.caps[.retainedBytes])
            let held = try b.reserve(.retainedBytes,amount:cap-snapshot.live[.retainedBytes,default:0]-remaining)
            if remaining == 9471 {
                do { _ = try _ContentMemorySourceCoordinator(driver:driver,budget:b); Issue.record("one-below admitted") }
                catch let f as ContentFailure { #expect(f.code == .limitExceeded && f.resource?.metric == "retainedBytes") }
            } else {
                let session = try _ContentMemorySourceCoordinator(driver:driver,budget:b)
                #expect(b.snapshot().live[.retainedBytes,default:0] == cap)
                await session.abort()
            }
            held.release()
        }
    }
    @Test func SOURCE_COORDINATOR_009_driverCannotBeClaimedTwice() async throws {
        let b = try coordinatorBudget(), driver = try coordinatorDriver(b)
        let session = try _ContentMemorySourceCoordinator(driver:driver,budget:b)
        do { _ = try _ContentMemorySourceCoordinator(driver:driver,budget:b); Issue.record("driver claimed twice") }
        catch let f as ContentFailure { #expect(f.code == .concurrentSourceOperation) }
        let record = try #require(try await session.next()); #expect(try await session.next() == nil)
        let coverage = try await session.finish(); try coverage.verify(record:record,budget:b)
        #expect(b.snapshot().primary == nil)
    }
}
