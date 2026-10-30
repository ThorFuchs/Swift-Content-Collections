import Testing
import JSON
@testable import ContentCollectionsCore
@testable import ContentCollectionsAcquisition
@testable import ContentCollectionsFormats

private func completionBudget() throws -> _ContentBudgetLedger {
    .init(policy:try .init(caps:ContentOperationalPolicy.defaults(for:.build).caps,deadlineMilliseconds:300000,cancellationQuantum:7),phase:.acquisition)
}
private func completionInput(_ budget: _ContentBudgetLedger, _ bytes: String = "null") throws -> _ContentMemoryJSONRootExtractor {
    let attempt = try _ContentMemorySourceAttempt.open(source:.init(exact:"source"),bytes:Array(bytes.utf8),maxUnit:2,budget:budget)
    return try .init(attempt:attempt,budget:budget)
}
@Suite struct MemoryJSONRootCompletionContracts {
    @Test func ROOT_COMPLETION_001_actualFinalizationAndOnce() async throws {
        let b = try completionBudget(), extractor = try completionInput(b)
        let record = try #require(try await extractor.next())
        do { _ = try await extractor.finish(); Issue.record("undrained completion") }
        catch let f as ContentFailure { #expect(f.code == .sourceNotExhausted) }
        #expect(try await extractor.next() == nil)
        let observation = try await extractor.finish()
        #expect(observation.bytes == 4 && observation.units == 2)
        #expect(observation.decodedDocuments == 1 && observation.selectedRecords == 1)
        try observation.verify(record:record,budget:b)
        do { _ = try await extractor.finish(); Issue.record("second completion issued") }
        catch let f as ContentFailure { #expect(f.code == .sourceSessionFinished) }
    }
    @Test func ROOT_COMPLETION_002_rejectForeignAttempt() async throws {
        let b = try completionBudget(), first = try completionInput(b), second = try completionInput(b)
        let record = try #require(try await first.next())
        let foreign = try #require(try await second.next())
        #expect(try await first.next() == nil)
        let observation = try await first.finish()
        try observation.verify(record:record,budget:b)
        do { try observation.verify(record:foreign,budget:b); Issue.record("foreign record accepted") }
        catch let f as ContentFailure { #expect(f.code == .evidenceMismatch) }
        #expect(b.snapshot().primary?.code == .evidenceMismatch)
        await second.abort()
    }
    @Test func ROOT_COMPLETION_003_rejectForeignLedger() async throws {
        let b = try completionBudget(), foreign = try completionBudget(), extractor = try completionInput(b)
        let record = try #require(try await extractor.next()); #expect(try await extractor.next() == nil)
        let observation = try await extractor.finish()
        do { try observation.verify(record:record,budget:foreign); Issue.record("foreign ledger accepted") }
        catch let f as ContentFailure { #expect(f.code == .evidenceMismatch) }
        #expect(b.snapshot().primary == nil)
        try observation.verify(record:record,budget:b)
    }
    @Test func ROOT_COMPLETION_004_exactAndOneBelowRetention() async throws {
        for remaining: UInt64 in [639,640] {
            let b = try completionBudget(), extractor = try completionInput(b)
            let record = try #require(try await extractor.next()); #expect(try await extractor.next() == nil)
            let snapshot = b.snapshot(), cap = try #require(snapshot.caps[.retainedBytes])
            let live = snapshot.live[.retainedBytes,default:0]
            let held = try b.reserve(.retainedBytes,amount:cap-live-remaining)
            if remaining == 639 {
                do { _ = try await extractor.finish(); Issue.record("one-below completion admitted") }
                catch let f as ContentFailure { #expect(f.code == .limitExceeded && f.resource?.metric == "retainedBytes") }
                do { _ = try await extractor.finish(); Issue.record("failed completion retried") }
                catch let f as ContentFailure { #expect(f.code == .limitExceeded) }
            } else {
                let observation = try await extractor.finish(); try observation.verify(record:record,budget:b)
                #expect(observation.selectedRecords == 1)
            }
            held.release()
        }
    }
    @Test func ROOT_COMPLETION_005_retainsAncestryAfterClose() async throws {
        let b = try completionBudget()
        func obtain() async throws -> _ContentMemoryJSONRootCompletion {
            let extractor = try completionInput(b)
            _ = try #require(try await extractor.next()); #expect(try await extractor.next() == nil)
            return try await extractor.finish()
        }
        var observation: _ContentMemoryJSONRootCompletion? = try await obtain()
        b.close(); #expect(observation?.bytes == 4 && b.snapshot().live[.retainedBytes,default:0] > 0)
        observation = nil; #expect(b.snapshot().live[.retainedBytes,default:0] == 0)
    }
    @Test func ROOT_COMPLETION_006_invalidInputNeverProducesObservation() async throws {
        let b = try completionBudget(), extractor = try completionInput(b,"null !")
        do { _ = try await extractor.next(); Issue.record("invalid document returned") }
        catch let f as ContentFailure { #expect(f.code == .sourceDataRejected) }
        do { _ = try await extractor.finish(); Issue.record("invalid document completed") }
        catch let f as ContentFailure { #expect(f.code == .sourceDataRejected) }
    }
}
