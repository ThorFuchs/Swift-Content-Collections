import Synchronization
import JSON

// One synchronization domain per host-admitted operation. No global/task-local authority.
// Node and handle fields marked below are accessed only while this domain is locked.
private struct BudgetHealth {
    var primary: ContentFailure?
    var secondary: [ContentFailure] = []
    var nextSequence: UInt64 = 1
    var dropped: UInt64 = 0
    var overflow = false
    let observationCap: Int

    mutating func observe(_ code: ContentFailureCode, phase: ContentOperationPhase,
                          resource: ContentFailure.Resource? = nil, signal: ContentFailure.Signal? = nil) -> ContentFailure {
        let failure = ContentFailure(code: code, phase: phase, sequence: nextSequence, resource: resource, signal: signal)
        if nextSequence < UInt64.max { nextSequence += 1 } else { overflow = true }
        if primary == nil { primary = failure }
        else if secondary.count < observationCap - 1 { secondary.append(failure) }
        else if dropped < UInt64.max { dropped += 1 } else { overflow = true }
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
    // Protected by BudgetDomain.health, including all ancestors.
    var spent: [ContentBudgetMetric: UInt64] = [:]
    var pending: [ContentBudgetMetric: UInt64] = [:]
    var live: [ContentBudgetMetric: UInt64] = [:]
    var peaks: [ContentBudgetMetric: UInt64] = [:]
    var closed = false
    init(parent: BudgetNode?, caps: [ContentBudgetMetric: UInt64]) { self.parent = parent; self.caps = caps }
}

/// Shared implementation helper for the executing owners. It is not a public root factory.
package final class _ContentBudgetLedger: ContentBudgetContext, Sendable {
    private let domain: BudgetDomain
    private let node: BudgetNode
    private let start: ContinuousClock.Instant
    private let deadline: ContinuousClock.Instant
    private let deadlineMilliseconds: UInt64
    private let phase: ContentOperationPhase

    package init(policy: ContentOperationalPolicy, phase: ContentOperationPhase,
                 start: ContinuousClock.Instant = .now) {
        domain = BudgetDomain(observationCap: Int(policy.caps[.diagnosticObservations]!))
        node = BudgetNode(parent: nil, caps: policy.caps)
        self.start = start; deadlineMilliseconds = policy.deadlineMilliseconds
        deadline = start.advanced(by: .milliseconds(Int64(policy.deadlineMilliseconds))); self.phase = phase
    }
    private init(parent: _ContentBudgetLedger, caps: [ContentBudgetMetric: UInt64]) {
        domain = parent.domain; node = BudgetNode(parent: parent.node, caps: caps)
        start = parent.start; deadline = parent.deadline; deadlineMilliseconds = parent.deadlineMilliseconds; phase = parent.phase
    }
    private func chain() -> [BudgetNode] {
        var nodes: [BudgetNode] = []; var current: BudgetNode? = node
        while let n = current { nodes.append(n); current = n.parent }
        return nodes
    }
    /// No callback, native call, allocation of caller-controlled size or suspension under lock.
    private func check(_ health: inout BudgetHealth) throws {
        if let primary = health.primary { throw primary }
        if Task.isCancelled { throw health.observe(.cancelled, phase: phase) }
        let now = ContinuousClock.now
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
        if chain().contains(where: { $0.closed }) { throw health.observe(.readScopeClosed, phase: phase) }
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
            let nodes = chain()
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
            let nodes = chain()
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
    package func scoped(_ caps: [ContentBudgetMetric: UInt64]) throws -> any ContentBudgetContext { try child(caps) }
    package func child(_ caps: [ContentBudgetMetric: UInt64]) throws -> _ContentBudgetLedger {
        try domain.health.withLock { health in
            try check(&health)
            var effective = node.caps
            for metric in ContentBudgetMetric.allCases {
                if let requested = caps[metric] { effective[metric] = min(requested, effective[metric]!) }
            }
            return _ContentBudgetLedger(parent: self, caps: effective)
        }
    }
    package func beginAllowance(_ caps: [ContentBudgetMetric: UInt64]) throws -> ContentBudgetAllowance {
        try domain.health.withLock { health in
            try check(&health)
            guard !caps.isEmpty, caps.keys.allSatisfy({ $0.kind == .cumulative }) else {
                throw health.observe(.accountingFailure, phase: phase)
            }
            let nodes = chain()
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
    package func snapshot() -> ContentBudgetSnapshot {
        domain.health.withLock { health in
            ContentBudgetSnapshot(spent: node.spent, pending: node.pending, live: node.live, peaks: node.peaks,
                                  primary: health.primary, secondary: health.secondary, droppedSecondaryCount: health.dropped,
                                  secondaryOverflow: health.overflow, closed: node.closed)
        }
    }
    package func close() { domain.health.withLock { _ in node.closed = true } }
    @discardableResult package func observe(_ code: ContentFailureCode, phase: ContentOperationPhase? = nil,
                                            signal: ContentFailure.Signal? = nil, resource: ContentFailure.Resource? = nil) -> ContentFailure {
        domain.health.withLock { $0.observe(code, phase: phase ?? self.phase, resource: resource, signal: signal) }
    }
    fileprivate func release(_ lease: ContentBudgetLease) {
        domain.health.withLock { _ in
            guard !lease.released else { return }
            lease.released = true
            for n in chain() { n.live[lease.metric, default: 0] -= lease.amount }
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
        for n in chain() {
            for (metric, cap) in allowance.caps {
                n.pending[metric, default: 0] -= cap
                n.spent[metric, default: 0] += measured[metric] ?? cap
            }
        }
    }
    fileprivate func startParse(_ allowance: ContentBudgetAllowance) throws {
        try domain.health.withLock { health in
            guard allowance.state == .pending else { throw health.observe(.accountingFailure, phase: phase) }
            try check(&health)
            // Only this named, revisioned parser mapping can settle this invocation.
            guard allowance.caps[.workUnits] != nil, allowance.caps[.numericWorkUnits] != nil else {
                throw health.observe(.accountingFailure, phase: phase)
            }
            allowance.state = .running
        }
    }
    fileprivate func finishParse(_ allowance: ContentBudgetAllowance, statistics: JSONOperationStatistics) throws {
        try domain.health.withLock { health in
            guard allowance.state == .running else { throw health.observe(.accountingFailure, phase: phase) }
            let actual: [ContentBudgetMetric: UInt64] = [.workUnits: statistics[.workUnits], .numericWorkUnits: statistics[.numericWorkUnits]]
            var valid = statistics.accountingVersion == 1 && statistics.domain == .parsing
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

public final class ContentBudgetLease: Sendable {
    fileprivate let ledger: _ContentBudgetLedger
    fileprivate let metric: ContentBudgetMetric
    fileprivate let amount: UInt64
    fileprivate nonisolated(unsafe) var released = false // BudgetDomain lock only.
    fileprivate init(ledger: _ContentBudgetLedger, metric: ContentBudgetMetric, amount: UInt64) {
        self.ledger = ledger; self.metric = metric; self.amount = amount
    }
    public func release() { ledger.release(self) }
    deinit { ledger.release(self) }
}
public final class ContentBudgetAllowance: Sendable {
    fileprivate enum State { case pending, running, settled, consumed }
    fileprivate let ledger: _ContentBudgetLedger
    fileprivate let caps: [ContentBudgetMetric: UInt64]
    fileprivate nonisolated(unsafe) var state: State = .pending // BudgetDomain lock only.
    fileprivate init(ledger: _ContentBudgetLedger, caps: [ContentBudgetMetric: UInt64]) { self.ledger = ledger; self.caps = caps }
    public func consumeRemaining() { ledger.consume(self) }
    public func close() { consumeRemaining() }
    deinit { ledger.consume(self) }

    /// scc-json-parse-report-v1. The invocation creates its own report; no report input exists.
    /// The returned result keeps the full conservative reservation, never the reported peak.
    package func parseJSON(_ bytes: [UInt8], limits requested: JSONLimits) throws -> (value: JSON, retention: ContentBudgetLease) {
        do { try ledger.startParse(self) }
        catch { consumeRemaining(); throw error }
        var limits = requested
        limits[.workUnits] = min(limits[.workUnits], caps[.workUnits]!)
        if let numeric = caps[.numericWorkUnits] { limits[.numericWorkUnits] = min(limits[.numericWorkUnits], numeric) }
        limits[.cancellationQuantum] = min(limits[.cancellationQuantum], 1024)
        let retention: ContentBudgetLease
        do { retention = try ledger.reserve(.retainedBytes, amount: limits[.retainedBytes]) }
        catch { consumeRemaining(); throw error }
        do {
            try ledger.checkCancellation()
            // No ledger lock crosses the actual sibling call.
            let report = try JSONParser(options: .init(limits: limits)).parseWithReport(bytes)
            try ledger.finishParse(self, statistics: report.statistics)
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
