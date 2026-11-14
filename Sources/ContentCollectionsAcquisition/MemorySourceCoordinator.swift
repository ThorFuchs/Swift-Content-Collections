import ContentCollectionsCore

/// A bounded observation of cleanup for an Acquisition source operation.
/// Pending is provisional; this carrier does not itself certify a source.
public struct ContentCleanupReport: Sendable {
    public let state: ContentOperationDisposition.Cleanup
    public let primaryFailure: ContentFailure?
    public let cleanupFailure: ContentFailure?
    public let droppedSecondaryCount: UInt64
    private let region: _ContentResidentRegion
    fileprivate init(state: ContentOperationDisposition.Cleanup, primaryFailure: ContentFailure?,
                     cleanupFailure: ContentFailure?, droppedSecondaryCount: UInt64, region: _ContentResidentRegion) {
        self.state = state; self.primaryFailure = primaryFailure; self.cleanupFailure = cleanupFailure
        self.droppedSecondaryCount = droppedSecondaryCount; self.region = region
    }
    /// An outer owner can still hold work after the inner coordinator returns.
    /// Only downgrade a success-like snapshot; retain actual failure details
    /// and the existing report's real lease. This is never a terminal report.
    package func pendingForOuterOperation() -> Self {
        switch state {
        case .completed, .notRequired:
            return .init(state:.pending,primaryFailure:primaryFailure,cleanupFailure:cleanupFailure,
                         droppedSecondaryCount:droppedSecondaryCount,region:region)
        default: return self
        }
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
    private var finalCleanupStarted = false
    private var finalReport: ContentCleanupReport?
    private var cleanupBudget: _ContentCleanupBudget?
    private var deadlineTask: Task<Void,Never>?
    private var finalWaiters: [CheckedContinuation<ContentCleanupReport,Never>] = []
    private var outerOperation: _ContentSourceOuterOperation?
    private var outerPending: Bool { outerOperation?.pending ?? false }
    private static var maximumFinalWaiters: Int { 16 }
    private let cleanupRegion: _ContentResidentRegion
    private let cleanupMilliseconds: UInt64
    private let driver: Driver
    private let budget: _ContentBudgetLedger
    private let region: _ContentResidentRegion
    #if DEBUG
    private var afterRead: (@Sendable () async -> Void)?
    private var afterFinish: (@Sendable () async -> Void)?
    private var drainWaiter: CheckedContinuation<Void,Never>?
    private var countWaiter: (Int, CheckedContinuation<Void,Never>)?
    package func _waitForOwnedCleanupReturn() async {
        cleanupProgress()
        if cleanupReturned && !operationInFlight && !outerPending { return }
        await withCheckedContinuation { drainWaiter = $0 }
    }
    package func _waitForFinalWaiters(_ count: Int) async {
        if finalWaiters.count >= count { return }
        await withCheckedContinuation { countWaiter = (count,$0) }
    }
    package func _setAfterRead(_ hook: (@Sendable () async -> Void)?) { afterRead = hook }
    package func _setAfterFinish(_ hook: (@Sendable () async -> Void)?) { afterFinish = hook }
    #endif
    package init(driver: Driver, budget: _ContentBudgetLedger) throws {
        self.driver = driver; self.budget = budget
        try driver.claim(budget:budget)
        region = try _ContentResidentRegion.admit(bytes:1024,lifetime:.init(onRelease:{}),budget:budget)
        cleanupRegion = try _ContentResidentRegion.admit(bytes:8192,lifetime:.init(onRelease:{}),budget:budget)
        cleanupMilliseconds = ContentOperationalPolicy.defaults(for:.cleanup).deadlineMilliseconds
        try region.check(budget:budget); try cleanupRegion.check(budget:budget); try budget.checkCancellation()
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
        defer { operationInFlight = false; cleanupProgress() }
        do {
            try check(true); try budget.charge(.operations,amount:1); try budget.charge(.workUnits,amount:1)
            let record = try await driver.next(); try check(true)
            #if DEBUG
            if let hook = afterRead { await hook(); try check(true) }
            #endif
            state = record == nil ? .exhausted : .ready
            return record
        } catch {
            if case .aborted = state {
                if let cause = budget.snapshot().primary { throw cause }
                throw ContentFailure(code:.sourceSessionAborted,phase:.acquisition)
            }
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
        defer { operationInFlight = false; cleanupProgress() }
        do {
            try check(false); try budget.charge(.operations,amount:1); try budget.charge(.workUnits,amount:1)
            let completion = try await driver.finish(); try check(false)
            #if DEBUG
            if let hook = afterFinish { await hook(); try check(false) }
            #endif
            state = .finished; return completion
        } catch {
            if case .aborted = state {
                if let cause = budget.snapshot().primary { throw cause }
                throw ContentFailure(code:.sourceSessionAborted,phase:.acquisition)
            }
            if case .failed(let cause) = state { throw cause }
            let cause = map(error); state = .failed(cause); await abortDriverOnce(); throw cause
        }
    }
    private func abortDriverOnce() async {
        guard !cleanupStarted else { return }
        cleanupStarted = true
        await driver.abort()
        cleanupReturned = true
        cleanupProgress()
    }
    private func cleanupReport(_ status: ContentOperationDisposition.Cleanup) -> ContentCleanupReport {
        let snapshot = budget.snapshot()
        let failures = snapshot.secondary.reversed()
        let secondary = failures.first { $0.phase == .cleanup && ($0.code == .deadlineExceeded || $0.code == .cleanupFailed) }
        let cleanupFailure = secondary ?? (snapshot.primary?.phase == .cleanup ? snapshot.primary : nil)
        return .init(state:status,primaryFailure:snapshot.primary,cleanupFailure:cleanupFailure,
                     droppedSecondaryCount:snapshot.droppedSecondaryCount,region:cleanupRegion)
    }
    private func publishFinal(_ status: ContentOperationDisposition.Cleanup) {
        guard finalReport == nil else { return }
        let report = cleanupReport(status)
        finalReport = report
        deadlineTask?.cancel(); deadlineTask = nil
        let waiters = finalWaiters; finalWaiters.removeAll(keepingCapacity:false)
        for waiter in waiters { waiter.resume(returning:report) }
    }
    private func cleanupProgress() {
        guard finalCleanupStarted else { return }
        if cleanupReturned && !operationInFlight && !outerPending {
            if finalReport != nil {
                cleanupBudget?.ownedWorkReturned()
                outerOperation = nil
                #if DEBUG
                drainWaiter?.resume(); drainWaiter = nil
                #endif
                return
            }
            guard let cleanupBudget else { publishFinal(.failed); return }
            publishFinal(cleanupBudget.finish(.completed,pendingNative:false))
            outerOperation = nil
        }
    }
    private func cleanupTimedOut() {
        guard finalCleanupStarted, finalReport == nil, let cleanupBudget else { return }
        let pending = !cleanupReturned || operationInFlight || outerPending
        let status = cleanupBudget.finish(.timedOut,pendingNative:false,pendingOwnedWork:pending)
        publishFinal(status)
    }
    /// Build-stopping finite memory cleanup. The shared Core ledger is moved to
    /// cleanup, so this private route is not a per-branch cancellation API.
    /// At most 16 admitted callers wait; excess callers fail without creating
    /// another task. The cached terminal report never changes after timeout.
    package func abortFinal(waitingFor outer: _ContentSourceOuterOperation? = nil,
                            startedAt: ContinuousClock.Instant? = nil) async throws -> ContentCleanupReport {
        if let finalReport {
            if let outer, outer.pending {
                guard let existing = outerOperation, existing === outer else {
                    throw ContentFailure(code:.concurrentSourceOperation,phase:.cleanup)
                }
            }
            return finalReport
        }
        if let outer {
            if let existing = outerOperation, existing !== outer {
                throw ContentFailure(code:.concurrentSourceOperation,phase:.cleanup)
            }
            if outerOperation == nil {
                outerOperation = outer
                outer.notifyWhenReturned { [weak self] in
                    Task { await self?.outerDidReturn() }
                }
            }
        }
        if !finalCleanupStarted, case .finished = state, !outerPending { let report = cleanupReport(.notRequired); finalReport = report; return report }
        if !finalCleanupStarted {
            let innerFinished: Bool
            if case .finished = state { innerFinished = true } else { innerFinished = false }
            switch state {
            case .ready,.reading,.exhausted,.finishing:
                if let cause = budget.snapshot().primary { state = .failed(cause) } else { state = .aborted }
            case .aborted,.failed,.finished: break
            }
            finalCleanupStarted = true
            if innerFinished { cleanupStarted = true; cleanupReturned = true }
            do {
                let start = startedAt ?? ContinuousClock.now
                let cleanup = try budget.beginCleanup(at:start)
                cleanupBudget = cleanup
                try cleanup.charge(.operations,amount:1)
                let deadline = start.advanced(by:.milliseconds(Int64(cleanupMilliseconds)))
                deadlineTask = Task { [weak self] in
                    do { try await ContinuousClock().sleep(until:deadline) } catch { return }
                    await self?.cleanupTimedOut()
                }
                if !cleanupStarted { Task { await self.abortDriverOnce() } }
                cleanupProgress()
            } catch {
                if let failure = error as? ContentFailure { _ = budget.forward(failure) }
                else if let failure = error as? ContentBudgetFailure { _ = budget.forward(failure.failure) }
                else { _ = budget.observe(.cleanupFailed,phase:.cleanup) }
                if !cleanupStarted { Task { await self.abortDriverOnce() } }
                if let cleanupBudget {
                    let status = cleanupBudget.finish(.failed,pendingNative:false,
                                                      pendingOwnedWork:!cleanupReturned || operationInFlight || outerPending)
                    publishFinal(status)
                } else { publishFinal(.failed) }
            }
        }
        if let finalReport { return finalReport }
        guard finalWaiters.count < Self.maximumFinalWaiters else {
            throw ContentFailure(code:.concurrentSourceOperation,phase:.cleanup)
        }
        do { try cleanupBudget?.charge(.operations,amount:1) }
        catch {
            if cleanupBudget?.snapshot().primary?.code == .deadlineExceeded { cleanupTimedOut() }
            else if let cleanupBudget {
                let status = cleanupBudget.finish(.failed,pendingNative:false,
                                                  pendingOwnedWork:!cleanupReturned || operationInFlight || outerPending)
                publishFinal(status)
            }
            if let finalReport { return finalReport }
            throw error
        }
        return await withCheckedContinuation { continuation in
            finalWaiters.append(continuation)
            #if DEBUG
            if let (count,waiter) = countWaiter, finalWaiters.count >= count { countWaiter = nil; waiter.resume() }
            #endif
        }
    }
    private func outerDidReturn() { cleanupProgress() }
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
