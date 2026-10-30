import Testing
import JSON
@testable import ContentCollectionsCore
@testable import ContentCollectionsAcquisition
@testable import ContentCollectionsFormats

private func identityBudget(_ cap: UInt64? = nil) throws -> _ContentBudgetLedger {
    var values = ContentOperationalPolicy.defaults(for:.build).caps
    if let cap { values[.retainedBytes] = cap }
    return .init(policy:try .init(caps:values,deadlineMilliseconds:300000,cancellationQuantum:7),phase:.acquisition)
}
@Suite struct SourceAttemptIdentityContracts {
    @Test func ATTEMPT_ID_001_copiesEqualRetriesDistinct() throws {
        let b = try identityBudget(), source = ContentSourceID(exact:"source")
        let first = try _ContentMemorySourceAttempt.open(source:source,bytes:[],maxUnit:1,budget:b)
        let second = try _ContentMemorySourceAttempt.open(source:source,bytes:[],maxUnit:1,budget:b)
        let copy = first.attemptID
        #expect(copy == first.attemptID && copy != second.attemptID)
        #expect(Set([copy,first.attemptID,second.attemptID]).count == 2)
    }
    @Test func ATTEMPT_ID_002_survivesAttemptAndScopeClose() throws {
        let b = try identityBudget()
        func obtain() throws -> ContentSourceAttemptID {
            try _ContentMemorySourceAttempt.open(source:.init(exact:"source"),bytes:[],maxUnit:1,budget:b).attemptID
        }
        var id: ContentSourceAttemptID? = try obtain()
        b.close(); #expect(id != nil && b.snapshot().live[.retainedBytes,default:0] > 0)
        id = nil; #expect(b.snapshot().live[.retainedBytes,default:0] == 0)
    }
    @Test func ATTEMPT_ID_003_exactAndBelowTotalRetention() async throws {
        let probe = try identityBudget()
        let attempt = try _ContentMemorySourceAttempt.open(source:.init(exact:"x"),bytes:[],maxUnit:1,budget:probe)
        let exact = probe.snapshot().live[.retainedBytes,default:0]
        await attempt.gate.revoke()
        for cap in [exact-1,exact] {
            let b = try identityBudget(cap)
            if cap == exact-1 {
                do { _ = try _ContentMemorySourceAttempt.open(source:.init(exact:"x"),bytes:[],maxUnit:1,budget:b); Issue.record("one-below admitted") }
                catch let f as ContentFailure { #expect(f.code == .limitExceeded && f.resource?.metric == "retainedBytes") }
            } else {
                let a = try _ContentMemorySourceAttempt.open(source:.init(exact:"x"),bytes:[],maxUnit:1,budget:b)
                #expect(b.snapshot().live[.retainedBytes,default:0] == exact)
                await a.gate.revoke()
            }
        }
    }
    @Test func ATTEMPT_ID_004_sameActualAttemptThroughCoverage() async throws {
        let b = try identityBudget(), attempt = try _ContentMemorySourceAttempt.open(source:.init(exact:"source"),bytes:Array("null".utf8),maxUnit:2,budget:b)
        let driver = try _ContentMemoryJSONSessionDriver(attempt:attempt,budget:b)
        let session = try _ContentMemorySourceCoordinator(driver:driver,budget:b)
        let record = try #require(try await session.next()); #expect(record.attemptID == attempt.attemptID)
        #expect(try await session.next() == nil)
        let coverage = try await session.finish(); #expect(coverage.attemptID == attempt.attemptID)
        try coverage.verify(record:record,budget:b)
    }
    @Test func ATTEMPT_ID_005_concurrentOpeningsHaveDistinctLiveIDs() async throws {
        let b = try identityBudget()
        let ids = try await withThrowingTaskGroup(of:ContentSourceAttemptID.self,returning:[ContentSourceAttemptID].self) { group in
            for _ in 0..<16 { group.addTask { try _ContentMemorySourceAttempt.open(source:.init(exact:"source"),bytes:[],maxUnit:1,budget:b).attemptID } }
            var values: [ContentSourceAttemptID] = []
            for try await id in group { values.append(id) }
            return values
        }
        #expect(ids.count == 16 && Set(ids).count == 16)
        #expect(b.snapshot().primary == nil)
    }
    @Test func ATTEMPT_ID_006_cancellationCannotIssueIdentity() throws {
        let b = try identityBudget(); _ = b.observe(.cancelled,phase:.acquisition,signal:.sigterm)
        do { _ = try _ContentMemorySourceAttempt.open(source:.init(exact:"source"),bytes:[],maxUnit:1,budget:b); Issue.record("cancelled attempt created") }
        catch let f as ContentFailure { #expect(f.code == .cancelled && f.signal == .sigterm) }
    }
}
