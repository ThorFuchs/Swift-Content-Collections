import ContentCollectionsCore

/// Opaque identity of one live source attempt. Equality and hashing preserve
/// identity across copies; it is not a durable serialized identifier or grant.
public struct ContentSourceAttemptID: Sendable, Hashable {
    private let owner: AttemptIdentityOwner
    fileprivate init(region: _ContentResidentRegion) { owner = .init(region:region) }
    public static func == (lhs: Self, rhs: Self) -> Bool { lhs.owner === rhs.owner }
    public func hash(into hasher: inout Hasher) { hasher.combine(ObjectIdentifier(owner)) }
}

private final class AttemptIdentityOwner: Sendable {
    private let region: _ContentResidentRegion
    init(region: _ContentResidentRegion) { self.region = region }
}

/// A local, process-resident attempt for the existing memory input only.
/// Object identity separates simultaneously retained retries; it is not a
/// persistent attempt ID, an authorization grant, or completion evidence.
package final class _ContentMemorySourceAttempt: Sendable {
    private let name: _ContentAdmittedSourceName
    private let region: _ContentResidentRegion
    private let budget: _ContentBudgetLedger
    package let attemptID: ContentSourceAttemptID
    package let memoryByteCount: UInt64
    package let input: ContentByteInput
    package let gate: _ContentByteDemandGate
    package let port: _ContentMemoryByteInputPort

    private init(name: _ContentAdmittedSourceName, region: _ContentResidentRegion,
                 budget: _ContentBudgetLedger, attemptID: ContentSourceAttemptID, memoryByteCount: UInt64, input: ContentByteInput,
                 gate: _ContentByteDemandGate, port: _ContentMemoryByteInputPort) {
        self.name = name; self.region = region; self.budget = budget
        self.attemptID = attemptID; self.memoryByteCount = memoryByteCount; self.input = input; self.gate = gate; self.port = port
    }

    package static func open(source: ContentSourceID, bytes: [UInt8], maxUnit: UInt64,
                             budget: _ContentBudgetLedger, hashBytes: Bool = false) throws -> Self {
        do {
            try budget.checkCancellation()
            guard let count = UInt64(exactly: bytes.count) else { throw budget.observe(.counterOverflow, phase: .admission) }
            let name = try _ContentAdmittedSourceName.admit(source, budget: budget)
            let region = try _ContentResidentRegion.admit(bytes: 512, lifetime: .init(onRelease: {}), budget: budget)
            let identityRegion = try _ContentResidentRegion.admit(bytes: 256, lifetime: .init(onRelease: {}), budget: budget)
            let attemptID = ContentSourceAttemptID(region:identityRegion)
            let (input, gate, port) = try _ContentMemoryByteInputPort.operationBoundMemory(bytes: bytes, maxUnit: maxUnit, budget: budget, hashBytes: hashBytes)
            try region.check(budget: budget); try budget.checkCancellation()
            return .init(name: name, region: region, budget: budget, attemptID: attemptID, memoryByteCount: count, input: input, gate: gate, port: port)
        } catch {
            if let f = error as? ContentFailure { throw budget.forward(f) }
            if let f = error as? ContentBudgetFailure { throw budget.forward(f.failure) }
            if error is CancellationError { throw budget.observe(.cancelled, phase: .acquisition) }
            throw budget.observe(.upstreamFailure, phase: .acquisition)
        }
    }

    package func check(budget receiving: _ContentBudgetLedger) throws {
        guard receiving === budget else { throw receiving.observe(.evidenceMismatch, phase: .acquisition) }
        try region.check(budget: receiving)
        try receiving.checkCancellation()
    }

    package func matches(source: ContentSourceID, budget receiving: _ContentBudgetLedger) throws -> Bool {
        guard receiving === budget else { throw receiving.observe(.evidenceMismatch, phase: .acquisition) }
        do {
            try region.check(budget: receiving)
            return try name.matches(source, budget: receiving)
        } catch {
            if let f = error as? ContentFailure { throw receiving.forward(f) }
            if let f = error as? ContentBudgetFailure { throw receiving.forward(f.failure) }
            if error is CancellationError { throw receiving.observe(.cancelled, phase: .acquisition) }
            throw receiving.observe(.upstreamFailure, phase: .acquisition)
        }
    }
}
