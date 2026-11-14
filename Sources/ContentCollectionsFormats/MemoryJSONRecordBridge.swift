import ContentCollectionsCore
import ContentCollectionsAcquisition
import Synchronization

/// Exclusive, authorized bridge from the real memory coordinator to the public
/// provisional record carrier. Its finish result is still private coverage,
/// not a public session or an eligible source envelope.
package actor _ContentMemoryJSONRecordBridge: _ContentSourceSessionDriver {
    private enum State { case ready, reading, exhausted, finishing, finished, aborted, failed(ContentFailure) }
    private var state: State = .ready
    private let opening: _ContentRegisteredMemoryJSONOpening
    nonisolated private let header: ContentSourceHeader
    nonisolated private let budget: _ContentBudgetLedger
    nonisolated private let region: _ContentResidentRegion
    nonisolated private let sessionClaimed = Mutex(false)
    #if DEBUG
    private var afterNext: (@Sendable () async -> Void)?
    package func _setAfterNext(_ hook: (@Sendable () async -> Void)?) { afterNext = hook }
    #endif

    package init(opening: _ContentRegisteredMemoryJSONOpening, budget: _ContentBudgetLedger) throws {
        let region = try _ContentResidentRegion.admit(bytes:512,lifetime:.init(onRelease:{}),budget:budget)
        let header = try opening.claimRecordBridge(budget:budget)
        try region.check(budget:budget); try budget.checkCancellation()
        self.opening = opening; self.header = header; self.budget = budget; self.region = region
    }
    nonisolated package func claim(header actual: ContentSourceHeader, budget receiving: _ContentBudgetLedger) throws {
        guard receiving === budget, actual.attemptID == header.attemptID else {
            throw receiving.observe(.evidenceMismatch,phase:.admission)
        }
        try region.check(budget:receiving); try receiving.checkCancellation()
        let accepted = sessionClaimed.withLock { claimed in
            if claimed { return false }; claimed = true; return true
        }
        guard accepted else { throw ContentFailure(code:.concurrentSourceOperation,phase:.admission) }
        try receiving.checkCancellation()
    }
    private func map(_ error: Error) -> ContentFailure {
        if let f = error as? ContentFailure { return budget.forward(f) }
        if let f = error as? ContentBudgetFailure { return budget.forward(f.failure) }
        if error is CancellationError { return budget.observe(.cancelled,phase:.acquisition) }
        return budget.observe(.upstreamFailure,phase:.acquisition)
    }
    private func check(_ reading: Bool) throws {
        switch state {
        case .reading where reading, .finishing where !reading:
            try region.check(budget:budget); try budget.checkCancellation()
        case .failed(let failure): throw failure
        default: throw ContentFailure(code:.sourceSessionAborted,phase:.acquisition)
        }
    }
    package func next() async throws -> ContentSourceRecord? {
        switch state {
        case .ready: break
        case .reading,.finishing: throw ContentFailure(code:.concurrentSourceOperation,phase:.acquisition)
        case .exhausted:
            do { try region.check(budget:budget); try budget.charge(.workUnits,amount:1); try budget.checkCancellation(); return nil }
            catch { let failure = map(error); state = .failed(failure); _ = await opening.coordinator.abort(); throw failure }
        case .finished: throw ContentFailure(code:.sourceSessionFinished,phase:.acquisition)
        case .aborted: throw ContentFailure(code:.sourceSessionAborted,phase:.acquisition)
        case .failed(let failure): throw failure
        }
        state = .reading
        do {
            try check(true); try budget.charge(.operations,amount:1); try budget.charge(.workUnits,amount:1)
            let result = try await opening.coordinator.next()
            try check(true)
            #if DEBUG
            if let hook = afterNext { await hook(); try check(true) }
            #endif
            guard let result else { state = .exhausted; return nil }
            let record = try ContentSourceRecord.registeredMemory(header:header,attempt:opening.attempt,owner:result,budget:budget)
            try check(true); state = .ready; return record
        } catch {
            if case .aborted = state { throw budget.snapshot().primary ?? ContentFailure(code:.sourceSessionAborted,phase:.acquisition) }
            if case .failed(let failure) = state { throw failure }
            let failure = map(error); state = .failed(failure); _ = await opening.coordinator.abort(); throw failure
        }
    }
    package func finish() async throws -> _ContentMemoryJSONRootCoverage {
        switch state {
        case .ready: throw ContentFailure(code:.sourceNotExhausted,phase:.acquisition)
        case .reading,.finishing: throw ContentFailure(code:.concurrentSourceOperation,phase:.acquisition)
        case .exhausted: break
        case .finished: throw ContentFailure(code:.sourceSessionFinished,phase:.acquisition)
        case .aborted: throw ContentFailure(code:.sourceSessionAborted,phase:.acquisition)
        case .failed(let failure): throw failure
        }
        state = .finishing
        do {
            try check(false); try budget.charge(.operations,amount:1); try budget.charge(.workUnits,amount:1)
            let coverage = try await opening.coordinator.finish(); try check(false)
            state = .finished; return coverage
        } catch {
            if case .aborted = state { throw budget.snapshot().primary ?? ContentFailure(code:.sourceSessionAborted,phase:.acquisition) }
            if case .failed(let failure) = state { throw failure }
            let failure = map(error); state = .failed(failure); _ = await opening.coordinator.abort(); throw failure
        }
    }
    package func finishObservation() async throws -> any _ContentSourceSessionObservation {
        let coverage = try await finish()
        try region.check(budget:budget); try budget.checkCancellation()
        return try _ContentMemoryJSONSourceObservation.validate(coverage:coverage,header:header,budget:budget)
    }
    @discardableResult package func abort() async -> ContentCleanupReport {
        switch state {
        case .finished,.aborted,.failed: break
        case .ready,.reading,.exhausted,.finishing:
            if let failure = budget.snapshot().primary { state = .failed(failure) } else { state = .aborted }
        }
        return await opening.coordinator.abort()
    }

    /// Build-stopping final cleanup remains owned by the real coordinator.
    /// This is an internal handoff, not a public source completion report.
    @discardableResult package func abortFinal() async throws -> ContentCleanupReport {
        switch state {
        case .finished,.aborted,.failed: break
        case .ready,.reading,.exhausted,.finishing:
            if let failure = budget.snapshot().primary { state = .failed(failure) } else { state = .aborted }
        }
        return try await opening.coordinator.abortFinal()
    }

    @discardableResult package func abortFinal(waitingFor outer: _ContentSourceOuterOperation,
                                               startedAt: ContinuousClock.Instant) async throws -> ContentCleanupReport {
        switch state {
        case .finished,.aborted,.failed: break
        case .ready,.reading,.exhausted,.finishing:
            if let failure = budget.snapshot().primary { state = .failed(failure) } else { state = .aborted }
        }
        return try await opening.coordinator.abortFinal(waitingFor:outer,startedAt:startedAt)
    }
}
