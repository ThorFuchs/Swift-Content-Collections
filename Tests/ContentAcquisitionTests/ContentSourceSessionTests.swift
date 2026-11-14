import Testing
import JSON
import Synchronization
@testable import ContentCollectionsCore
@testable import ContentCollectionsAcquisition
@testable import ContentCollectionsFormats

private func sessionBudget(_ overrides: [ContentBudgetMetric:UInt64] = [:]) throws -> _ContentBudgetLedger {
    var caps = ContentOperationalPolicy.defaults(for:.build).caps
    for (metric,value) in overrides { caps[metric] = value }
    return .init(policy:try .init(caps:caps,deadlineMilliseconds:300000,cancellationQuantum:7),phase:.admission)
}
private struct SessionAllow: ContentSourceAuthorizer {
    func authorize(specification: ContentSourceSpecification, attemptID: ContentSourceAttemptID) async throws -> ContentSourceSpecification.AuthorizationDecision { .allow }
}
private actor SessionPause {
    private var entered = false
    private var arrival: CheckedContinuation<Void,Never>?
    private var release: CheckedContinuation<Void,Never>?
    func wait() async { if entered { return }; await withCheckedContinuation { arrival = $0 } }
    func pause() async { entered = true; arrival?.resume(); arrival = nil; await withCheckedContinuation { release = $0 } }
    func resume() { release?.resume(); release = nil }
}
private func sessionOpening(_ bytes: [UInt8], budget: _ContentBudgetLedger) async throws -> _ContentRegisteredMemoryJSONOpening {
    let registration = ContentJSONDecoder.memoryDocumentRegistration
    let registry = try _ContentMemoryJSONRegistry(budget:budget,hostRegistry:.init(registrations:[registration]))
    let specification = try ContentSourceSpecification(sourceID:.init(exact:"session"),registration:registration,maximumInputBytes:UInt64(bytes.count),maximumUnitBytes:2)
    let admission = try registry.prepareAuthorization(specification:specification,budget:budget)
    let grant = try await admission.authorize(using:SessionAllow())
    return try registry.openAuthorized(grant:grant,bytes:bytes,budget:budget)
}
private func actualSession(_ opening: _ContentRegisteredMemoryJSONOpening, budget: _ContentBudgetLedger) throws -> (ContentSourceSession, _ContentMemoryJSONRecordBridge) {
    let bridge = try _ContentMemoryJSONRecordBridge(opening:opening,budget:budget)
    let session = try ContentSourceSession(header:try #require(opening.header),driver:bridge,budget:budget)
    return (session,bridge)
}
private struct ForeignRecordDriver: _ContentSourceSessionDriver {
    let record: ContentSourceRecord
    let bridge: _ContentMemoryJSONRecordBridge
    func claim(header: ContentSourceHeader, budget: _ContentBudgetLedger) throws {}
    func next() async throws -> ContentSourceRecord? { record }
    func finishObservation() async throws -> any _ContentSourceSessionObservation { try await bridge.finish() }
    func abort() async -> ContentCleanupReport { await bridge.abort() }
    func abortFinal() async throws -> ContentCleanupReport { try await bridge.abortFinal() }
    func abortFinal(waitingFor outer: _ContentSourceOuterOperation, startedAt: ContinuousClock.Instant) async throws -> ContentCleanupReport {
        throw ContentFailure(code:.concurrentSourceOperation,phase:.cleanup)
    }
}
private struct ForeignCompletionDriver: _ContentSourceSessionDriver {
    let observation: _ContentMemoryJSONSourceObservation
    let bridge: _ContentMemoryJSONRecordBridge
    func claim(header: ContentSourceHeader, budget: _ContentBudgetLedger) throws { try bridge.claim(header:header,budget:budget) }
    func next() async throws -> ContentSourceRecord? { try await bridge.next() }
    func finishObservation() async throws -> any _ContentSourceSessionObservation {
        _ = try await bridge.finish()
        return observation
    }
    func abort() async -> ContentCleanupReport { await bridge.abort() }
    func abortFinal() async throws -> ContentCleanupReport { try await bridge.abortFinal() }
    func abortFinal(waitingFor outer: _ContentSourceOuterOperation, startedAt: ContinuousClock.Instant) async throws -> ContentCleanupReport {
        throw ContentFailure(code:.concurrentSourceOperation,phase:.cleanup)
    }
}

@Suite struct ContentSourceSessionContracts {
    @Test func PUBLIC_SESSION_001_realAuthorizedMemoryReadAndPrivateFinish() async throws {
        let budget = try sessionBudget(), opening = try await sessionOpening(Array("null".utf8),budget:budget)
        let (session,_) = try actualSession(opening,budget:budget)
        #expect(session.header.attemptID == opening.attempt.attemptID && session.header.sourceID == .init(exact:"session"))
        do { _ = try await session.finishObservation(); Issue.record("finished before reading") }
        catch let f as ContentFailure { #expect(f.code == .sourceNotExhausted) }
        let record = try #require(try await session.next())
        #expect(record.attemptID == session.header.attemptID)
        #expect(try record.jsonPayload() == .null)
        do { _ = try await session.finishObservation(); Issue.record("record mistaken for EOF") }
        catch let f as ContentFailure { #expect(f.code == .sourceNotExhausted) }
        #expect(try await session.next() == nil)
        #expect(try await session.next() == nil)
        let result = try await session.finishObservation()
        let observation = try #require(result as? _ContentMemoryJSONSourceObservation)
        #expect(observation.consistency == .singleCapturedInput && observation.attemptID == record.attemptID)
        #expect(observation.sourceBytes == 4 && observation.selectedRecords == 1)
        do { _ = try await session.next(); Issue.record("read after finish") }
        catch let f as ContentFailure { #expect(f.code == .sourceSessionFinished) }
    }

    @Test func PUBLIC_SESSION_002_oneDriverCannotIssueTwoSessions() async throws {
        let budget = try sessionBudget(), opening = try await sessionOpening([48],budget:budget)
        let (session,bridge) = try actualSession(opening,budget:budget)
        do { _ = try ContentSourceSession(header:try #require(opening.header),driver:bridge,budget:budget); Issue.record("second session claimed driver") }
        catch let f as ContentFailure { #expect(f.code == .concurrentSourceOperation) }
        #expect(budget.snapshot().primary == nil)
        _ = await session.abort()
    }

    @Test func PUBLIC_SESSION_003_concurrentReadAndAbortSuppressLateRecord() async throws {
        let budget = try sessionBudget(), opening = try await sessionOpening(Array("null".utf8),budget:budget), pause = SessionPause()
        let (session,bridge) = try actualSession(opening,budget:budget)
        await bridge._setAfterNext { await pause.pause() }
        let pending = Task { try await session.next() }
        await pause.wait()
        do { _ = try await session.next(); Issue.record("overlapping public demand accepted") }
        catch let f as ContentFailure { #expect(f.code == .concurrentSourceOperation) }
        do { _ = try await session.finishObservation(); Issue.record("finish overlapped read") }
        catch let f as ContentFailure { #expect(f.code == .concurrentSourceOperation) }
        _ = budget.observe(.cancelled,phase:.acquisition,signal:.sigterm)
        _ = await session.abort(); await pause.resume()
        do { _ = try await pending.value; Issue.record("late record escaped") }
        catch let f as ContentFailure { #expect(f.code == .cancelled && f.signal == .sigterm) }
    }

    @Test func PUBLIC_SESSION_004_malformedTailRetainsFirstCause() async throws {
        let budget = try sessionBudget(), opening = try await sessionOpening(Array("null x".utf8),budget:budget)
        let (session,_) = try actualSession(opening,budget:budget)
        var cause: ContentFailure?
        do { _ = try await session.next(); Issue.record("malformed source accepted") }
        catch let f as ContentFailure { cause = f; #expect(f.code == .sourceDataRejected) }
        do { _ = try await session.finishObservation(); Issue.record("malformed source completed") }
        catch let f as ContentFailure { #expect(f.code == cause?.code && f.sequence == cause?.sequence) }
        _ = await session.abort()
    }

    @Test func PUBLIC_SESSION_005_foreignRecordCannotEscape() async throws {
        let budget = try sessionBudget(), first = try await sessionOpening([48],budget:budget)
        let second = try await sessionOpening([48],budget:budget)
        let firstBridge = try _ContentMemoryJSONRecordBridge(opening:first,budget:budget)
        let foreign = try #require(try await firstBridge.next())
        let secondBridge = try _ContentMemoryJSONRecordBridge(opening:second,budget:budget)
        let fake = ForeignRecordDriver(record:foreign,bridge:secondBridge)
        let session = try ContentSourceSession(header:try #require(second.header),driver:fake,budget:budget)
        do { _ = try await session.next(); Issue.record("foreign record escaped session") }
        catch let f as ContentFailure { #expect(f.code == .evidenceMismatch) }
        _ = await firstBridge.abort(); _ = await session.abort()
    }

    @Test func PUBLIC_SESSION_006_foreignLedgerCannotClaimActualDriver() async throws {
        let budget = try sessionBudget(), foreign = try sessionBudget(), opening = try await sessionOpening([48],budget:budget)
        let bridge = try _ContentMemoryJSONRecordBridge(opening:opening,budget:budget), header = try #require(opening.header)
        do { _ = try ContentSourceSession(header:header,driver:bridge,budget:foreign); Issue.record("foreign ledger claimed session") }
        catch let f as ContentFailure { #expect(f.code == .evidenceMismatch) }
        #expect(budget.snapshot().primary == nil)
        let session = try ContentSourceSession(header:header,driver:bridge,budget:budget)
        #expect(try await session.next() != nil)
        _ = await session.abort()
    }

    @Test func PUBLIC_SESSION_007_retainedRecordSurvivesSessionAndLedgerClose() async throws {
        let budget = try sessionBudget()
        func obtain() async throws -> ContentSourceRecord {
            let opening = try await sessionOpening(Array("null".utf8),budget:budget)
            let (session,_) = try actualSession(opening,budget:budget)
            let record = try #require(try await session.next())
            #expect(try await session.next() == nil)
            _ = try await session.finishObservation()
            return record
        }
        var record: ContentSourceRecord? = try await obtain()
        budget.close()
        #expect(try record?.jsonPayload() == .null && budget.snapshot().live[.retainedBytes,default:0] > 0)
        record = nil
        #expect(budget.snapshot().live[.retainedBytes,default:0] == 0)
    }

    @Test func PUBLIC_SESSION_008_foreignRealCompletionCannotEscape() async throws {
        let budget = try sessionBudget(), first = try await sessionOpening([48],budget:budget)
        let (firstSession,_) = try actualSession(first,budget:budget)
        _ = try await firstSession.next(); _ = try await firstSession.next()
        let foreign = try #require(try await firstSession.finishObservation() as? _ContentMemoryJSONSourceObservation)
        let second = try await sessionOpening([48],budget:budget)
        let bridge = try _ContentMemoryJSONRecordBridge(opening:second,budget:budget)
        let driver = ForeignCompletionDriver(observation:foreign,bridge:bridge)
        let session = try ContentSourceSession(header:try #require(second.header),driver:driver,budget:budget)
        _ = try await session.next(); _ = try await session.next()
        do { _ = try await session.finishObservation(); Issue.record("foreign completion escaped session") }
        catch let f as ContentFailure { #expect(f.code == .evidenceMismatch) }
        _ = await session.abort()
    }

    @Test func PUBLIC_SESSION_009_unpermittedCoverageCannotIssueConsistencyObservation() async throws {
        let budget = try sessionBudget(), registration = ContentJSONDecoder.memoryDocumentRegistration
        let registry = try _ContentMemoryJSONRegistry(budget:budget,hostRegistry:.init(registrations:[registration]))
        let opening = try registry.open(provider:"memory-bytes-v1",providerRevision:registry.providerRevision,
            format:registration.formatProfile,formatRevision:registry.completeFormatRevision,
            source:.init(exact:"s"),bytes:[48],maxUnit:1,budget:budget)
        _ = try await opening.coordinator.next(); _ = try await opening.coordinator.next()
        let coverage = try await opening.coordinator.finish()
        #expect(!coverage.hasTerminalStageEvidence && coverage.declaredConsistency == nil)
        do {
            _ = try _ContentMemoryJSONSourceObservation.validate(coverage:coverage,header:try #require(opening.header),budget:budget)
            Issue.record("unpermitted source issued consistency observation")
        } catch let failure as ContentFailure { #expect(failure.code == .sourceConsistencyUnsatisfied) }
    }

    @Test func PUBLIC_SESSION_010_capturedInputRemainsStableAfterHostMutation() async throws {
        let budget = try sessionBudget()
        var input = Array("null".utf8)
        let opening = try await sessionOpening(input,budget:budget)
        input[3] = 0x78
        let (session,_) = try actualSession(opening,budget:budget)
        let record = try #require(try await session.next())
        #expect(try record.jsonPayload() == .null)
        #expect(try await session.next() == nil)
        let observation = try #require(try await session.finishObservation() as? _ContentMemoryJSONSourceObservation)
        #expect(observation.consistency == .singleCapturedInput && observation.sourceBytes == 4)
    }

    @Test func PUBLIC_SESSION_011_lateCancelSuppressesCompletedObservation() async throws {
        let budget = try sessionBudget(), opening = try await sessionOpening([48],budget:budget), pause = SessionPause()
        let (session,_) = try actualSession(opening,budget:budget)
        _ = try await session.next(); _ = try await session.next()
        await session._setAfterObservation { await pause.pause() }
        let pending = Task { try await session.finishObservation() }
        await pause.wait()
        do { _ = try await session.next(); Issue.record("read overlapped terminal publication") }
        catch let f as ContentFailure { #expect(f.code == .concurrentSourceOperation) }
        _ = budget.observe(.cancelled,phase:.acquisition,signal:.sigterm)
        _ = await session.abort(); await pause.resume()
        do { _ = try await pending.value; Issue.record("late completion escaped cancellation") }
        catch let f as ContentFailure { #expect(f.code == .cancelled && f.signal == .sigterm) }
    }

    @Test func PUBLIC_SESSION_012_cancelBeforeEarlyFinishPreservesFirstCause() async throws {
        let budget = try sessionBudget(), opening = try await sessionOpening([48],budget:budget)
        let (session,_) = try actualSession(opening,budget:budget)
        _ = budget.observe(.cancelled,phase:.acquisition,signal:.sigterm)
        do { _ = try await session.finishObservation(); Issue.record("cancelled source finished") }
        catch let f as ContentFailure { #expect(f.code == .cancelled && f.signal == .sigterm) }
        do { _ = try await session.next(); Issue.record("cancelled source read") }
        catch let f as ContentFailure { #expect(f.code == .cancelled && f.signal == .sigterm) }
    }

    @Test func PUBLIC_SESSION_013_cancelAfterEOFAbortsAndPreservesCause() async throws {
        let budget = try sessionBudget(), opening = try await sessionOpening([48],budget:budget)
        let (session,_) = try actualSession(opening,budget:budget)
        _ = try await session.next(); _ = try await session.next()
        _ = budget.observe(.cancelled,phase:.acquisition,signal:.sigterm)
        do { _ = try await session.next(); Issue.record("cancelled EOF returned success") }
        catch let f as ContentFailure { #expect(f.code == .cancelled && f.signal == .sigterm) }
        do { _ = try await session.finishObservation(); Issue.record("cancelled EOF issued observation") }
        catch let f as ContentFailure { #expect(f.code == .cancelled && f.signal == .sigterm) }
        _ = await session.abort()
    }

    @Test func PUBLIC_SESSION_014_observationRetainsActualOwnersAfterClose() async throws {
        let budget = try sessionBudget()
        func obtain() async throws -> _ContentMemoryJSONSourceObservation {
            let opening = try await sessionOpening([48],budget:budget)
            let (session,_) = try actualSession(opening,budget:budget)
            _ = try await session.next(); _ = try await session.next()
            return try #require(try await session.finishObservation() as? _ContentMemoryJSONSourceObservation)
        }
        var observation: _ContentMemoryJSONSourceObservation? = try await obtain()
        budget.close()
        #expect(observation?.consistency == .singleCapturedInput && observation?.sourceBytes == 1)
        #expect(budget.snapshot().live[.retainedBytes,default:0] > 0)
        observation = nil
        #expect(budget.snapshot().live[.retainedBytes,default:0] == 0)
    }

    @Test func PUBLIC_SESSION_015_foreignLedgerCannotValidateObservation() async throws {
        let budget = try sessionBudget(), foreign = try sessionBudget(), opening = try await sessionOpening([48],budget:budget)
        let (session,_) = try actualSession(opening,budget:budget)
        _ = try await session.next(); _ = try await session.next()
        let observation = try #require(try await session.finishObservation() as? _ContentMemoryJSONSourceObservation)
        do { try observation.verify(header:session.header,budget:foreign); Issue.record("foreign ledger validated observation") }
        catch let failure as ContentFailure { #expect(failure.code == .evidenceMismatch) }
        #expect(budget.snapshot().primary == nil)
        try observation.verify(header:session.header,budget:budget)
    }

    @Test func PUBLIC_SESSION_016_parentWorkCapStopsBeforePull() async throws {
        let baseline = try sessionBudget(), baselineChild = try baseline.child([:])
        let baselineOpening = try await sessionOpening([48],budget:baselineChild)
        let (baselineSession,_) = try actualSession(baselineOpening,budget:baselineChild)
        let exactBeforeRead = baseline.snapshot().spent[.workUnits,default:0]
        #expect(exactBeforeRead > 0)
        _ = await baselineSession.abort()
        let parent = try sessionBudget([.workUnits:exactBeforeRead]), child = try parent.child([:])
        let opening = try await sessionOpening([48],budget:child)
        let (session,_) = try actualSession(opening,budget:child)
        #expect(parent.snapshot().spent[.workUnits,default:0] == exactBeforeRead)
        do { _ = try await session.next(); Issue.record("parent work cap bypassed") }
        catch let failure as ContentFailure { #expect(failure.code == .limitExceeded && failure.resource?.metric == "workUnits") }
        #expect(parent.snapshot().spent[.sourceBytes,default:0] == 0)
        #expect(parent.snapshot().primary?.code == .limitExceeded)
        _ = await session.abort()
    }

    @Test func PUBLIC_SESSION_017_idleFinalCleanupIsCachedAndStopsReads() async throws {
        let budget = try sessionBudget(), opening = try await sessionOpening([48],budget:budget)
        let (session,_) = try actualSession(opening,budget:budget)
        let first = try await session.abortFinal(), second = try await session.abortFinal()
        #expect(first.state == .completed && second.state == first.state)
        #expect(first.primaryFailure == nil && second.primaryFailure == nil)
        #expect(first.cleanupFailure == nil && second.cleanupFailure == nil)
        do { _ = try await session.next(); Issue.record("read after final cleanup") }
        catch let failure as ContentFailure { #expect(failure.code == .sourceSessionAborted) }
    }

    @Test func PUBLIC_SESSION_018_completedObservationNeedsNoCleanup() async throws {
        let budget = try sessionBudget(), opening = try await sessionOpening([48],budget:budget)
        let (session,_) = try actualSession(opening,budget:budget)
        _ = try await session.next(); _ = try await session.next()
        _ = try await session.finishObservation()
        let first = try await session.abortFinal(), second = try await session.abortFinal()
        #expect(first.state == .notRequired && second.state == .notRequired)
        #expect(first.primaryFailure == nil && first.cleanupFailure == nil)
    }

    @Test func PUBLIC_SESSION_019_finalCleanupRetainsOriginalFailure() async throws {
        let budget = try sessionBudget(), opening = try await sessionOpening(Array("null x".utf8),budget:budget)
        let (session,_) = try actualSession(opening,budget:budget)
        var cause: ContentFailure?
        do { _ = try await session.next(); Issue.record("malformed source accepted") }
        catch let failure as ContentFailure { cause = failure }
        let original = try #require(cause)
        let first = try await session.abortFinal(), second = try await session.abortFinal()
        #expect(first.state == .completed && second.state == .completed)
        #expect(first.primaryFailure?.code == original.code && first.primaryFailure?.sequence == original.sequence)
        #expect(second.primaryFailure?.sequence == original.sequence)
    }

    @Test func PUBLIC_SESSION_020_finalCleanupWaitsForInFlightSessionOperation() async throws {
        let budget = try sessionBudget(), opening = try await sessionOpening([48],budget:budget), pause = SessionPause()
        let (session,bridge) = try actualSession(opening,budget:budget)
        await bridge._setAfterNext { await pause.pause() }
        let pending = Task { try await session.next() }
        await pause.wait()
        let cleanup = Task { try await session.abortFinal() }
        await opening.coordinator._waitForFinalWaiters(1)
        #expect(budget.snapshot().primary == nil)
        await pause.resume()
        do { _ = try await pending.value; Issue.record("late read escaped") }
        catch let failure as ContentFailure { #expect(failure.code == .sourceSessionAborted) }
        let final = try await cleanup.value
        #expect(final.state == .completed && final.primaryFailure == nil)
    }

    @Test func PUBLIC_SESSION_021_finalCleanupWaitsForUnpublishedFinish() async throws {
        let budget = try sessionBudget(), opening = try await sessionOpening([48],budget:budget), pause = SessionPause()
        let (session,_) = try actualSession(opening,budget:budget)
        _ = try await session.next(); _ = try await session.next()
        await session._setAfterObservation { await pause.pause() }
        let pending = Task { try await session.finishObservation() }
        await pause.wait()
        let cleanup = Task { try await session.abortFinal() }
        await opening.coordinator._waitForFinalWaiters(1)
        await pause.resume()
        do { _ = try await pending.value; Issue.record("late finish escaped") }
        catch let failure as ContentFailure { #expect(failure.code == .sourceSessionAborted) }
        let final = try await cleanup.value
        #expect(final.state == .completed && final.primaryFailure == nil)
    }

    @Test func PUBLIC_SESSION_022_finalCleanupRetainsCancellationSignal() async throws {
        let budget = try sessionBudget(), opening = try await sessionOpening([48],budget:budget)
        let (session,_) = try actualSession(opening,budget:budget)
        let cause = budget.observe(.cancelled,phase:.acquisition,signal:.sigterm)
        let first = try await session.abortFinal(), second = try await session.abortFinal()
        #expect(first.state == .completed && second.state == .completed)
        #expect(first.primaryFailure?.code == .cancelled && first.primaryFailure?.signal == .sigterm)
        #expect(second.primaryFailure?.sequence == cause.sequence)
    }

    @Test func PUBLIC_SESSION_023_headerRejectsForeignSelectionForSameAttempt() async throws {
        // A separately admitted registration must not be substituted into an
        // existing authorized attempt, even if its configuration is identical.
        for sameConfiguration in [false, true] {
            let budget = try sessionBudget(), opening = try await sessionOpening([48],budget:budget)
            let original = try #require(opening.header)
            let registration = sameConfiguration ? original.registration : try ContentJSONDecoder.memoryDocumentRegistration(
                name:"foreign",configurationRevision:Array(repeating:9,count:32))
            let foreign = try ContentSourceRegistry(registrations:[registration]).admitSelection(registration,budget:budget)
            do {
                _ = try ContentSourceHeader.registeredMemory(attempt:opening.attempt,selection:foreign,budget:budget)
                Issue.record("foreign selection issued a header for an authorized attempt")
            } catch let failure as ContentFailure { #expect(failure.code == .evidenceMismatch) }
            #expect(budget.snapshot().primary?.code == .evidenceMismatch)
            #expect(budget.snapshot().spent[.sourceBytes,default:0] == 0)
            #expect(original.registration == ContentJSONDecoder.memoryDocumentRegistration)
            _ = await opening.coordinator.abort()
        }
    }

    @Test func PUBLIC_SESSION_024_abortDoesNotReportCompletedDuringOuterRead() async throws {
        let budget = try sessionBudget(), opening = try await sessionOpening([48],budget:budget), pause = SessionPause()
        let (session,bridge) = try actualSession(opening,budget:budget)
        await bridge._setAfterNext { await pause.pause() }
        let read = Task { try await session.next() }
        await pause.wait()
        let report = await session.abort()
        #expect(report.state == .pending && report.primaryFailure == nil)
        let repeated = await session.abort()
        #expect(repeated.state == .pending && repeated.primaryFailure == nil)
        let cleanup = Task { try await session.abortFinal() }
        await opening.coordinator._waitForFinalWaiters(1)
        await pause.resume()
        do { _ = try await read.value; Issue.record("aborted read published a record") }
        catch let failure as ContentFailure { #expect(failure.code == .sourceSessionAborted) }
        let final = try await cleanup.value
        #expect(final.state == .completed && final.primaryFailure == nil)
    }

    @Test func PUBLIC_SESSION_025_abortDoesNotReportNotRequiredDuringOuterFinish() async throws {
        let budget = try sessionBudget(), opening = try await sessionOpening([48],budget:budget), pause = SessionPause()
        let (session,_) = try actualSession(opening,budget:budget)
        _ = try await session.next(); _ = try await session.next()
        await session._setAfterObservation { await pause.pause() }
        let finish = Task { try await session.finishObservation() }
        await pause.wait()
        let cause = budget.observe(.cancelled,phase:.acquisition,signal:.sigterm)
        let report = await session.abort()
        #expect(report.state == .pending)
        #expect(report.primaryFailure?.sequence == cause.sequence && report.primaryFailure?.signal == .sigterm)
        await pause.resume()
        do { _ = try await finish.value; Issue.record("aborted finish published an observation") }
        catch let failure as ContentFailure { #expect(failure.sequence == cause.sequence && failure.signal == .sigterm) }
    }

    @Test func PUBLIC_SESSION_026_finalTimeoutRetainsOuterWorkAndOriginalCause() async throws {
        let budget = try sessionBudget(), opening = try await sessionOpening([48],budget:budget), pause = SessionPause()
        let (session,bridge) = try actualSession(opening,budget:budget)
        await bridge._setAfterNext { await pause.pause() }
        let read = Task { try await session.next() }
        await pause.wait()
        let cause = budget.observe(.cancelled,phase:.acquisition,signal:.sigterm)
        let cleanup = Task { try await session.abortFinal() }
        await opening.coordinator._waitForFinalWaiters(1)
        let timedOut = try await cleanup.value
        #expect(timedOut.state == .timedOut && timedOut.primaryFailure?.sequence == cause.sequence)
        #expect(timedOut.primaryFailure?.signal == .sigterm && timedOut.cleanupFailure?.code == .deadlineExceeded)
        #expect(budget.snapshot().controlState == .quarantined)
        #expect(budget.snapshot().live[.nativeWorkers,default:0] == 0 && budget.snapshot().live[.queuedOperations,default:0] == 0)
        let repeated = try await session.abortFinal()
        #expect(repeated.state == .timedOut && repeated.primaryFailure?.sequence == cause.sequence)
        await pause.resume()
        do { _ = try await read.value; Issue.record("late cancelled read escaped") }
        catch let failure as ContentFailure { #expect(failure.sequence == cause.sequence && failure.signal == .sigterm) }
        await opening.coordinator._waitForOwnedCleanupReturn()
        #expect(budget.snapshot().controlState == .quiescent)
        let final = try await session.abortFinal()
        #expect(final.state == .timedOut && final.primaryFailure?.sequence == cause.sequence)
    }

    @Test func PUBLIC_SESSION_027_concurrentFinalCallersWaitForSameOuterOperation() async throws {
        let budget = try sessionBudget(), opening = try await sessionOpening([48],budget:budget), pause = SessionPause()
        let (session,bridge) = try actualSession(opening,budget:budget)
        await bridge._setAfterNext { await pause.pause() }
        let read = Task { try await session.next() }
        await pause.wait()
        let first = Task { try await session.abortFinal() }
        let second = Task { try await session.abortFinal() }
        await opening.coordinator._waitForFinalWaiters(2)
        await pause.resume()
        do { _ = try await read.value; Issue.record("late read escaped") }
        catch let failure as ContentFailure { #expect(failure.code == .sourceSessionAborted) }
        let a = try await first.value, b = try await second.value
        #expect(a.state == .completed && b.state == .completed && budget.snapshot().controlState == .quiescent)
    }

    @Test func PUBLIC_SESSION_028_finalWaiterCapDoesNotInterruptOuterCleanup() async throws {
        let budget = try sessionBudget(), opening = try await sessionOpening([48],budget:budget), pause = SessionPause()
        let (session,bridge) = try actualSession(opening,budget:budget)
        await bridge._setAfterNext { await pause.pause() }
        let read = Task { try await session.next() }
        await pause.wait()
        let callers = (0..<16).map { _ in Task { try await session.abortFinal() } }
        await opening.coordinator._waitForFinalWaiters(16)
        do { _ = try await session.abortFinal(); Issue.record("excess final waiter admitted") }
        catch let failure as ContentFailure { #expect(failure.code == .concurrentSourceOperation && failure.phase == .cleanup) }
        await pause.resume()
        do { _ = try await read.value; Issue.record("late read escaped") }
        catch let failure as ContentFailure { #expect(failure.code == .sourceSessionAborted) }
        for caller in callers { #expect(try await caller.value.state == .completed) }
        #expect(budget.snapshot().controlState == .quiescent)
    }

    @Test func PUBLIC_SESSION_029_outerOwnerRetainsItsOwnLedgerLease() throws {
        let budget = try sessionBudget(), notified = Mutex(false)
        var outer: _ContentSourceOuterOperation? = try .init(budget:budget)
        let live = budget.snapshot().live[.retainedBytes,default:0]
        #expect(live == 384)
        outer!.begin()
        outer!.notifyWhenReturned { notified.withLock { $0 = true } }
        budget.close()
        #expect(budget.snapshot().live[.retainedBytes,default:0] == live)
        outer!.returned()
        #expect(notified.withLock { $0 })
        #expect(budget.snapshot().live[.retainedBytes,default:0] == live)
        outer = nil
        #expect(budget.snapshot().live[.retainedBytes,default:0] == 0)
    }
}
