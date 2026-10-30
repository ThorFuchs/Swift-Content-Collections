import Synchronization
import JSON

// Adapter revision scc-json-parse-report-v1, selected public JSON accounting v1.
// The nonce is an unexported invocation identity, not caller report data.
private final class ParseInvocation: Sendable {
    let options: JSONLimits
    init(options: JSONLimits) { self.options = options }
}
private final class SchemaReportInvocation: Sendable {
    let role: _ContentSchemaReportRole
    init(_ role: _ContentSchemaReportRole) { self.role = role }
}
package enum _ContentSchemaReportRole: Sendable {
    case compilation, evaluation, inspection
    var domain: JSONOperationDomain {
        switch self { case .compilation: .schemaCompilation; case .evaluation: .schemaEvaluation; case .inspection: .core }
    }
}
package enum _ContentSchemaReportChallenge { case none, wrongVersion, wrongDomain, foreignInvocation, overReport, duplicate }
internal enum _ContentParseChallenge { case none, wrongVersion, wrongDomain, foreignInvocation, overReport, duplicate, cancelAtSiblingBoundary }

// One synchronization domain per host-admitted operation. No global/task-local authority.
// Node and handle fields marked below are accessed only while this domain is locked.
private struct BudgetHealth {
    var primary: ContentFailure?
    var secondary: [ContentFailure] = []
    var nextSequence: UInt64 = 1
    var dropped: UInt64 = 0
    var overflow = false
    var sequenceExhausted = false
    let observationCap: Int
    var control: ContentBudgetSnapshot.ControlState = .admitted

    mutating func observe(_ code: ContentFailureCode, phase: ContentOperationPhase,
                          resource: ContentFailure.Resource? = nil, signal: ContentFailure.Signal? = nil) -> ContentFailure {
        if sequenceExhausted {
            if dropped < UInt64.max { dropped += 1 }; overflow = true
            return primary!
        }
        let exhausted = nextSequence == UInt64.max
        let failure = ContentFailure(code: exhausted ? .counterOverflow : code, phase: phase, sequence: nextSequence,
                                     resource: exhausted ? nil : resource, signal: exhausted ? nil : signal)
        if !exhausted { nextSequence += 1 } else { overflow = true; sequenceExhausted = true }
        if primary == nil { primary = failure }
        else if secondary.count < observationCap - 1 { secondary.append(failure) }
        else if dropped < UInt64.max { dropped += 1 } else { overflow = true }
        if control == .admitted || control == .running { control = .stopping }
        return primary!
    }
}
private final class BudgetDomain: Sendable {
    let health: Mutex<BudgetHealth>
    init(observationCap: Int) { health = Mutex(BudgetHealth(observationCap: observationCap)) }
}
private final class BudgetNode: @unchecked Sendable {
    let parent: BudgetNode?
    let caps: [ContentBudgetMetric: UInt64]
    let depth: UInt64
    // The parent-issued region follows this node, including descendant/lease aliases.
    let topology: ContentBudgetLease?
    // Protected by BudgetDomain.health, including all ancestors.
    var spent: [ContentBudgetMetric: UInt64] = [:]
    var pending: [ContentBudgetMetric: UInt64] = [:]
    var live: [ContentBudgetMetric: UInt64] = [:]
    var peaks: [ContentBudgetMetric: UInt64] = [:]
    var closed = false
    init(parent: BudgetNode?, caps: [ContentBudgetMetric: UInt64], topology: ContentBudgetLease? = nil) {
        self.parent = parent; self.caps = caps; self.topology = topology
        depth = (parent?.depth ?? 0) + 1
        if parent != nil {
            live[.retainedBytes] = _ContentBudgetLedger.topologyNodeBytes
            peaks[.retainedBytes] = _ContentBudgetLedger.topologyNodeBytes
        }
    }
}

// A restartable, fixed-state walk. Never materialize proportional scratch under
// the domain lock. Admission bounds the complete chain to maximumScopeDepth.
private struct BudgetAncestors: Sequence {
    let first: BudgetNode
    struct Iterator: IteratorProtocol {
        var current: BudgetNode?
        mutating func next() -> BudgetNode? {
            guard let result = current else { return nil }
            current = result.parent; return result
        }
    }
    func makeIterator() -> Iterator { Iterator(current: first) }
}

