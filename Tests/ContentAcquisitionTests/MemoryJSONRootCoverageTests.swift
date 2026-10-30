import Testing
import JSON
@testable import ContentCollectionsCore
@testable import ContentCollectionsAcquisition
@testable import ContentCollectionsFormats

private func coverageBudget() throws -> _ContentBudgetLedger {
    .init(policy:try .init(caps:ContentOperationalPolicy.defaults(for:.build).caps,deadlineMilliseconds:300000,cancellationQuantum:7),phase:.acquisition)
}
private func completedRoot(_ budget: _ContentBudgetLedger, _ bytes: String = "null") async throws -> (_ContentMemoryJSONRootRecord,_ContentMemoryJSONRootCompletion) {
    let attempt = try _ContentMemorySourceAttempt.open(source:.init(exact:"source"),bytes:Array(bytes.utf8),maxUnit:2,budget:budget)
    let extractor = try _ContentMemoryJSONRootExtractor(attempt:attempt,budget:budget)
    let record = try #require(try await extractor.next()); #expect(try await extractor.next() == nil)
    return (record,try await extractor.finish())
}
@Suite struct MemoryJSONRootCoverageContracts {
    @Test func ROOT_COVERAGE_001_exactMemoryScopeAndCounts() async throws {
        for text in ["null", " [] ", "{}", "\"\""] {
            let b = try coverageBudget(), (record,completion) = try await completedRoot(b,text)
            let coverage = try _ContentMemoryJSONRootCoverage.validate(completion:completion,record:record,budget:b)
            #expect(coverage.sourceBytes == UInt64(text.utf8.count))
            #expect(coverage.providerUnits == (UInt64(text.utf8.count) + 1) / 2)
            #expect(coverage.visitedDocuments == 1 && coverage.selectedRecords == 1)
            try coverage.verify(record:record,budget:b)
        }
    }
    @Test func ROOT_COVERAGE_002_foreignRecordRejected() async throws {
        let b = try coverageBudget(), (_,first) = try await completedRoot(b), (foreign,_) = try await completedRoot(b)
        do { _ = try _ContentMemoryJSONRootCoverage.validate(completion:first,record:foreign,budget:b); Issue.record("foreign record admitted") }
        catch let f as ContentFailure { #expect(f.code == .evidenceMismatch) }
        #expect(b.snapshot().primary?.code == .evidenceMismatch)
    }
    @Test func ROOT_COVERAGE_003_foreignLedgerRejected() async throws {
        let b = try coverageBudget(), foreign = try coverageBudget(), (record,completion) = try await completedRoot(b)
        do { _ = try _ContentMemoryJSONRootCoverage.validate(completion:completion,record:record,budget:foreign); Issue.record("foreign ledger admitted") }
        catch let f as ContentFailure { #expect(f.code == .evidenceMismatch) }
        #expect(b.snapshot().primary == nil)
        let coverage = try _ContentMemoryJSONRootCoverage.validate(completion:completion,record:record,budget:b)
        try coverage.verify(record:record,budget:b)
    }
    @Test func ROOT_COVERAGE_004_exactAndOneBelowRetention() async throws {
        for remaining: UInt64 in [639,640] {
            let b = try coverageBudget(), (record,completion) = try await completedRoot(b)
            let snapshot = b.snapshot(), cap = try #require(snapshot.caps[.retainedBytes])
            let live = snapshot.live[.retainedBytes,default:0]
            let held = try b.reserve(.retainedBytes,amount:cap-live-remaining)
            if remaining == 639 {
                do { _ = try _ContentMemoryJSONRootCoverage.validate(completion:completion,record:record,budget:b); Issue.record("one-below admitted") }
                catch let f as ContentFailure { #expect(f.code == .limitExceeded && f.resource?.metric == "retainedBytes") }
            } else {
                let coverage = try _ContentMemoryJSONRootCoverage.validate(completion:completion,record:record,budget:b)
                #expect(coverage.sourceBytes == 4)
            }
            held.release()
        }
    }
    @Test func ROOT_COVERAGE_005_retainsRecordAndAncestry() async throws {
        let b = try coverageBudget()
        weak var observedRecord: _ContentMemoryJSONRootRecord?
        func obtain() async throws -> _ContentMemoryJSONRootCoverage {
            let (record,completion) = try await completedRoot(b)
            observedRecord = record
            return try .validate(completion:completion,record:record,budget:b)
        }
        var coverage: _ContentMemoryJSONRootCoverage? = try await obtain()
        b.close(); #expect(coverage?.sourceBytes == 4 && observedRecord?.value == .null && b.snapshot().live[.retainedBytes,default:0] > 0)
        coverage = nil; #expect(observedRecord == nil && b.snapshot().live[.retainedBytes,default:0] == 0)
    }
    @Test func ROOT_COVERAGE_006_cancelledAttemptCannotIssueCoverage() async throws {
        let b = try coverageBudget(), (record,completion) = try await completedRoot(b)
        _ = b.observe(.cancelled,phase:.acquisition,signal:.sigterm)
        do { _ = try _ContentMemoryJSONRootCoverage.validate(completion:completion,record:record,budget:b); Issue.record("cancelled coverage admitted") }
        catch let f as ContentFailure { #expect(f.code == .cancelled && f.signal == .sigterm) }
    }
    @Test func ROOT_COVERAGE_007_workFailureIsTypedAndLatched() async throws {
        let b = try coverageBudget(), (record,completion) = try await completedRoot(b)
        let coverage = try _ContentMemoryJSONRootCoverage.validate(completion:completion,record:record,budget:b)
        let snapshot = b.snapshot(), cap = try #require(snapshot.caps[.workUnits])
        try b.charge(.workUnits,amount:cap-snapshot.spent[.workUnits,default:0])
        do { try coverage.verify(record:record,budget:b); Issue.record("over-cap verification succeeded") }
        catch let f as ContentFailure { #expect(f.code == .limitExceeded && f.resource?.metric == "workUnits") }
        do { try completion.verify(record:record,budget:b); Issue.record("failed completion reused") }
        catch let f as ContentFailure { #expect(f.code == .limitExceeded && f.resource?.metric == "workUnits") }
    }
}
