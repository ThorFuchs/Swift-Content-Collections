import ContentCollectionsCore

/// Package-only transport for a concrete, registered acquisition owner.
/// The observation is not a public envelope or permission to seal.
package protocol _ContentSourceSessionObservation: Sendable {
    func verify(header: ContentSourceHeader, budget: _ContentBudgetLedger) throws
}
package protocol _ContentSourceSessionDriver: Sendable {
    func claim(header: ContentSourceHeader, budget: _ContentBudgetLedger) throws
    func next() async throws -> ContentSourceRecord?
    func finishObservation() async throws -> any _ContentSourceSessionObservation
    func abort() async -> ContentCleanupReport
    func abortFinal() async throws -> ContentCleanupReport
    func abortFinal(waitingFor outer: _ContentSourceOuterOperation, startedAt: ContinuousClock.Instant) async throws -> ContentCleanupReport
}
extension _ContentSourceSessionDriver {
    /// Existing private drivers without a real outer-work handoff must refuse
    /// concurrent final cleanup instead of claiming a final report.
    package func abortFinal(waitingFor outer: _ContentSourceOuterOperation, startedAt: ContinuousClock.Instant) async throws -> ContentCleanupReport {
        throw ContentFailure(code:.concurrentSourceOperation,phase:.cleanup)
    }
}