/// Shared implementation helper for the executing owners. It is not a public root factory.
package final class _ContentBudgetLedger: ContentBudgetContext, Sendable {
    package static let accountingProfile = "scc-budget-ledger-v2"
    package static let topologyNodeBytes: UInt64 = 8192
    package static let maximumScopeDepth: UInt64 = 128
    private let domain: BudgetDomain
    private let node: BudgetNode
    private let start: ContinuousClock.Instant
    private let deadline: ContinuousClock.Instant
    private let deadlineMilliseconds: UInt64
    package let cancellationQuantum: UInt64
    private let phase: ContentOperationPhase
    private let cleanupPolicy: ContentOperationalPolicy?

    package init(policy: ContentOperationalPolicy, phase: ContentOperationPhase,
                 start: ContinuousClock.Instant = .now) {
        domain = BudgetDomain(observationCap: Int(policy.caps[.diagnosticObservations]!))
        node = BudgetNode(parent: nil, caps: policy.caps)
        self.start = start; deadlineMilliseconds = policy.deadlineMilliseconds; cancellationQuantum = policy.cancellationQuantum
        deadline = start.advanced(by: .milliseconds(Int64(policy.deadlineMilliseconds))); self.phase = phase
        cleanupPolicy = try! .defaults(for: .cleanup).tightened(cancellationQuantum: policy.cancellationQuantum)
    }
    private init(cleanupPolicy policy: ContentOperationalPolicy, start: ContinuousClock.Instant) {
        domain = BudgetDomain(observationCap: Int(policy.caps[.diagnosticObservations]!))
        node = BudgetNode(parent: nil, caps: policy.caps)
        self.start = start; deadlineMilliseconds = policy.deadlineMilliseconds; cancellationQuantum = policy.cancellationQuantum
        deadline = start.advanced(by: .milliseconds(Int64(policy.deadlineMilliseconds)))
        phase = .cleanup; cleanupPolicy = nil
    }
    private init(parent: _ContentBudgetLedger, caps: [ContentBudgetMetric: UInt64], deadlineMilliseconds: UInt64?, cancellationQuantum: UInt64?, topology: ContentBudgetLease) {
        domain = parent.domain; node = BudgetNode(parent: parent.node, caps: caps, topology: topology)
        start = parent.start
        self.deadlineMilliseconds = min(deadlineMilliseconds ?? parent.deadlineMilliseconds, parent.deadlineMilliseconds)
        deadline = min(parent.deadline, start.advanced(by: .milliseconds(Int64(self.deadlineMilliseconds))))
        let quantum = min(cancellationQuantum ?? parent.cancellationQuantum, parent.cancellationQuantum)
        self.cancellationQuantum = quantum
        phase = parent.phase
        cleanupPolicy = parent.cleanupPolicy.map { try! $0.tightened(cancellationQuantum: quantum) }
    }
    private func ancestors() -> BudgetAncestors { BudgetAncestors(first: node) }
    /// No callback, native call, allocation of caller-controlled size or suspension under lock.
    private func check(_ health: inout BudgetHealth, at now: ContinuousClock.Instant = .now) throws {
        if let primary = health.primary { throw primary }
        if phase != .cleanup && Task.isCancelled { throw health.observe(.cancelled, phase: phase) }
        if now >= deadline {
            let components = start.duration(to: now).components
            let milliseconds = UInt64(exactly: components.seconds).flatMap { seconds -> UInt64? in
                let (whole, overflow) = seconds.multipliedReportingOverflow(by: 1000)
                guard !overflow else { return nil }
                let fractional = UInt64(max(0, components.attoseconds) / 1_000_000_000_000_000)
                let (value, moreOverflow) = whole.addingReportingOverflow(fractional)
                return moreOverflow ? nil : value
            }
            throw health.observe(.deadlineExceeded, phase: phase, resource: .init(deadlineMilliseconds: deadlineMilliseconds, elapsedMilliseconds: milliseconds))
        }
        if ancestors().contains(where: { $0.closed }) { throw health.observe(.readScopeClosed, phase: phase) }
        guard health.control == .admitted || health.control == .running else { throw health.observe(.readScopeClosed, phase: phase) }
        health.control = .running
    }
    private func reject(_ health: inout BudgetHealth, metric: ContentBudgetMetric, limit: UInt64, attempted: UInt64?, overflow: Bool) -> ContentFailure {
        health.observe(overflow ? .counterOverflow : .limitExceeded, phase: phase,
                       resource: .init(metric: metric, limit: limit, attempted: attempted, overflow: overflow))
    }
    private func checkAddition(_ amount: UInt64, used: UInt64, pending: UInt64, metric: ContentBudgetMetric,
                               cap: UInt64, health: inout BudgetHealth) throws {
        let (current, firstOverflow) = used.addingReportingOverflow(pending)
        let (attempted, secondOverflow) = current.addingReportingOverflow(amount)
        guard !firstOverflow && !secondOverflow else {
            throw reject(&health, metric: metric, limit: cap, attempted: nil, overflow: true)
        }
        guard attempted <= cap else { throw reject(&health, metric: metric, limit: cap, attempted: attempted, overflow: false) }
    }
    package func charge(_ metric: ContentBudgetMetric, amount: UInt64) throws {
        try domain.health.withLock { health in
            try check(&health)
            guard metric.kind == .cumulative else { throw health.observe(.accountingFailure, phase: phase) }
            let nodes = ancestors()
            for n in nodes {
                try checkAddition(amount, used: n.spent[metric, default: 0], pending: n.pending[metric, default: 0],
                                  metric: metric, cap: n.caps[metric]!, health: &health)
            }
            for n in nodes { n.spent[metric, default: 0] += amount }
        }
    }
    package func reserve(_ metric: ContentBudgetMetric, amount: UInt64) throws -> ContentBudgetLease {
        try domain.health.withLock { health in
            try check(&health)
            guard metric.kind == .live else { throw health.observe(.accountingFailure, phase: phase) }
            guard Int(exactly: amount) != nil else {
                throw reject(&health, metric: metric, limit: UInt64(Int.max), attempted: amount, overflow: false)
            }
            let nodes = ancestors()
            for n in nodes {
                try checkAddition(amount, used: n.live[metric, default: 0], pending: 0,
                                  metric: metric, cap: n.caps[metric]!, health: &health)
            }
            for n in nodes {
                n.live[metric, default: 0] += amount
                n.peaks[metric] = max(n.peaks[metric, default: 0], n.live[metric, default: 0])
            }
            return ContentBudgetLease(ledger: self, metric: metric, amount: amount)
        }
    }
    package func checkCancellation() throws { try domain.health.withLock { try check(&$0) } }
    // Deterministic clock observation seam on the actual checkpoint path.
    package func checkpoint(at now: ContinuousClock.Instant) throws { try domain.health.withLock { try check(&$0, at: now) } }
    package func scoped(_ caps: [ContentBudgetMetric: UInt64]) throws -> any ContentBudgetContext { try child(caps) }
    package func child(_ caps: [ContentBudgetMetric: UInt64], deadlineMilliseconds: UInt64? = nil, cancellationQuantum: UInt64? = nil) throws -> _ContentBudgetLedger {
        try childImpl(caps, deadlineMilliseconds: deadlineMilliseconds, cancellationQuantum: cancellationQuantum)
    }
    #if DEBUG
    internal func _challengeChildBeforePublication(_ beforePublication: @escaping () -> Void) throws -> _ContentBudgetLedger {
        try childImpl([:], beforePublication: beforePublication)
    }
    #endif
    private func childImpl(_ caps: [ContentBudgetMetric: UInt64], deadlineMilliseconds: UInt64? = nil,
                           cancellationQuantum: UInt64? = nil, beforePublication: (() -> Void)? = nil) throws -> _ContentBudgetLedger {
        // Immutable, closed-roster caps are copied only after admission and
        // outside the lock. The fixed bootstrap root is trusted host control;
        // every descendant owns a separately admitted logical metadata region.
        let topology = try domain.health.withLock { health in
            try check(&health)
            if let deadlineMilliseconds, deadlineMilliseconds == 0 || deadlineMilliseconds > UInt64(Int64.max) {
                throw health.observe(.invalidOperationalPolicy, phase: phase)
            }
            if let cancellationQuantum, !(1...1024).contains(cancellationQuantum) {
                throw health.observe(.invalidOperationalPolicy, phase: phase)
            }
            guard node.depth < Self.maximumScopeDepth else {
                // A private control-depth cap is not a Content JSON depth metric.
                throw health.observe(.limitExceeded, phase: phase)
            }
            let childLiveCap = min(caps[.retainedBytes] ?? node.caps[.retainedBytes]!, node.caps[.retainedBytes]!)
            try checkAddition(Self.topologyNodeBytes, used: 0, pending: 0, metric: .retainedBytes,
                              cap: childLiveCap, health: &health)
            // One atomic multi-metric admission. A refusal advances no counter.
            for n in ancestors() {
                try checkAddition(node.depth, used: n.spent[.workUnits, default: 0], pending: n.pending[.workUnits, default: 0],
                                  metric: .workUnits, cap: n.caps[.workUnits]!, health: &health)
                try checkAddition(1, used: n.spent[.operations, default: 0], pending: n.pending[.operations, default: 0],
                                  metric: .operations, cap: n.caps[.operations]!, health: &health)
                try checkAddition(Self.topologyNodeBytes, used: n.live[.retainedBytes, default: 0], pending: 0,
                                  metric: .retainedBytes, cap: n.caps[.retainedBytes]!, health: &health)
            }
            for n in ancestors() {
                n.spent[.workUnits, default: 0] += node.depth
                n.spent[.operations, default: 0] += 1
                n.live[.retainedBytes, default: 0] += Self.topologyNodeBytes
                n.peaks[.retainedBytes] = max(n.peaks[.retainedBytes, default: 0], n.live[.retainedBytes]!)
            }
            return ContentBudgetLease(ledger: self, metric: .retainedBytes, amount: Self.topologyNodeBytes)
        }
        var effective = node.caps
        for metric in ContentBudgetMetric.allCases {
            if let requested = caps[metric] { effective[metric] = min(requested, effective[metric]!) }
        }
        let result = _ContentBudgetLedger(parent: self, caps: effective,
                                         deadlineMilliseconds: deadlineMilliseconds, cancellationQuantum: cancellationQuantum, topology: topology)
        #if DEBUG
        beforePublication?() // Real allocated/admitted node, outside every lock.
        #endif
        try result.checkCancellation() // Never expose a newly stopped context.
        return result
    }
    package func beginAllowance(_ caps: [ContentBudgetMetric: UInt64]) throws -> ContentBudgetAllowance {
        try domain.health.withLock { health in
            try check(&health)
            guard !caps.isEmpty, caps.keys.allSatisfy({ $0.kind == .cumulative }) else {
                throw health.observe(.accountingFailure, phase: phase)
            }
            let nodes = ancestors()
            // Stable metric order; a failed multi-metric admission mutates no usage counter.
            for metric in ContentBudgetMetric.allCases {
                guard let amount = caps[metric] else { continue }
                for n in nodes {
                    try checkAddition(amount, used: n.spent[metric, default: 0], pending: n.pending[metric, default: 0],
                                      metric: metric, cap: n.caps[metric]!, health: &health)
                }
            }
            for n in nodes { for (metric, amount) in caps { n.pending[metric, default: 0] += amount } }
            return ContentBudgetAllowance(ledger: self, caps: caps)
        }
    }
    /// Atomic ancestor sizing/admission for a private unreported call. This is
    /// escrow plus live ownership only, never settlement by caller statistics.
    package func admitUnreportedCall(work: UInt64, numeric: UInt64?, live: UInt64,
                                    minimumWork: UInt64 = 1, minimumLive: UInt64 = 1) throws -> _ContentUnreportedCall {
        try domain.health.withLock { health in
            try check(&health)
            guard work > 0, live > 0, minimumWork > 0, minimumWork <= work,
                  minimumLive > 0, minimumLive <= live, Int(exactly: live) != nil,
                  numeric == nil || numeric! > 0 else { throw health.observe(.invalidOperationalPolicy, phase: phase) }
            let nodes = ancestors()
            func available(_ metric: ContentBudgetMetric, live: Bool = false) -> UInt64 {
                var result = UInt64.max
                for n in nodes {
                    let amount = live ? n.caps[metric]! - n.live[metric, default: 0]
                        : n.caps[metric]! - n.spent[metric, default: 0] - n.pending[metric, default: 0]
                    result = min(result, amount)
                }
                return result
            }
            let effectiveWork = min(work, available(.workUnits))
            let effectiveNumeric = numeric.map { min($0, available(.numericWorkUnits)) }
            let effectiveLive = min(live, available(.retainedBytes, live: true))
            for (metric, amount, minimum) in [(ContentBudgetMetric.workUnits, effectiveWork, minimumWork),
                                               (.numericWorkUnits, effectiveNumeric ?? 1, 1),
                                               (.retainedBytes, effectiveLive, minimumLive)] where amount < minimum {
                throw reject(&health, metric: metric, limit: amount, attempted: minimum, overflow: false)
            }
            var caps: [ContentBudgetMetric: UInt64] = [.workUnits: effectiveWork]
            if let effectiveNumeric { caps[.numericWorkUnits] = effectiveNumeric }
            for n in nodes {
                for (metric, amount) in caps { n.pending[metric, default: 0] += amount }
                n.live[.retainedBytes, default: 0] += effectiveLive
                n.peaks[.retainedBytes] = max(n.peaks[.retainedBytes, default: 0], n.live[.retainedBytes]!)
            }
            return _ContentUnreportedCall(work: effectiveWork, numeric: effectiveNumeric, live: effectiveLive,
                allowance: ContentBudgetAllowance(ledger: self, caps: caps),
                retention: ContentBudgetLease(ledger: self, metric: .retainedBytes, amount: effectiveLive))
        }
    }
    package func snapshot() -> ContentBudgetSnapshot {
        domain.health.withLock { health in
            ContentBudgetSnapshot(spent: node.spent, pending: node.pending, live: node.live, peaks: node.peaks,
                                  primary: health.primary, secondary: health.secondary, droppedSecondaryCount: health.dropped,
                                  secondaryOverflow: health.overflow, closed: node.closed, controlState: health.control,
                                  caps: node.caps, deadlineMilliseconds: deadlineMilliseconds, accountingProfile: Self.accountingProfile, cancellationQuantum: cancellationQuantum)
        }
    }
    package func close() { domain.health.withLock { _ in node.closed = true } }
    #if DEBUG
    internal func _challengeSequenceExhaustion() {
        domain.health.withLock { health in health.nextSequence = UInt64.max - 1 }
    }
    #endif
    package func beginCleanup(at now: ContinuousClock.Instant = .now) throws -> _ContentCleanupBudget {
        guard let cleanupPolicy else { throw ContentFailure(code: .accountingFailure, phase: .cleanup) }
        return try domain.health.withLock { health in
            guard health.control != .cleaning && health.control != .quiescent && health.control != .quarantined else {
                throw health.observe(.accountingFailure, phase: .cleanup)
            }
            health.control = .cleaning
            return _ContentCleanupBudget(main: self, admitted: _ContentBudgetLedger(cleanupPolicy: cleanupPolicy, start: now))
        }
    }
    fileprivate func finishCleanup(_ state: ContentOperationDisposition.Cleanup, pendingWork: Bool, resource: ContentFailure.Resource?) {
        domain.health.withLock { health in
            guard health.control == .cleaning else { return }
            if state != .completed { _ = health.observe(state == .timedOut ? .deadlineExceeded : .cleanupFailed, phase: .cleanup, resource: resource) }
            health.control = pendingWork ? .quarantined : .quiescent
        }
    }
    fileprivate func ownedCleanupWorkReturned() {
        domain.health.withLock { health in
            if health.control == .quarantined { health.control = .quiescent }
        }
    }
    @discardableResult package func observe(_ code: ContentFailureCode, phase: ContentOperationPhase? = nil,
                                            signal: ContentFailure.Signal? = nil, resource: ContentFailure.Resource? = nil) -> ContentFailure {
        domain.health.withLock { $0.observe(code, phase: phase ?? self.phase, resource: resource, signal: signal) }
    }
    /// Transfer a safe observation into this operation. Incoming sequences are
    /// observations, never local ordering authority. Re-propagation of an already
    /// retained safe cause is idempotent; direct observe still records new events.
    package func forward(_ failure: ContentFailure) -> ContentFailure {
        domain.health.withLock { health in
            func sameCause(_ known: ContentFailure) -> Bool {
                known.code == failure.code && known.phase == failure.phase &&
                known.resource == failure.resource && known.signal == failure.signal
            }
            if health.primary.map(sameCause) == true || health.secondary.contains(where: sameCause) {
                return health.primary!
            }
            return health.observe(failure.code, phase: failure.phase, resource: failure.resource, signal: failure.signal)
        }
    }
    fileprivate func release(_ lease: ContentBudgetLease) {
        domain.health.withLock { _ in
            // After handoff only the immutable region's private owner may
            // release this reservation. A producer's old public alias is not
            // authority to make a still-live prepared result free.
            guard !lease.released, !lease.transferred else { return }
            lease.released = true
            for n in ancestors() { n.live[lease.metric, default: 0] -= lease.amount }
        }
    }
    fileprivate func transfer(_ lease: ContentBudgetLease, minimum: UInt64,
                              beforePublication: (() -> Void)? = nil) throws -> _ContentRetainedLease {
        try domain.health.withLock { health in
            try check(&health)
            guard lease.ledger.domain === domain, lease.ledger.node === node,
                  lease.metric == .retainedBytes, lease.amount >= minimum,
                  !lease.released, !lease.transferred else {
                throw health.observe(.accountingFailure, phase: phase)
            }
            lease.transferred = true
        }
        // Fixed ownership token, allocated outside the shared ledger lock.
        let owner = _ContentRetainedLease(lease)
        beforePublication?() // No ledger lock is held over a callback.
        try checkCancellation()
        return owner
    }
    #if DEBUG
    internal func _challengeResidentTransfer(_ lease: ContentBudgetLease,
                                            beforePublication: @escaping () -> Void) throws -> _ContentRetainedLease {
        try transfer(lease, minimum: 128, beforePublication: beforePublication)
    }
    #endif
    fileprivate func releaseTransferred(_ lease: ContentBudgetLease) {
        domain.health.withLock { _ in
            guard lease.transferred, !lease.released else { return }
            lease.released = true
            for n in ancestors() { n.live[lease.metric, default: 0] -= lease.amount }
        }
    }
    fileprivate func checkTransferred(_ lease: ContentBudgetLease) throws {
        try domain.health.withLock { health in
            try check(&health)
            guard lease.ledger.domain === domain, lease.ledger.node === node,
                  lease.metric == .retainedBytes, lease.transferred, !lease.released else {
                throw health.observe(.accountingFailure, phase: phase)
            }
        }
    }
    fileprivate func consume(_ allowance: ContentBudgetAllowance) {
        domain.health.withLock { _ in
            guard allowance.state == .pending || allowance.state == .running else { return }
            commit(allowance, measured: allowance.caps)
            allowance.state = .consumed
        }
    }
    // Invoked only under the domain lock; escrow invariant proves these sums fit.
    private func commit(_ allowance: ContentBudgetAllowance, measured: [ContentBudgetMetric: UInt64]) {
        for n in ancestors() {
            for (metric, cap) in allowance.caps {
                n.pending[metric, default: 0] -= cap
                n.spent[metric, default: 0] += measured[metric] ?? cap
            }
        }
    }
    #if DEBUG
    fileprivate func parseOptions(_ allowance: ContentBudgetAllowance) -> JSONLimits? {
        domain.health.withLock { _ in allowance.invocation?.options }
    }
    #endif
    fileprivate func startParse(_ allowance: ContentBudgetAllowance, invocation: ParseInvocation) throws {
        try domain.health.withLock { health in
            guard allowance.state == .pending else { throw health.observe(.accountingFailure, phase: phase) }
            try check(&health)
            // Only this named, revisioned parser mapping can settle this invocation.
            guard allowance.caps[.workUnits] != nil, allowance.caps[.numericWorkUnits] != nil else {
                throw health.observe(.accountingFailure, phase: phase)
            }
            allowance.state = .running
            allowance.invocation = invocation
        }
    }
    fileprivate func startSchemaReport(_ allowance: ContentBudgetAllowance, invocation: SchemaReportInvocation) throws {
        try domain.health.withLock { health in
            guard allowance.state == .pending else { throw health.observe(.accountingFailure,phase:phase) }
            try check(&health)
            guard allowance.caps[.workUnits] != nil, allowance.caps[.numericWorkUnits] != nil else {
                throw health.observe(.accountingFailure,phase:phase)
            }
            allowance.state = .running; allowance.schemaInvocation = invocation
        }
    }
    fileprivate func finishSchemaReport(_ allowance: ContentBudgetAllowance, invocation: SchemaReportInvocation,
                                        statistics: JSONOperationStatistics, challenge: _ContentSchemaReportChallenge) throws {
        try domain.health.withLock { health in
            guard allowance.state == .running else { throw health.observe(.accountingFailure,phase:phase) }
            let measured: [ContentBudgetMetric:UInt64] = [.workUnits:statistics[.workUnits],.numericWorkUnits:statistics[.numericWorkUnits]]
            let nonce = challenge == .foreignInvocation ? SchemaReportInvocation(invocation.role) : invocation
            var valid = statistics.accountingVersion == 1 && statistics.domain == invocation.role.domain &&
                allowance.schemaInvocation === nonce && challenge != .wrongVersion && challenge != .wrongDomain && challenge != .overReport
            for (metric,value) in measured { if value > allowance.caps[metric,default:0] { valid = false } }
            guard valid else {
                commit(allowance,measured:allowance.caps); allowance.state = .consumed
                throw health.observe(.accountingFailure,phase:phase)
            }
            commit(allowance,measured:measured); allowance.state = .settled
            try check(&health)
        }
    }
    /// Pure Core port for the audited Schema-owned synchronous invocations.
    /// No public API accepts a report/callback; Schema's private adapters create
    /// the report by invoking the selected library inside this bound call.
    /// Trusted package code is not sandboxed. This is not a backend report port.
    package func _schemaReportedCall<Output:Sendable>(role: _ContentSchemaReportRole, limits requested: JSONLimits,
              challenge: _ContentSchemaReportChallenge = .none,
              invoke: (JSONLimits) throws -> JSONOperationReport<Output>) throws -> (result: Output, retention: ContentBudgetLease, statistics: JSONOperationStatistics, nativeLimits: JSONLimits) {
        try charge(.operations,amount:1)
        let call = try admitUnreportedCall(work:requested[.workUnits],numeric:requested[.numericWorkUnits],live:requested[.retainedBytes],minimumLive:128)
        var limits = requested
        limits[.workUnits] = min(limits[.workUnits],call.work)
        limits[.numericWorkUnits] = min(limits[.numericWorkUnits],call.numeric ?? 0)
        limits[.retainedBytes] = min(limits[.retainedBytes],call.live)
        limits[.cancellationQuantum] = min(limits[.cancellationQuantum],cancellationQuantum)
        let local = snapshot().caps
        limits[.maxDepth] = min(limits[.maxDepth],local[.valueDepth]!)
        limits[.keyBytes] = min(limits[.keyBytes],local[.persistedJSONKeyBytes]!)
        for metric: JSONResourceMetric in [.compileWorkUnits,.evaluationWorkUnits,.regexCompileWorkUnits,.regexSearchWorkUnits,.aggregateRegexWorkUnits] {
            limits[metric] = min(limits[metric],call.work)
        }
        for metric: JSONResourceMetric in [.compiledPlanBytes,.regexRetainedBytes,.annotationBytes] {
            limits[metric] = min(limits[metric],call.live)
        }
        let nonce = SchemaReportInvocation(role)
        do {
            try startSchemaReport(call.allowance,invocation:nonce)
            try checkCancellation()
            let report = try invoke(limits) // No ledger lock crosses the sibling call.
            try finishSchemaReport(call.allowance,invocation:nonce,statistics:report.statistics,challenge:challenge)
            if challenge == .duplicate { try finishSchemaReport(call.allowance,invocation:nonce,statistics:report.statistics,challenge:.none) }
            return (report.result,call.retention,report.statistics,limits)
        } catch {
            call.allowance.consumeRemaining(); call.retention.release()
            if let f = error as? ContentFailure { throw forward(f) }
            if error is CancellationError { throw observe(.cancelled) }
            if let f = error as? JSONFailure {
                switch f.category {
                case .resource: throw observe(f.code == .counterOverflow ? .counterOverflow : .limitExceeded,resource:f.resource.map { .init(json:$0) })
                case .configuration: throw observe(.invalidProfileConfiguration)
                default: throw observe(.upstreamFailure)
                }
            }
            // Schema's owning adapter maps its actual typed compilation/evaluation
            // failures; Core retains no JSONSchema dependency or raw error text.
            throw error
        }
    }
    fileprivate func finishParse(_ allowance: ContentBudgetAllowance, invocation: ParseInvocation,
                                  statistics: JSONOperationStatistics, challenge: _ContentParseChallenge) throws {
        try domain.health.withLock { health in
            guard allowance.state == .running else { throw health.observe(.accountingFailure, phase: phase) }
            let actual: [ContentBudgetMetric: UInt64] = [.workUnits: statistics[.workUnits], .numericWorkUnits: statistics[.numericWorkUnits]]
            let boundInvocation = challenge == .foreignInvocation ? ParseInvocation(options: invocation.options) : invocation
            let version = challenge == .wrongVersion ? UInt32.max : statistics.accountingVersion
            var valid = version == 1 && statistics.domain == .parsing && challenge != .wrongDomain &&
                        allowance.invocation === boundInvocation && challenge != .overReport
            for (metric, amount) in actual {
                if let cap = allowance.caps[metric], amount > cap { valid = false }
            }
            guard valid else {
                commit(allowance, measured: allowance.caps); allowance.state = .consumed
                throw health.observe(.accountingFailure, phase: phase)
            }
            commit(allowance, measured: actual); allowance.state = .settled
            try check(&health)
        }
    }
}

