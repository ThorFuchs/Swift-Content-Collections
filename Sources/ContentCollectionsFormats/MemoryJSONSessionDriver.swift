import ContentCollectionsCore
import ContentCollectionsAcquisition
import Synchronization

/// The actual private memory JSON route. Its terminal value is validated from
/// the one record emitted by this driver, not from a caller-provided report.
package actor _ContentMemoryJSONSessionDriver: _ContentMemorySessionDriver {
    package typealias Record = _ContentMemoryJSONRootRecord
    package typealias Completion = _ContentMemoryJSONRootCoverage
    private enum State { case ready, reading, yielded, draining, exhausted, finishing, finished, aborted, failed(ContentFailure) }
    private var state: State = .ready
    private var record: Record?
    #if DEBUG
    private var beforeAbort: (@Sendable () async -> Void)?
    package func _setBeforeAbort(_ hook: (@Sendable () async -> Void)?) { beforeAbort = hook }
    #endif
    private let extractor: _ContentMemoryJSONRootExtractor
    nonisolated private let claimed = Mutex(false)
    nonisolated private let budget: _ContentBudgetLedger
    nonisolated private let region: _ContentResidentRegion
    private let accountRecords: Bool
    package init(attempt: _ContentMemorySourceAttempt, budget: _ContentBudgetLedger, registration: _ContentMemoryJSONRegistry? = nil,
                 accountSession: Bool = false) throws {
        self.budget = budget
        self.accountRecords = accountSession
        try attempt.check(budget:budget); try registration?.check(budget:budget)
        region = try _ContentResidentRegion.admit(bytes:1024,lifetime:.init(onRelease:{}),budget:budget)
        if accountSession { try budget.charge(.stages,amount:1) } // actual extractor stage
        extractor = try _ContentMemoryJSONRootExtractor(attempt:attempt,budget:budget,registration:registration,accountStages:accountSession)
        try region.check(budget:budget); try budget.checkCancellation()
    }
    nonisolated package func claim(budget receiving: _ContentBudgetLedger) throws {
        guard receiving === budget else { throw receiving.observe(.evidenceMismatch,phase:.acquisition) }
        try region.check(budget:receiving); try receiving.checkCancellation()
        let didClaim = claimed.withLock { value in
            if value { return false }
            value = true; return true
        }
        guard didClaim else { throw ContentFailure(code:.concurrentSourceOperation,phase:.acquisition) }
    }
    private func map(_ error: Error) -> ContentFailure {
        if let f = error as? ContentFailure { return budget.forward(f) }
        if let f = error as? ContentBudgetFailure { return budget.forward(f.failure) }
        if error is CancellationError { return budget.observe(.cancelled,phase:.acquisition) }
        return budget.observe(.upstreamFailure,phase:.acquisition)
    }
    private func check(_ expected: State) throws {
        switch (state,expected) {
        case (.reading,.reading),(.draining,.draining),(.finishing,.finishing):
            try region.check(budget:budget); try budget.checkCancellation()
        case (.failed(let cause),_): throw cause
        default: throw ContentFailure(code:.sourceSessionAborted,phase:.acquisition)
        }
    }
    package func next() async throws -> Record? {
        let first: Bool
        switch state {
        case .ready: first = true; state = .reading
        case .yielded: first = false; state = .draining
        case .reading,.draining,.finishing: throw ContentFailure(code:.concurrentSourceOperation,phase:.acquisition)
        case .exhausted:
            do { try region.check(budget:budget); try budget.checkCancellation(); try budget.charge(.workUnits,amount:1); return nil }
            catch { let cause = map(error); state = .failed(cause); throw cause }
        case .finished: throw ContentFailure(code:.sourceSessionFinished,phase:.acquisition)
        case .aborted: throw ContentFailure(code:.sourceSessionAborted,phase:.acquisition)
        case .failed(let cause): throw cause
        }
        let expected: State = first ? .reading : .draining
        do {
            try check(expected); try budget.charge(.operations,amount:1); try budget.charge(.workUnits,amount:1)
            let value = try await extractor.next(); try check(expected)
            if first {
                guard let value else { throw budget.observe(.incompleteSourceInput,phase:.acquisition) }
                if accountRecords { try budget.charge(.records,amount:1); try check(expected) }
                record = value; state = .yielded; return value
            }
            guard value == nil else { throw budget.observe(.invalidSourceReport,phase:.acquisition) }
            state = .exhausted; return nil
        } catch {
            if case .aborted = state { throw ContentFailure(code:.sourceSessionAborted,phase:.acquisition) }
            if case .failed(let cause) = state { throw cause }
            let cause = map(error); state = .failed(cause); record = nil; await extractor.abort(); throw cause
        }
    }
    package func finish() async throws -> Completion {
        switch state {
        case .ready,.yielded: throw ContentFailure(code:.sourceNotExhausted,phase:.acquisition)
        case .reading,.draining,.finishing: throw ContentFailure(code:.concurrentSourceOperation,phase:.acquisition)
        case .finished: throw ContentFailure(code:.sourceSessionFinished,phase:.acquisition)
        case .aborted: throw ContentFailure(code:.sourceSessionAborted,phase:.acquisition)
        case .failed(let cause): throw cause
        case .exhausted: break
        }
        guard let record else { throw budget.observe(.accountingFailure,phase:.acquisition) }
        state = .finishing
        do {
            try check(.finishing); try budget.charge(.operations,amount:1); try budget.charge(.workUnits,amount:1)
            let completion = try await extractor.finish(); try check(.finishing)
            let coverage = try Completion.validate(completion:completion,record:record,budget:budget)
            try check(.finishing); self.record = nil; state = .finished; return coverage
        } catch {
            if case .aborted = state { throw ContentFailure(code:.sourceSessionAborted,phase:.acquisition) }
            if case .failed(let cause) = state { throw cause }
            let cause = map(error); state = .failed(cause); self.record = nil; await extractor.abort(); throw cause
        }
    }
    package func abort() async {
        switch state {
        case .finished,.aborted: return
        case .failed: record = nil; await extractor.abort()
        case .ready,.reading,.yielded,.draining,.exhausted,.finishing:
            if let cause = budget.snapshot().primary { state = .failed(cause) } else { state = .aborted }
            record = nil
            #if DEBUG
            if let hook = beforeAbort { await hook() }
            #endif
            await extractor.abort()
        }
    }
}
