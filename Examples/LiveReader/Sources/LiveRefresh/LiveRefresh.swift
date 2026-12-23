import Synchronization

public enum RefreshReason: String, Sendable, CaseIterable {
    /// The source reported another revision.
    case revision
    /// The host asked, for instance after a change of a file or a permission.
    case request
    /// The time of the policy has passed.
    case timer
    /// The revisions could not be observed. Something may have been missed.
    case observationFailed
}

public struct RefreshPolicy: Sendable {
    /// The longest time without a refresh after a success; nil for none. It limits how long a change stays unnoticed
    /// that nobody signals, such as a withdrawn permission.
    public var maximumAge: Duration?
    /// The wait after the first failure. It doubles with each further one, up to `longestRetry`.
    public var firstRetry: Duration
    public var longestRetry: Duration

    public init(maximumAge: Duration? = .seconds(60), firstRetry: Duration = .milliseconds(200), longestRetry: Duration = .seconds(30)) {
        self.maximumAge = maximumAge; self.firstRetry = firstRetry; self.longestRetry = longestRetry
    }

    public func delay(afterFailures failures: Int) -> Duration? {
        guard failures > 0 else { return maximumAge }
        var delay = firstRetry
        for _ in 1..<failures where delay < longestRetry { delay *= 2 }
        return min(delay, longestRetry)
    }
}

/// One finished refresh.
public struct RefreshReport: Sendable, Equatable {
    /// Counts from 1 for each `run()`.
    public let number: Int
    /// Everything that was signalled since the refresh before.
    public let reasons: Set<RefreshReason>
    public let succeeded: Bool

    public init(number: Int, reasons: Set<RefreshReason>, succeeded: Bool) {
        self.number = number; self.reasons = reasons; self.succeeded = succeeded
    }
}

/// Decides when to refresh. What a refresh reads, checks and activates is not its concern.
///
/// A signal is only a reason to look. It carries no state: several signals become one refresh, and the refresh reads
/// whatever is current by then. So a signal that was merged, came late or arrived twice does no harm. A signal that
/// never came is made up for by the timer of `RefreshPolicy`.
///
/// Refreshes run one after another. `run()` owns all work; when it returns, nothing is left running.
public final class LiveRefresh<Revisions: AsyncSequence & Sendable>: Sendable {
    private struct State {
        var pending: Set<RefreshReason> = []
        var wake: AsyncStream<Void>.Continuation?
    }

    private let revisions: Revisions, policy: RefreshPolicy
    private let sleep: @Sendable (Duration) async throws -> Void
    private let refresh: @Sendable () async -> Bool
    private let report: @Sendable (RefreshReport) async -> Void
    private let state = Mutex(State())

    /// - Parameters:
    ///   - revisions: An element for each new revision, the current one first. It is iterated again after an error.
    ///   - sleep: Waits for a time and throws if it is cancelled. Tests replace it.
    ///   - refresh: Returns whether the newest state could be activated.
    ///   - report: Called after each refresh; the next one waits for it.
    public init(following revisions: Revisions, policy: RefreshPolicy = RefreshPolicy(),
                sleep: @escaping @Sendable (Duration) async throws -> Void = { try await Task.sleep(for: $0) },
                refresh: @escaping @Sendable () async -> Bool, report: @escaping @Sendable (RefreshReport) async -> Void = { _ in }) {
        self.revisions = revisions; self.policy = policy; self.sleep = sleep; self.refresh = refresh; self.report = report
    }

    /// Asks for a refresh. If one is running, another follows it, because the running one may have read too early.
    public func check() { signal(.request) }

    /// Refreshes until the task is cancelled or the revisions end. Call it from one task at a time.
    public func run() async {
        let (wakes, wake) = AsyncStream.makeStream(of: Void.self, bufferingPolicy: .bufferingNewest(1))
        state.withLock {
            $0.wake = wake
            if !$0.pending.isEmpty { wake.yield() }
        }
        await withTaskGroup(of: Void.self) { group in
            group.addTask { await self.observe() }
            group.addTask { await self.follow(wakes) }
            await group.next()
            group.cancelAll()
        }
        state.withLock { $0.wake = nil }
    }

    private func signal(_ reason: RefreshReason) {
        state.withLock {
            $0.pending.insert(reason)
            $0.wake?.yield()
        }
    }

    private func observe() async {
        var failures = 0
        while !Task.isCancelled {
            do {
                for try await _ in revisions {
                    failures = 0
                    signal(.revision)
                }
                return
            } catch {
                if Task.isCancelled { return }
                failures += 1
                signal(.observationFailed)
                do { try await sleep(policy.delay(afterFailures: failures) ?? policy.longestRetry) } catch { return }
            }
        }
    }

    private func follow(_ wakes: AsyncStream<Void>) async {
        var number = 0, failures = 0
        var timer: Task<Void, Never>?
        for await _ in wakes {
            let reasons = state.withLock { state in
                defer { state.pending = [] }
                return state.pending
            }
            if reasons.isEmpty { continue }
            timer?.cancel()
            let succeeded = await refresh()
            if Task.isCancelled { break }
            number += 1
            failures = succeeded ? 0 : failures + 1
            await report(RefreshReport(number: number, reasons: reasons, succeeded: succeeded))
            if let delay = policy.delay(afterFailures: failures) {
                timer = Task { [sleep] in
                    do { try await sleep(delay) } catch { return }
                    if !Task.isCancelled { self.signal(.timer) }
                }
            }
        }
        timer?.cancel()
        await timer?.value
    }
}
