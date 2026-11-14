import ContentCollectionsCore
import Synchronization

/// Request visible to the trusted host callback. It contains configuration and
/// the real attempt identity, but neither bytes nor permission to access them.
package struct _ContentMemoryAuthorizationRequest: Sendable {
    package let sourceID: ContentSourceID
    package let attemptID: ContentSourceAttemptID
    package let registration: ContentSourceRegistry.Registration
    package let maximumInputBytes: UInt64
    package let maximumUnitBytes: UInt64
    package let hashesInput: Bool
    package let consistency: ContentSourceSpecification.ConsistencyRequirement
}

/// Private, single-use authority, issued only after the trusted callback
/// succeeds. It is not a source report or a public general-purpose grant.
package final class _ContentMemoryHostPermit: Sendable {
    private let prepared: _ContentPreparedMemoryAttempt
    private let selection: _ContentAdmittedSourceRegistration
    private let region: _ContentResidentRegion
    private let budget: _ContentBudgetLedger
    private let consumed = Mutex(false)
    package var attemptID: ContentSourceAttemptID { prepared.attemptID }
    fileprivate init(prepared: _ContentPreparedMemoryAttempt, selection: _ContentAdmittedSourceRegistration,
                     region: _ContentResidentRegion, budget: _ContentBudgetLedger) {
        self.prepared = prepared; self.selection = selection; self.region = region; self.budget = budget
    }
    package func consume(selection actual: _ContentAdmittedSourceRegistration,
                             budget receiving: _ContentBudgetLedger) throws -> _ContentPreparedMemoryAttempt {
        guard receiving === budget, actual === selection else { throw receiving.observe(.evidenceMismatch,phase:.admission) }
        try selection.check(budget:receiving); try prepared.check(budget:receiving); try region.check(budget:receiving)
        let accepted = consumed.withLock { state in
            if state { return false }; state = true; return true
        }
        guard accepted else { throw ContentFailure(code:.concurrentSourceOperation,phase:.admission) }
        try receiving.checkCancellation()
        return prepared
    }
}

/// Serializes the actual host decision without holding a lock over host code.
/// A failed or cancelled decision never issues a permit and cannot be retried.
package actor _ContentMemoryHostAuthorization {
    private enum State { case ready, authorizing, finished }
    private var state: State = .ready
    private let prepared: _ContentPreparedMemoryAttempt
    private let selection: _ContentAdmittedSourceRegistration
    private let budget: _ContentBudgetLedger
    #if DEBUG
    private var afterAuthorization: (@Sendable () async -> Void)?
    package func _setAfterAuthorization(_ hook: (@Sendable () async -> Void)?) { afterAuthorization = hook }
    #endif
    package init(prepared: _ContentPreparedMemoryAttempt, selection: _ContentAdmittedSourceRegistration,
                 budget: _ContentBudgetLedger) throws {
        try selection.check(budget:budget); try prepared.check(budget:budget)
        self.prepared = prepared; self.selection = selection; self.budget = budget
    }
    package func authorize(_ host: @Sendable (_ContentMemoryAuthorizationRequest) async throws -> Void) async throws -> _ContentMemoryHostPermit {
        guard case .ready = state else { throw ContentFailure(code:.concurrentSourceOperation,phase:.admission) }
        state = .authorizing
        defer { state = .finished }
        do {
            try prepared.check(budget:budget); try selection.check(budget:budget)
            let request = _ContentMemoryAuthorizationRequest(sourceID:prepared.sourceID,attemptID:prepared.attemptID,
                registration:selection.retainedRegistration,maximumInputBytes:prepared.maximumInputBytes,
                maximumUnitBytes:prepared.maximumUnitBytes,hashesInput:prepared.hashBytes,consistency:prepared.consistency)
            try await host(request)
            try prepared.check(budget:budget); try selection.check(budget:budget)
            let region = try _ContentResidentRegion.admit(bytes:512,lifetime:.init(onRelease:{}),budget:budget)
            try budget.checkCancellation()
            return .init(prepared:prepared,selection:selection,region:region,budget:budget)
        } catch {
            if let f = error as? ContentFailure { throw budget.forward(f) }
            if let f = error as? ContentBudgetFailure { throw budget.forward(f.failure) }
            if error is CancellationError { throw budget.observe(.cancelled,phase:.admission) }
            throw budget.observe(.upstreamFailure,phase:.admission)
        }
    }
    /// Invoke the public host port with the admitted values, not a caller's
    /// unverified configuration or a reusable caller-supplied report.
    package func authorize(using authorizer: any ContentSourceAuthorizer) async throws -> ContentSourceGrant {
        let permit = try await authorize { request in
            let specification = try ContentSourceSpecification(sourceID:request.sourceID,registration:request.registration,
                maximumInputBytes:request.maximumInputBytes,maximumUnitBytes:request.maximumUnitBytes,
                hashesInput:request.hashesInput,consistency:request.consistency)
            let decision = try await authorizer.authorize(specification:specification,attemptID:request.attemptID)
            try Task.checkCancellation()
            switch decision {
            case .allow: return
            case .deny: throw ContentFailure(code:.sourcePermissionDenied,phase:.admission)
            }
        }
        // The actor may suspend across the inner authorization call. Do not
        // publish the public wrapper if cancellation arrived on that boundary.
        #if DEBUG
        if let hook = afterAuthorization { await hook() }
        #endif
        try budget.checkCancellation()
        return .init(permit:permit)
    }
}
