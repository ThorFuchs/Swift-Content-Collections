import Testing
import JSON
@testable import ContentCollectionsCore
@testable import ContentCollectionsAcquisition
@testable import ContentCollectionsFormats

private func grantBudget(_ cap: UInt64? = nil) throws -> _ContentBudgetLedger {
    var caps = ContentOperationalPolicy.defaults(for:.build).caps
    if let cap { caps[.retainedBytes] = cap }
    return .init(policy:try .init(caps:caps,deadlineMilliseconds:300000,cancellationQuantum:7),phase:.acquisition)
}
private actor GrantRendezvous {
    private var entered = false
    private var arrival: CheckedContinuation<Void,Never>?
    private var release: CheckedContinuation<Void,Never>?
    func pause() async { entered = true; arrival?.resume(); arrival = nil; await withCheckedContinuation { release = $0 } }
    func wait() async { if entered { return }; await withCheckedContinuation { arrival = $0 } }
    func resume() { release?.resume(); release = nil }
}
@Suite struct MemorySourceGrantContracts {
    @Test func MEMORY_GRANT_001_actualProfileAndDocumentRoute() async throws {
        let b = try grantBudget(), bytes = Array(#"{"x":null}"#.utf8)
        let attempt = try _ContentMemorySourceAttempt.open(source:.init(exact:"A"),bytes:bytes,maxUnit:2,budget:b)
        #expect(attempt.grant.profile.rawValue == "memory-bytes-v1")
        #expect(attempt.grant.byteCount == UInt64(bytes.count) && attempt.grant.maximumUnitBytes == 2)
        #expect(try attempt.grant.matches(source:.init(exact:"A"),budget:b))
        #expect(try !attempt.grant.matches(source:.init(exact:"a"),budget:b))
        let driver = try _ContentMemoryJSONSessionDriver(attempt:attempt,budget:b)
        let coordinator = try _ContentMemorySourceCoordinator(driver:driver,budget:b)
        let record = try #require(try await coordinator.next())
        #expect(record.providerProfile == .bytesV1 && record.formatProfile.rawValue == _ContentJSONEngineProfile.selected.sourceProfile)
        #expect(record.attemptID == attempt.attemptID)
        #expect(try await coordinator.next() == nil)
        let coverage = try await coordinator.finish(); try coverage.verify(record:record,budget:b)
    }
    @Test func MEMORY_GRANT_002_foreignAttemptAndPortRejected() throws {
        for mismatch in [0,1] {
            let b = try grantBudget()
            let a = try _ContentMemorySourceAttempt.open(source:.init(exact:"same"),bytes:[1],maxUnit:1,budget:b)
            let other = try _ContentMemorySourceAttempt.open(source:.init(exact:"same"),bytes:[2],maxUnit:1,budget:b)
            do {
                try a.grant.check(attemptID:mismatch == 0 ? other.attemptID : a.attemptID,
                                  maximumUnitBytes:1,port:mismatch == 1 ? other.port : a.port,budget:b)
                Issue.record("foreign authority accepted")
            } catch let f as ContentFailure { #expect(f.code == .evidenceMismatch) }
        }
    }
    @Test func MEMORY_GRANT_003_foreignLedgerAndUnitCapRejected() throws {
        for mismatch in [0,1] {
            let b = try grantBudget(), other = try grantBudget()
            let a = try _ContentMemorySourceAttempt.open(source:.init(exact:"same"),bytes:[1],maxUnit:1,budget:b)
            do {
                try a.grant.check(attemptID:a.attemptID,maximumUnitBytes:mismatch == 0 ? 2 : 1,
                                  port:a.port,budget:mismatch == 1 ? other : b)
                Issue.record("foreign grant scope accepted")
            } catch let f as ContentFailure { #expect(f.code == .evidenceMismatch) }
        }
    }
    @Test func MEMORY_GRANT_004_noSecondGateOrDemandAfterRevoke() async throws {
        let b = try grantBudget(), a = try _ContentMemorySourceAttempt.open(source:.init(exact:"source"),bytes:[5],maxUnit:1,budget:b)
        do { _ = try _ContentMemoryByteInputPort.bindMemory(port:a.port,maxUnit:1,budget:b,grant:a.grant,attemptID:a.attemptID); Issue.record("second gate issued") }
        catch let f as ContentFailure { #expect(f.code == .concurrentSourceOperation) }
        #expect(b.snapshot().primary == nil)
        let t = try await a.gate.begin(); var i = a.input.makeAsyncIterator()
        #expect(try await i.next()?.withUnsafeBytes { Array($0) } == [5])
        try await a.gate.end(t); await a.gate.revoke()
        do { _ = try await a.gate.begin(); Issue.record("revoked gate reopened") }
        catch let f as ContentFailure { #expect(f.code == .sourceSessionAborted) }
    }
    @Test func MEMORY_GRANT_005_aliasRetainsActualSourceAndAncestry() async throws {
        let b = try grantBudget()
        func hold() async throws -> _ContentMemorySourceGrant {
            let a = try _ContentMemorySourceAttempt.open(source:.init(exact:"e\u{301}"),bytes:[1,2,3],maxUnit:1,budget:b)
            let result = a.grant; await a.gate.revoke(); return result
        }
        var grant: _ContentMemorySourceGrant? = try await hold()
        #expect(try grant?.matches(source:.init(exact:"é"),budget:b) == false)
        b.close(); #expect(grant != nil && b.snapshot().live[.retainedBytes,default:0] > 0)
        grant = nil; #expect(b.snapshot().live[.retainedBytes,default:0] == 0)
    }
    @Test func MEMORY_GRANT_006_exactAndOneBelowActualRetention() async throws {
        let probe = try grantBudget()
        let a = try _ContentMemorySourceAttempt.open(source:.init(exact:"s"),bytes:[0],maxUnit:1,budget:probe)
        let exact = probe.snapshot().live[.retainedBytes,default:0]; await a.gate.revoke()
        for cap in [exact-1,exact] {
            let b = try grantBudget(cap)
            if cap == exact {
                let actual = try _ContentMemorySourceAttempt.open(source:.init(exact:"s"),bytes:[0],maxUnit:1,budget:b)
                #expect(b.snapshot().live[.retainedBytes,default:0] == exact); await actual.gate.revoke()
            } else {
                do { _ = try _ContentMemorySourceAttempt.open(source:.init(exact:"s"),bytes:[0],maxUnit:1,budget:b); Issue.record("one-below admitted") }
                catch let f as ContentFailure { #expect(f.code == .limitExceeded && f.resource?.metric == "retainedBytes") }
            }
        }
    }
    @Test func MEMORY_GRANT_007_cancelPreventsNewDemand() async throws {
        let b = try grantBudget(), a = try _ContentMemorySourceAttempt.open(source:.init(exact:"s"),bytes:[1],maxUnit:1,budget:b)
        _ = b.observe(.cancelled,phase:.acquisition,signal:.sigterm)
        do { _ = try await a.gate.begin(); Issue.record("cancelled grant used") }
        catch let f as ContentFailure { #expect(f.code == .cancelled && f.signal == .sigterm) }
        #expect(b.snapshot().spent[.sourceBytes,default:0] == 0); await a.gate.revoke()
    }
    @Test func MEMORY_GRANT_008_revocationBlocksSuspendedActualPull() async throws {
        let b = try grantBudget(), a = try _ContentMemorySourceAttempt.open(source:.init(exact:"s"),bytes:[7],maxUnit:1,budget:b)
        let rendezvous = GrantRendezvous(); await a.port._setAfterClaim { await rendezvous.pause() }
        _ = try await a.gate.begin()
        let task = Task { var i = a.input.makeAsyncIterator(); return try await i.next() }
        await rendezvous.wait(); await a.gate.revoke(); await rendezvous.resume()
        do { _ = try await task.value; Issue.record("late revoked bytes escaped") }
        catch let f as ContentFailure { #expect(f.code == .sourceSessionAborted) }
        #expect(b.snapshot().spent[.sourceBytes,default:0] == 0)
    }
}