/// A restricted, pre-authorized teardown port. It intentionally cannot be passed
/// as a ContentBudgetContext to a provider/transform/sealer/exporter. Executing
/// owners still enforce their own handle closure and native quarantine protocol.
package final class _ContentCleanupBudget: Sendable {
    private let main: _ContentBudgetLedger
    private let admitted: _ContentBudgetLedger
    private let completed = Mutex<ContentOperationDisposition.Cleanup?>(nil)
    // Accessed only while completed is locked. It describes owned asynchronous
    // work, not a native worker or a promise of preemption.
    private nonisolated(unsafe) var awaitingOwnedWork = false
    fileprivate init(main: _ContentBudgetLedger, admitted: _ContentBudgetLedger) { self.main = main; self.admitted = admitted }
    // Linearization gate shared by admission and finalization. The body is
    // private, synchronous ledger work only: no host callback/await/native call.
    // Lock order: completed -> admitted domain -> main domain, never reverse.
    private func perform<Result>(beforeAdmission: (() -> Void)? = nil, _ body: () throws -> Result) throws -> Result {
        #if DEBUG
        if let beforeAdmission {
            // Pause after observing open, in exactly the old check/issue gap.
            // The read gives no authority: the gate below must revalidate it.
            guard completed.withLock({ $0 == nil }) else { throw ContentFailure(code: .readScopeClosed, phase: .cleanup) }
            beforeAdmission() // outside all locks
        }
        #endif
        return try completed.withLock { state in
            guard state == nil else { throw ContentFailure(code: .readScopeClosed, phase: .cleanup) }
            do { return try body() }
            catch let failure as ContentFailure {
                main.observe(failure.code, phase: .cleanup, resource: failure.resource); throw failure
            }
        }
    }
    #if DEBUG
    // Rendezvous immediately before the same admission gate. Outside all locks;
    // no public authority and no callback under a production lock.
    internal func _challengeCharge(amount: UInt64, beforeAdmission: @escaping () -> Void) throws {
        try charge(.workUnits, amount: amount, beforeAdmission: beforeAdmission)
    }
    internal func _challengeReserve(bytes: UInt64, beforeAdmission: @escaping () -> Void) throws -> ContentBudgetLease {
        try reserve(bytes: bytes, beforeAdmission: beforeAdmission)
    }
    #endif
    package func charge(_ metric: ContentBudgetMetric, amount: UInt64) throws {
        try charge(metric, amount: amount, beforeAdmission: nil)
    }
    private func charge(_ metric: ContentBudgetMetric, amount: UInt64, beforeAdmission: (() -> Void)?) throws {
        try perform(beforeAdmission: beforeAdmission) {
            guard [.workUnits, .operations, .evidenceBytes, .diagnosticBytes, .reportItems].contains(metric) else {
                throw admitted.observe(.authorityRevoked, phase: .cleanup)
            }
            try admitted.charge(metric, amount: amount)
        }
    }
    package func reserve(bytes: UInt64) throws -> ContentBudgetLease { try reserve(bytes: bytes, beforeAdmission: nil) }
    private func reserve(bytes: UInt64, beforeAdmission: (() -> Void)?) throws -> ContentBudgetLease {
        try perform(beforeAdmission: beforeAdmission) { try admitted.reserve(.retainedBytes, amount: bytes) }
    }
    package func checkpoint(at now: ContinuousClock.Instant = .now) throws { try perform { try admitted.checkpoint(at: now) } }
    package func snapshot() -> ContentBudgetSnapshot { admitted.snapshot() }
    /// The executing owner supplies its observed native completion fact. This
    /// state projection does not execute or prove any native close operation.
    @discardableResult package func finish(_ requested: ContentOperationDisposition.Cleanup,
                                           pendingNative: Bool, pendingOwnedWork: Bool = false,
                                           at now: ContinuousClock.Instant = .now) -> ContentOperationDisposition.Cleanup {
        completed.withLock { state in
            if let state { return state }
            // Completion itself is an owned checkpoint. Exact deadline is expired.
            if requested == .timedOut || (requested == .completed && !pendingNative && !pendingOwnedWork) {
                try? admitted.checkpoint(at: now)
            }
            let health = admitted.snapshot()
            let result: ContentOperationDisposition.Cleanup
            if pendingNative || requested == .timedOut || health.primary?.code == .deadlineExceeded { result = .timedOut }
            else if requested == .failed { result = .failed }
            else if pendingOwnedWork { result = .timedOut }
            else if requested == .completed && health.primary == nil { result = .completed }
            else { result = .failed }
            // An owner-observed timeout need not have a locally observed elapsed
            // time. Record the known finite cleanup limit, never invent elapsed.
            let resource: ContentFailure.Resource? = result == .timedOut
                ? (health.primary?.code == .deadlineExceeded ? health.primary?.resource
                   : .init(deadlineMilliseconds: health.deadlineMilliseconds, elapsedMilliseconds: nil)) : nil
            state = result; admitted.close()
            awaitingOwnedWork = pendingOwnedWork && !pendingNative
            main.finishCleanup(result, pendingWork: pendingNative || pendingOwnedWork, resource: resource)
            return result
        }
    }
    /// Only the actual owner calls this after every quarantined owned operation
    /// has returned. The cached timeout remains unchanged; no native worker is
    /// represented or released by this narrower handoff.
    package func ownedWorkReturned() {
        completed.withLock { _ in
            guard awaitingOwnedWork else { return }
            awaitingOwnedWork = false
            main.ownedCleanupWorkReturned()
        }
    }
}

