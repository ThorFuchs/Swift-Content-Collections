import Testing
@testable import ContentCollectionsCore
@testable import ContentCollectionsAcquisition
@testable import ContentCollectionsFormats

private func terminalBudget() throws -> _ContentBudgetLedger {
    .init(policy:try .init(caps:ContentOperationalPolicy.defaults(for:.build).caps,
                          deadlineMilliseconds:300000,cancellationQuantum:7),phase:.admission)
}
private actor TerminalPause {
    private var entered = false
    private var arrival: CheckedContinuation<Void,Never>?
    private var release: CheckedContinuation<Void,Never>?
    func wait() async { if entered { return }; await withCheckedContinuation { arrival = $0 } }
    func pause() async { entered = true; arrival?.resume(); arrival = nil; await withCheckedContinuation { release = $0 } }
    func resume() { release?.resume(); release = nil }
}

@Suite struct MemoryJSONTerminalEvidenceContracts {
    @Test func TERMINAL_EVIDENCE_001_decoderRequiresRealEOFAndIssuesOnce() async throws {
        let budget = try terminalBudget()
        let attempt = try _ContentMemorySourceAttempt.open(source:.init(exact:"s"),bytes:Array("null".utf8),maxUnit:2,budget:budget)
        let decoder = try _ContentJSONDocumentDecoder(input:attempt.input,budget:budget,evidenceAttemptID:attempt.attemptID)
        do { _ = try await decoder.terminalEvidence(); Issue.record("early decoder evidence") }
        catch let f as ContentFailure { #expect(f.code == .sourceNotExhausted) }
        let token = try await attempt.gate.begin()
        #expect(try await decoder.next() != nil)
        do { _ = try await decoder.terminalEvidence(); Issue.record("record without terminal EOF issued evidence") }
        catch let f as ContentFailure { #expect(f.code == .sourceNotExhausted) }
        #expect(try await decoder.next() == nil)
        try await attempt.gate.end(token)
        let evidence = try await decoder.terminalEvidence()
        try evidence.verify(attemptID:attempt.attemptID,budget:budget)
        do { _ = try await decoder.terminalEvidence(); Issue.record("decoder evidence issued twice") }
        catch let f as ContentFailure { #expect(f.code == .concurrentSourceOperation) }
        _ = try await attempt.port.finish()
    }

    @Test func TERMINAL_EVIDENCE_002_readOwnerPairsActualStagesOnce() async throws {
        let budget = try terminalBudget()
        let attempt = try _ContentMemorySourceAttempt.open(source:.init(exact:"s"),bytes:Array("null".utf8),maxUnit:2,budget:budget)
        let owner = try _ContentMemoryJSONReadOwner(attempt:attempt,budget:budget,evidenceRequired:true)
        do { _ = try await owner.takeTerminalEvidence(); Issue.record("early pair issued") }
        catch let f as ContentFailure { #expect(f.code == .invalidSourceReport) }
        #expect(try await owner.next() != nil)
        #expect(try await owner.next() == nil)
        let summary = try await owner.finish()
        #expect(summary.bytes == 4 && summary.units == 2)
        let pair = try await owner.takeTerminalEvidence()
        try pair.provider.verify(attempt:attempt,budget:budget)
        try pair.decoder.verify(attemptID:attempt.attemptID,budget:budget)
        do { _ = try await owner.takeTerminalEvidence(); Issue.record("terminal pair issued twice") }
        catch let f as ContentFailure { #expect(f.code == .invalidSourceReport) }
    }

    @Test func TERMINAL_EVIDENCE_003_foreignAttemptRejected() async throws {
        let budget = try terminalBudget()
        let attempt = try _ContentMemorySourceAttempt.open(source:.init(exact:"s"),bytes:[48],maxUnit:1,budget:budget)
        let other = try _ContentMemorySourceAttempt.open(source:.init(exact:"s"),bytes:[48],maxUnit:1,budget:budget)
        let owner = try _ContentMemoryJSONReadOwner(attempt:attempt,budget:budget,evidenceRequired:true)
        _ = try await owner.next(); _ = try await owner.next(); _ = try await owner.finish()
        let pair = try await owner.takeTerminalEvidence()
        do { try pair.provider.verify(attempt:other,budget:budget); Issue.record("foreign attempt accepted") }
        catch let f as ContentFailure { #expect(f.code == .evidenceMismatch) }
        await other.port.abort()
    }

    @Test func TERMINAL_EVIDENCE_004_cancelAfterProviderReturnIssuesNoPair() async throws {
        let budget = try terminalBudget(), pause = TerminalPause()
        let attempt = try _ContentMemorySourceAttempt.open(source:.init(exact:"s"),bytes:[48],maxUnit:1,budget:budget)
        let owner = try _ContentMemoryJSONReadOwner(attempt:attempt,budget:budget,evidenceRequired:true)
        _ = try await owner.next(); _ = try await owner.next()
        await owner._setAfterProviderFinish { await pause.pause() }
        let pending = Task { try await owner.finish() }
        await pause.wait(); _ = budget.observe(.cancelled,phase:.acquisition,signal:.sigterm); await pause.resume()
        do { _ = try await pending.value; Issue.record("cancelled provider returned completion") }
        catch let f as ContentFailure { #expect(f.code == .cancelled && f.signal == .sigterm) }
        do { _ = try await owner.takeTerminalEvidence(); Issue.record("cancelled operation issued stage evidence") }
        catch let f as ContentFailure { #expect(f.code == .cancelled && f.signal == .sigterm) }
    }

    @Test func TERMINAL_EVIDENCE_005_foreignLedgerCannotValidateDecoderOrProvider() async throws {
        let budget = try terminalBudget(), foreignDecoder = try terminalBudget(), foreignProvider = try terminalBudget()
        let attempt = try _ContentMemorySourceAttempt.open(source:.init(exact:"s"),bytes:[48],maxUnit:1,budget:budget)
        let owner = try _ContentMemoryJSONReadOwner(attempt:attempt,budget:budget,evidenceRequired:true)
        _ = try await owner.next(); _ = try await owner.next(); _ = try await owner.finish()
        let pair = try await owner.takeTerminalEvidence()
        do { try pair.decoder.verify(attemptID:attempt.attemptID,budget:foreignDecoder); Issue.record("foreign decoder ledger accepted") }
        catch let f as ContentFailure { #expect(f.code == .evidenceMismatch) }
        do { try pair.provider.verify(attempt:attempt,budget:foreignProvider); Issue.record("foreign provider ledger accepted") }
        catch let f as ContentFailure { #expect(f.code == .evidenceMismatch) }
        #expect(budget.snapshot().primary == nil)
        try pair.decoder.verify(attemptID:attempt.attemptID,budget:budget)
        try pair.provider.verify(attempt:attempt,budget:budget)
    }

    @Test func TERMINAL_EVIDENCE_006_foreignAttemptCannotValidateDecoder() async throws {
        let budget = try terminalBudget()
        let attempt = try _ContentMemorySourceAttempt.open(source:.init(exact:"s"),bytes:[48],maxUnit:1,budget:budget)
        let other = try _ContentMemorySourceAttempt.open(source:.init(exact:"s"),bytes:[48],maxUnit:1,budget:budget)
        let owner = try _ContentMemoryJSONReadOwner(attempt:attempt,budget:budget,evidenceRequired:true)
        _ = try await owner.next(); _ = try await owner.next(); _ = try await owner.finish()
        let pair = try await owner.takeTerminalEvidence()
        do { try pair.decoder.verify(attemptID:other.attemptID,budget:budget); Issue.record("foreign decoder attempt accepted") }
        catch let f as ContentFailure { #expect(f.code == .evidenceMismatch) }
        await other.port.abort()
    }

    @Test func TERMINAL_EVIDENCE_007_pairRetainsActualOwnersUntilLastRelease() async throws {
        let budget = try terminalBudget()
        func obtain() async throws -> _ContentMemoryReadTerminalEvidence {
            let attempt = try _ContentMemorySourceAttempt.open(source:.init(exact:"s"),bytes:[48],maxUnit:1,budget:budget)
            let owner = try _ContentMemoryJSONReadOwner(attempt:attempt,budget:budget,evidenceRequired:true)
            _ = try await owner.next(); _ = try await owner.next(); _ = try await owner.finish()
            return try await owner.takeTerminalEvidence()
        }
        var evidence: _ContentMemoryReadTerminalEvidence? = try await obtain()
        budget.close()
        #expect(evidence?.decoder.effectiveOptionsRevision.count == 32 && budget.snapshot().live[.retainedBytes,default:0] > 0)
        evidence = nil
        #expect(budget.snapshot().live[.retainedBytes,default:0] == 0)
    }

    @Test func TERMINAL_EVIDENCE_008_decoderFailureRemainsPrimary() async throws {
        let budget = try terminalBudget()
        let attempt = try _ContentMemorySourceAttempt.open(source:.init(exact:"s"),bytes:Array("null x".utf8),maxUnit:2,budget:budget)
        let decoder = try _ContentJSONDocumentDecoder(input:attempt.input,budget:budget,evidenceAttemptID:attempt.attemptID)
        let token = try await attempt.gate.begin()
        var cause: ContentFailure?
        do { _ = try await decoder.next(); Issue.record("malformed input accepted") }
        catch let f as ContentFailure { cause = f; #expect(f.code == .sourceDataRejected) }
        do { _ = try await decoder.terminalEvidence(); Issue.record("failed decoder issued evidence") }
        catch let f as ContentFailure { #expect(f.code == cause?.code && f.sequence == cause?.sequence) }
        try? await attempt.gate.end(token)
        await attempt.port.abort()
    }
}
