import ContentCollectionsCore
import Synchronization

/// One session's in-flight ownership, observed by its actual cleanup owner.
/// No notification runs under the mutex. This is not a native worker token or
/// a public completion/report issuer.
package final class _ContentSourceOuterOperation: Sendable {
    private struct State: Sendable {
        var pending = false
        var onReturn: (@Sendable () -> Void)?
    }
    private let state = Mutex(State())
    private let region: _ContentResidentRegion

    package init(budget: _ContentBudgetLedger) throws {
        region = try _ContentResidentRegion.admit(bytes:256,lifetime:.init(onRelease:{}),budget:budget)
    }
    package func begin() {
        state.withLock { value in
            precondition(!value.pending && value.onReturn == nil)
            value.pending = true
        }
    }
    package func returned() {
        let notify = state.withLock { value -> (@Sendable () -> Void)? in
            precondition(value.pending)
            value.pending = false
            let notify = value.onReturn; value.onReturn = nil
            return notify
        }
        notify?()
    }
    package var pending: Bool { state.withLock { $0.pending } }
    /// Registration and the pending check are atomic. If work already returned,
    /// the caller must immediately recheck progress itself.
    package func notifyWhenReturned(_ notify: @escaping @Sendable () -> Void) {
        state.withLock { value in
            if value.pending && value.onReturn == nil { value.onReturn = notify }
        }
    }
}