/// Single-owner, demand-driven access to provisional source records. This
/// initial memory profile has no public opening or public completion method:
/// only a future qualified coordinator can issue the completed envelope.
public actor ContentSourceSession {
    private enum State { case ready, reading, exhausted, finishing, finished, aborted, failed(ContentFailure) }
    private var state: State = .ready
    private var operationInFlight = false
    private let driver: any _ContentSourceSessionDriver
    private let budget: _ContentBudgetLedger
    private let region: _ContentResidentRegion
    private let outerOperation: _ContentSourceOuterOperation
    #if DEBUG
    private var afterObservation: (@Sendable () async -> Void)?
    package func _setAfterObservation(_ hook: (@Sendable () async -> Void)?) { afterObservation = hook }
    #endif
    /// Header facts are provisional and cannot certify source completion.
    nonisolated public let header: ContentSourceHeader

    package init(header: ContentSourceHeader, driver: any _ContentSourceSessionDriver,
                 budget: _ContentBudgetLedger) throws {
        let region = try _ContentResidentRegion.admit(bytes:512,lifetime:.init(onRelease:{}),budget:budget)
        // The coordinator can retain the outer-operation tracker after the
        // session dies, so it must own a separate real ledger lease.
        let outerOperation = try _ContentSourceOuterOperation(budget:budget)
        try driver.claim(header:header,budget:budget)
        try region.check(budget:budget); try budget.checkCancellation()
        self.header = header; self.driver = driver; self.budget = budget; self.region = region
        self.outerOperation = outerOperation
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
        default: throw budget.snapshot().primary ?? ContentFailure(code:.sourceSessionAborted,phase:.acquisition)
        }
    }
    /// Pull one provisional record, or nil only after the declared scope has
    /// reached actual decoder and extractor exhaustion. No envelope is issued.
    public func next() async throws -> ContentSourceRecord? {
        switch state {
        case .ready: break
        case .reading,.finishing: throw ContentFailure(code:.concurrentSourceOperation,phase:.acquisition)
        case .exhausted:
            do { try region.check(budget:budget); try budget.charge(.workUnits,amount:1); try budget.checkCancellation(); return nil }
            catch {
                let failure = map(error); state = .failed(failure); operationInFlight = true; outerOperation.begin()
                defer { operationInFlight = false; outerOperation.returned() }
                _ = await driver.abort(); throw failure
            }
        case .finished: throw ContentFailure(code:.sourceSessionFinished,phase:.acquisition)
        case .aborted: throw budget.snapshot().primary ?? ContentFailure(code:.sourceSessionAborted,phase:.acquisition)
        case .failed(let failure): throw failure
        }
        state = .reading; operationInFlight = true; outerOperation.begin()
        defer { operationInFlight = false; outerOperation.returned() }
        do {
            try check(true); try budget.charge(.operations,amount:1); try budget.charge(.workUnits,amount:1)
            let record = try await driver.next(); try check(true)
            if let record, record.attemptID != header.attemptID { throw budget.observe(.evidenceMismatch,phase:.acquisition) }
            try check(true); state = record == nil ? .exhausted : .ready
            return record
        } catch {
            if case .aborted = state { throw budget.snapshot().primary ?? ContentFailure(code:.sourceSessionAborted,phase:.acquisition) }
            if case .failed(let failure) = state { throw failure }
            let failure = map(error); state = .failed(failure); _ = await driver.abort(); throw failure
        }
    }
    /// Internal terminal handoff only. It cannot issue or imply a public source
    /// envelope without the missing build/plan and policy-bound issuer.
    package func finishObservation() async throws -> any _ContentSourceSessionObservation {
        switch state {
        case .ready:
            do { try region.check(budget:budget); try budget.checkCancellation() }
            catch {
                let failure = map(error); state = .failed(failure); operationInFlight = true; outerOperation.begin()
                defer { operationInFlight = false; outerOperation.returned() }
                _ = await driver.abort(); throw failure
            }
            throw ContentFailure(code:.sourceNotExhausted,phase:.acquisition)
        case .reading,.finishing: throw ContentFailure(code:.concurrentSourceOperation,phase:.acquisition)
        case .exhausted: break
        case .finished: throw ContentFailure(code:.sourceSessionFinished,phase:.acquisition)
        case .aborted: throw budget.snapshot().primary ?? ContentFailure(code:.sourceSessionAborted,phase:.acquisition)
        case .failed(let failure): throw failure
        }
        state = .finishing; operationInFlight = true; outerOperation.begin()
        defer { operationInFlight = false; outerOperation.returned() }
        do {
            try check(false); try budget.charge(.operations,amount:1); try budget.charge(.workUnits,amount:1)
            let observation = try await driver.finishObservation(); try check(false)
            #if DEBUG
            if let hook = afterObservation { await hook(); try check(false) }
            #endif
            try observation.verify(header:header,budget:budget); try check(false)
            state = .finished; return observation
        } catch {
            if case .aborted = state { throw budget.snapshot().primary ?? ContentFailure(code:.sourceSessionAborted,phase:.acquisition) }
            if case .failed(let failure) = state { throw failure }
            let failure = map(error); state = .failed(failure); _ = await driver.abort(); throw failure
        }
    }
    /// Provisional package-only cleanup; public final/cached cleanup remains a
    /// separate contract and must not be inferred from this snapshot.
    @discardableResult package func abort() async -> ContentCleanupReport {
        switch state {
        case .finished,.aborted,.failed: break
        case .ready,.reading,.exhausted,.finishing:
            if let failure = budget.snapshot().primary { state = .failed(failure) } else { state = .aborted }
        }
        let report = await driver.abort()
        // The driver may finish cleanup before the session's suspended read or
        // finish actually returns. Its terminal-looking snapshot is not yet a
        // truthful disposition for the enclosing session.
        return operationInFlight ? report.pendingForOuterOperation() : report
    }

    /// Private build-stopping cleanup. The actual driver owns the deadline,
    /// bounded waiters and cached report, including the enclosing operation.
    /// This does not yet expose the public abort(reason) contract.
    @discardableResult package func abortFinal() async throws -> ContentCleanupReport {
        let startedAt = ContinuousClock.now
        let pendingOuter = operationInFlight
        switch state {
        case .finished,.aborted,.failed: break
        case .ready,.reading,.exhausted,.finishing:
            if let failure = budget.snapshot().primary { state = .failed(failure) } else { state = .aborted }
        }
        if pendingOuter { return try await driver.abortFinal(waitingFor:outerOperation,startedAt:startedAt) }
        return try await driver.abortFinal()
    }
}