/// Only the ledger creates this admitted attempt. Owners may consume full escrow
/// and release synchronous scratch; no arbitrary-report settlement route exists.
package struct _ContentUnreportedCall: Sendable {
    package let work: UInt64
    package let numeric: UInt64?
    package let live: UInt64
    package let allowance: ContentBudgetAllowance
    package let retention: ContentBudgetLease
    fileprivate init(work: UInt64, numeric: UInt64?, live: UInt64, allowance: ContentBudgetAllowance, retention: ContentBudgetLease) {
        self.work = work; self.numeric = numeric; self.live = live; self.allowance = allowance; self.retention = retention
    }
}

public final class ContentBudgetLease: Sendable {
    fileprivate let ledger: _ContentBudgetLedger
    fileprivate let metric: ContentBudgetMetric
    fileprivate let amount: UInt64
    fileprivate nonisolated(unsafe) var released = false // BudgetDomain lock only.
    fileprivate nonisolated(unsafe) var transferred = false // Same lock.
    fileprivate init(ledger: _ContentBudgetLedger, metric: ContentBudgetMetric, amount: UInt64) {
        self.ledger = ledger; self.metric = metric; self.amount = amount
    }
    public func release() { ledger.release(self) }
    deinit { ledger.release(self) }
    /// Handoff, not a footprint report or new reservation. The producer must
    /// pre-admit its complete conservative region before loading/constructing
    /// the payload. The minimum only checks this carrier's known header bound.
    package func transferToResident(minimumBytes: UInt64, budget: any ContentBudgetContext) throws -> _ContentRetainedLease {
        guard let receiving = budget as? _ContentBudgetLedger else {
            // Custom host ports remain trusted public ports. They cannot stand
            // in for the concrete owning ledger at this private issuance gate.
            throw ContentFailure(code: .accountingFailure, phase: .reading)
        }
        return try receiving.transfer(self, minimum: minimumBytes)
    }
}
/// No public construction or release. Copies of a resident region share this
/// token; only its last actual owner returns the transferred live reservation.
package final class _ContentRetainedLease: Sendable {
    private let lease: ContentBudgetLease
    fileprivate init(_ lease: ContentBudgetLease) { self.lease = lease }
    package func check(budget: any ContentBudgetContext) throws {
        guard let receiving = budget as? _ContentBudgetLedger else {
            throw ContentFailure(code: .accountingFailure, phase: .reading)
        }
        try receiving.checkTransferred(lease)
    }
    deinit { lease.ledger.releaseTransferred(lease) }
}
public final class ContentBudgetAllowance: Sendable {
    fileprivate enum State { case pending, running, settled, consumed }
    fileprivate let ledger: _ContentBudgetLedger
    fileprivate let caps: [ContentBudgetMetric: UInt64]
    fileprivate nonisolated(unsafe) var state: State = .pending // BudgetDomain lock only.
    fileprivate nonisolated(unsafe) var invocation: ParseInvocation? // Same domain lock.
    fileprivate nonisolated(unsafe) var schemaInvocation: SchemaReportInvocation? // Same domain lock.
    fileprivate init(ledger: _ContentBudgetLedger, caps: [ContentBudgetMetric: UInt64]) { self.ledger = ledger; self.caps = caps }
    public func consumeRemaining() { ledger.consume(self) }
    public func close() { consumeRemaining() }
    deinit { ledger.consume(self) }

