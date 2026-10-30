import ContentCollectionsCore

/// A bounded observation of cleanup for an Acquisition source operation.
/// Pending is provisional; this carrier does not itself certify a source.
public struct ContentCleanupReport: Sendable {
    public let state: ContentOperationDisposition.Cleanup
    public let primaryFailure: ContentFailure?
    private let region: _ContentResidentRegion
    fileprivate init(state: ContentOperationDisposition.Cleanup, primaryFailure: ContentFailure?, region: _ContentResidentRegion) {
        self.state = state; self.primaryFailure = primaryFailure; self.region = region
    }
}

/// Package-only typed route. Trusted implementation owners supply the actual
/// driver; this protocol and its values are not public source evidence.
package protocol _ContentMemorySessionDriver: Sendable {
    associatedtype Record: Sendable
    associatedtype Completion: Sendable
    func claim(budget: _ContentBudgetLedger) throws
    func next() async throws -> Record?
    func finish() async throws -> Completion
    func abort() async
}

/// Acquisition-owned exclusion and cancellation boundary over one private
/// memory route. It does not issue a public session or source envelope.
package actor _ContentMemorySourceCoordinator<Driver: _ContentMemorySessionDriver> {
    private enum State { case ready, reading, exhausted, finishing, finished, aborted, failed(ContentFailure) }
    private var state: State = .ready
    private var operationInFlight = false
    private var cleanupStarted = false
    private var cleanupReturned = false
    private let driver: Driver
    private let budget: _ContentBudgetLedger
    private let region: _ContentResidentRegion
    #if DEBUG
    private var afterRead: (@Sendable () async -> Void)?
    private var afterFinish: (@Sendable () async -> Void)?
    package func _setAfterRead(_ hook: (@Sendable () async -> Void)?) { afterRead = hook }
    package func _setAfterFinish(_ hook: (@Sendable () async -> Void)?) { afterFinish = hook }
    #endif
    package init(driver: Driver, budget: _ContentBudgetLedger) throws {
        self.driver = driver; self.budget = budget
        try driver.claim(budget:budget)
        region = try _ContentResidentRegion.admit(bytes:1024,lifetime:.init(onRelease:{}),budget:budget)
        try region.check(budget:budget); try budget.checkCancellation()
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
        case .failed(let cause): throw cause
        default: throw ContentFailure(code:.sourceSessionAborted,phase:.acquisition)
        }
    }
    package func next() async throws -> Driver.Record? {
        switch state {
        case .reading,.finishing: throw ContentFailure(code:.concurrentSourceOperation,phase:.acquisition)
        case .finished: throw ContentFailure(code:.sourceSessionFinished,phase:.acquisition)
        case .aborted: throw ContentFailure(code:.sourceSessionAborted,phase:.acquisition)
        case .failed(let cause): throw cause
        case .exhausted:
            do { try region.check(budget:budget); try budget.checkCancellation(); try budget.charge(.workUnits,amount:1); return nil }
            catch { let cause = map(error); state = .failed(cause); throw cause }
        case .ready: break
        }
        state = .reading; operationInFlight = true
        defer { operationInFlight = false }
        do {
            try check(true); try budget.charge(.operations,amount:1); try budget.charge(.workUnits,amount:1)
            let record = try await driver.next(); try check(true)
            #if DEBUG
            if let hook = afterRead { await hook(); try check(true) }
            #endif
            state = record == nil ? .exhausted : .ready
            return record
        } catch {
            if case .aborted = state { throw ContentFailure(code:.sourceSessionAborted,phase:.acquisition) }
            if case .failed(let cause) = state { throw cause }
            let cause = map(error); state = .failed(cause); await abortDriverOnce(); throw cause
        }
    }
    package func finish() async throws -> Driver.Completion {
        switch state {
        case .ready: throw ContentFailure(code:.sourceNotExhausted,phase:.acquisition)
        case .reading,.finishing: throw ContentFailure(code:.concurrentSourceOperation,phase:.acquisition)
        case .finished: throw ContentFailure(code:.sourceSessionFinished,phase:.acquisition)
        case .aborted: throw ContentFailure(code:.sourceSessionAborted,phase:.acquisition)
        case .failed(let cause): throw cause
        case .exhausted: break
        }
        state = .finishing; operationInFlight = true
        defer { operationInFlight = false }
        do {
            try check(false); try budget.charge(.operations,amount:1); try budget.charge(.workUnits,amount:1)
            let completion = try await driver.finish(); try check(false)
            #if DEBUG
            if let hook = afterFinish { await hook(); try check(false) }
            #endif
            state = .finished; return completion
        } catch {
            if case .aborted = state { throw ContentFailure(code:.sourceSessionAborted,phase:.acquisition) }
            if case .failed(let cause) = state { throw cause }
            let cause = map(error); state = .failed(cause); await abortDriverOnce(); throw cause
        }
    }
    private func abortDriverOnce() async {
        guard !cleanupStarted else { return }
        cleanupStarted = true
        await driver.abort()
        cleanupReturned = true
    }
    private func cleanupReport(_ status: ContentOperationDisposition.Cleanup) -> ContentCleanupReport {
        .init(state:status,primaryFailure:budget.snapshot().primary,region:region)
    }
    /// A pending snapshot is not a terminal cleanup report. In-flight work
    /// retains its actual owners until it returns; repeated calls never reissue
    /// driver abort. Full deadline/quarantine reporting remains a later gate.
    @discardableResult package func abort() async -> ContentCleanupReport {
        switch state {
        case .finished: return cleanupReport(.notRequired)
        case .aborted,.failed: break
        case .ready,.reading,.exhausted,.finishing:
            if let cause = budget.snapshot().primary { state = .failed(cause) } else { state = .aborted }
        }
        await abortDriverOnce()
        return cleanupReport(cleanupReturned && !operationInFlight ? .completed : .pending)
    }
}
