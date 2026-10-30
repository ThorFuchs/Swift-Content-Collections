import Testing
import JSON
@testable import ContentCollectionsCore
@testable import ContentCollectionsAcquisition
@testable import ContentCollectionsFormats

private func attemptBudget(_ caps: [ContentBudgetMetric: UInt64] = [:]) throws -> _ContentBudgetLedger {
    var values = ContentOperationalPolicy.defaults(for: .build).caps
    for (key,value) in caps { values[key] = value }
    return .init(policy:try .init(caps:values,deadlineMilliseconds:300000,cancellationQuantum:7),phase:.acquisition)
}
@Suite struct MemorySourceAttemptContracts {
    @Test func SOURCE_ATTEMPT_001_distinctAttemptsAndExactName() throws {
        let b = try attemptBudget(), source = ContentSourceID(exact:"é")
        let first = try _ContentMemorySourceAttempt.open(source:source,bytes:[],maxUnit:1,budget:b)
        let second = try _ContentMemorySourceAttempt.open(source:source,bytes:[],maxUnit:1,budget:b)
        #expect(first !== second)
        #expect(try first.matches(source:source,budget:b))
        #expect(try !first.matches(source:.init(exact:"e\u{301}"),budget:b))
        let other = try attemptBudget()
        do { _ = try first.matches(source:source,budget:other); Issue.record("foreign ledger accepted") }
        catch let f as ContentFailure { #expect(f.code == .evidenceMismatch) }
        #expect(b.snapshot().primary == nil)
    }
    @Test func SOURCE_ATTEMPT_002_actualBoundMemoryRead() async throws {
        let b = try attemptBudget(), source = ContentSourceID(exact:"source")
        let attempt = try _ContentMemorySourceAttempt.open(source:source,bytes:[1,2],maxUnit:1,budget:b)
        var iterator = attempt.input.makeAsyncIterator()
        do { _ = try await iterator.next(); Issue.record("input without demand accepted") }
        catch let f as ContentFailure { #expect(f.code == .sourceSessionAborted) }
        let token = try await attempt.gate.begin()
        #expect(try await iterator.next()?.withUnsafeBytes { Array($0) } == [1])
        #expect(try await iterator.next()?.withUnsafeBytes { Array($0) } == [2])
        #expect(try await iterator.next() == nil)
        try await attempt.gate.end(token)
        let summary = try await attempt.port.finish()
        #expect(summary.bytes == 2 && summary.units == 2)
        #expect(try attempt.matches(source:source,budget:b))
    }
    @Test func SOURCE_ATTEMPT_003_quotaAndCancellationDoNotOpen() throws {
        let limited = try attemptBudget([.logicalIdentifierUTF8Bytes:1])
        do { _ = try _ContentMemorySourceAttempt.open(source:.init(exact:"ab"),bytes:[1],maxUnit:1,budget:limited); Issue.record("over-cap name opened") }
        catch let f as ContentFailure { #expect(f.code == .limitExceeded && f.resource?.limit == 1) }
        #expect(limited.snapshot().spent[.sourceBytes,default:0] == 0)
        let cancelled = try attemptBudget(); _ = cancelled.observe(.cancelled,phase:.acquisition,signal:.sigterm)
        do { _ = try _ContentMemorySourceAttempt.open(source:.init(exact:"a"),bytes:[1],maxUnit:1,budget:cancelled); Issue.record("cancelled attempt opened") }
        catch let f as ContentFailure { #expect(f.code == .cancelled && f.signal == .sigterm) }
    }
    @Test func SOURCE_ATTEMPT_004_retentionAfterLedgerClose() throws {
        let b = try attemptBudget()
        var attempt: _ContentMemorySourceAttempt? = try .open(source:.init(exact:"source"),bytes:[1],maxUnit:1,budget:b)
        b.close(); #expect(attempt != nil && b.snapshot().live[.retainedBytes,default:0] > 0)
        attempt = nil; #expect(b.snapshot().live[.retainedBytes,default:0] == 0)
    }
    @Test func SOURCE_ATTEMPT_005_realJSONOwnerUsesNamedAttempt() async throws {
        let b = try attemptBudget()
        let owner = try _ContentMemoryJSONReadOwner(bytes:Array("null".utf8),maxUnit:2,budget:b,source:.init(exact:"input"))
        let value = try #require(try await owner.next())
        #expect(value.value == .null)
        #expect(try await owner.next() == nil)
        let summary = try await owner.finish(); #expect(summary.bytes == 4 && summary.units == 2)
    }
    @Test func SOURCE_ATTEMPT_006_retryCannotUseAnotherAttemptToken() async throws {
        let b = try attemptBudget(), source = ContentSourceID(exact:"source")
        let first = try _ContentMemorySourceAttempt.open(source:source,bytes:[1],maxUnit:1,budget:b)
        let retry = try _ContentMemorySourceAttempt.open(source:source,bytes:[2],maxUnit:1,budget:b)
        let firstToken = try await first.gate.begin(), retryToken = try await retry.gate.begin()
        do { try await first.gate.end(retryToken); Issue.record("foreign attempt token accepted") }
        catch let f as ContentFailure { #expect(f.code == .evidenceMismatch) }
        var iterator = first.input.makeAsyncIterator()
        #expect(try await iterator.next()?.withUnsafeBytes { Array($0) } == [1])
        try await first.gate.end(firstToken); try await retry.gate.end(retryToken)
        await first.gate.revoke(); await retry.gate.revoke()
        #expect(b.snapshot().primary == nil)
    }
}