    /// scc-json-parse-report-v1. The invocation creates its own report; no report input exists.
    /// The returned result keeps the full conservative reservation, never the reported peak.
    package func parseJSON(_ bytes: [UInt8], limits requested: JSONLimits) throws -> (value: JSON, retention: ContentBudgetLease) {
        try parseJSON(bytes, limits: requested, challenge: .none)
    }
    #if DEBUG
    internal var _lastParseLimits: JSONLimits? { ledger.parseOptions(self) }
    // Fault injection on the actual success-report validation path. Every test
    // still invokes the real parser; challenges only invalidate its binding.
    // There is no test or public API that settles invented successful numbers.
    internal func _challengeParse(_ bytes: [UInt8], limits: JSONLimits, challenge: _ContentParseChallenge) throws -> (value: JSON, retention: ContentBudgetLease) {
        try parseJSON(bytes, limits: limits, challenge: challenge)
    }
    #endif
    private func parseJSON(_ bytes: [UInt8], limits requested: JSONLimits, challenge: _ContentParseChallenge) throws -> (value: JSON, retention: ContentBudgetLease) {
        var limits = requested
        limits[.workUnits] = min(limits[.workUnits], caps[.workUnits, default: 0])
        if let numeric = caps[.numericWorkUnits] { limits[.numericWorkUnits] = min(limits[.numericWorkUnits], numeric) }
        limits[.cancellationQuantum] = min(limits[.cancellationQuantum], ledger.cancellationQuantum)
        let invocation = ParseInvocation(options: limits)
        do { try ledger.startParse(self, invocation: invocation) }
        catch { consumeRemaining(); throw error }
        let retention: ContentBudgetLease
        do { retention = try ledger.reserve(.retainedBytes, amount: limits[.retainedBytes]) }
        catch { consumeRemaining(); throw error }
        do {
            try ledger.checkCancellation()
            // No ledger lock crosses the actual sibling call.
            #if DEBUG
            if challenge == .cancelAtSiblingBoundary { withUnsafeCurrentTask { $0?.cancel() } }
            #endif
            let report = try JSONParser(options: .init(limits: invocation.options)).parseWithReport(bytes)
            try ledger.finishParse(self, invocation: invocation, statistics: report.statistics, challenge: challenge)
            if challenge == .duplicate { try ledger.finishParse(self, invocation: invocation, statistics: report.statistics, challenge: .none) }
            return (report.result, retention)
        } catch {
            consumeRemaining(); retention.release()
            if let failure = error as? ContentFailure { throw failure }
            if error is CancellationError { throw ledger.observe(.cancelled) }
            if let json = error as? JSONFailure {
                switch json.category {
                case .resource:
                    throw ledger.observe(json.code == .counterOverflow ? .counterOverflow : .limitExceeded,
                                         resource: json.resource.map { .init(json: $0) })
                case .configuration: throw ledger.observe(.invalidProfileConfiguration)
                case .syntax: throw ledger.observe(.sourceDataRejected)
                default: throw ledger.observe(.upstreamFailure)
                }
            }
            throw ledger.observe(.upstreamFailure)
        }
    }
}
