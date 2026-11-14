import ContentCollectionsCore
import Synchronization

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

/// Metadata admitted before a host decision. It never owns source bytes.
package final class _ContentPreparedMemoryAttempt: Sendable {
    fileprivate let name: _ContentAdmittedSourceName
    fileprivate let region: _ContentResidentRegion
    fileprivate let budget: _ContentBudgetLedger
    package let attemptID: ContentSourceAttemptID
    package let maximumInputBytes: UInt64
    package let maximumUnitBytes: UInt64
    package let hashBytes: Bool
    package let consistency: ContentSourceSpecification.ConsistencyRequirement

    package init(source: ContentSourceID, maximumInputBytes: UInt64, maximumUnitBytes: UInt64,
                 hashBytes: Bool, budget: _ContentBudgetLedger,
                 consistency: ContentSourceSpecification.ConsistencyRequirement = .singleCapturedInput) throws {
        try budget.checkCancellation()
        guard maximumInputBytes <= _ContentMemoryByteCursor.maximumInputBytes, maximumUnitBytes > 0 else {
            throw budget.observe(.invalidProfileConfiguration,phase:.admission)
        }
        let name = try _ContentAdmittedSourceName.admit(source,budget:budget)
        let region = try _ContentResidentRegion.admit(bytes:512,lifetime:.init(onRelease:{}),budget:budget)
        let identity = try _ContentResidentRegion.admit(bytes:256,lifetime:.init(onRelease:{}),budget:budget)
        try budget.checkCancellation()
        self.name = name; self.region = region; self.budget = budget
        self.attemptID = .init(region:identity)
        self.maximumInputBytes = maximumInputBytes; self.maximumUnitBytes = maximumUnitBytes; self.hashBytes = hashBytes
        self.consistency = consistency
    }
    package var sourceID: ContentSourceID { name.retainedID }
    package func check(budget receiving: _ContentBudgetLedger) throws {
        guard receiving === budget else { throw receiving.observe(.evidenceMismatch,phase:.admission) }
        try region.check(budget:receiving); try receiving.checkCancellation()
    }
}

/// The fixed source profile of this concrete supplied-byte implementation.
/// This is not an extensible registry or an implementation-revision attestation.
package enum _ContentMemoryProviderProfile: String, Sendable {
    case bytesV1 = "memory-bytes-v1"
}

/// Invocation-owned authority for exactly one supplied immutable byte attempt.
/// This private owner never authorizes another provider, a new resource or I/O.
package final class _ContentMemorySourceGrant: Sendable {
    private let name: _ContentAdmittedSourceName
    private let region: _ContentResidentRegion
    private let budget: _ContentBudgetLedger
    private let attemptID: ContentSourceAttemptID
    private let port: _ContentMemoryByteInputPort
    private let claimed = Mutex(false)
    package let profile: _ContentMemoryProviderProfile = .bytesV1
    package let byteCount: UInt64
    package let maximumUnitBytes: UInt64
    fileprivate init(name: _ContentAdmittedSourceName, region: _ContentResidentRegion,
                     budget: _ContentBudgetLedger, attemptID: ContentSourceAttemptID,
                     byteCount: UInt64, maximumUnitBytes: UInt64, port: _ContentMemoryByteInputPort) {
        self.name = name; self.region = region; self.budget = budget; self.attemptID = attemptID
        self.byteCount = byteCount; self.maximumUnitBytes = maximumUnitBytes; self.port = port
    }
    package func check(attemptID actual: ContentSourceAttemptID, maximumUnitBytes actualMaximum: UInt64,
                       port actualPort: _ContentMemoryByteInputPort, budget receiving: _ContentBudgetLedger) throws {
        guard receiving === budget, actual == attemptID, actualMaximum == maximumUnitBytes, actualPort === port else {
            throw receiving.observe(.evidenceMismatch,phase:.acquisition)
        }
        try region.check(budget:receiving); try receiving.checkCancellation()
    }
    package func claim(attemptID: ContentSourceAttemptID, maximumUnitBytes: UInt64,
                       port: _ContentMemoryByteInputPort, budget: _ContentBudgetLedger) throws {
        try check(attemptID:attemptID,maximumUnitBytes:maximumUnitBytes,port:port,budget:budget)
        let accepted = claimed.withLock { value in
            if value { return false }; value = true; return true
        }
        guard accepted else { throw ContentFailure(code:.concurrentSourceOperation,phase:.acquisition) }
        try budget.checkCancellation()
    }
    package func matches(source: ContentSourceID, budget receiving: _ContentBudgetLedger) throws -> Bool {
        guard receiving === budget else { throw receiving.observe(.evidenceMismatch,phase:.acquisition) }
        try region.check(budget:receiving)
        return try name.matches(source,budget:receiving)
    }
}

/// A local, process-resident attempt for the existing memory input only.
/// Object identity separates simultaneously retained retries; it is not a
/// persistent attempt ID or completion evidence.
package final class _ContentMemorySourceAttempt: Sendable {
    private let name: _ContentAdmittedSourceName
    private let region: _ContentResidentRegion
    private let budget: _ContentBudgetLedger
    private let authorizedSelection: _ContentAdmittedSourceRegistration?
    package let attemptID: ContentSourceAttemptID
    package let memoryByteCount: UInt64
    package let consistency: ContentSourceSpecification.ConsistencyRequirement?
    package let grant: _ContentMemorySourceGrant
    package let input: ContentByteInput
    package let gate: _ContentByteDemandGate
    package let port: _ContentMemoryByteInputPort

    private init(name: _ContentAdmittedSourceName, region: _ContentResidentRegion,
                 budget: _ContentBudgetLedger, authorizedSelection: _ContentAdmittedSourceRegistration?,
                 attemptID: ContentSourceAttemptID, memoryByteCount: UInt64,
                 consistency: ContentSourceSpecification.ConsistencyRequirement?, grant: _ContentMemorySourceGrant, input: ContentByteInput,
                 gate: _ContentByteDemandGate, port: _ContentMemoryByteInputPort) {
        self.name = name; self.region = region; self.budget = budget; self.authorizedSelection = authorizedSelection
        self.attemptID = attemptID; self.memoryByteCount = memoryByteCount; self.consistency = consistency
        self.grant = grant; self.input = input; self.gate = gate; self.port = port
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
            guard maxUnit > 0 else { throw budget.observe(.invalidProfileConfiguration,phase:.admission) }
            let (_, port) = try _ContentMemoryByteInputPort.memory(bytes:bytes,maxUnit:maxUnit,budget:budget,hashBytes:hashBytes)
            let grantRegion = try _ContentResidentRegion.admit(bytes:512,lifetime:.init(onRelease:{}),budget:budget)
            let grant = _ContentMemorySourceGrant(name:name,region:grantRegion,budget:budget,attemptID:attemptID,
                                                   byteCount:count,maximumUnitBytes:maxUnit,port:port)
            let (input, gate) = try _ContentMemoryByteInputPort.bindMemory(
                port:port,maxUnit:maxUnit,budget:budget,grant:grant,attemptID:attemptID)
            try region.check(budget: budget); try budget.checkCancellation()
            return .init(name: name, region: region, budget: budget, authorizedSelection:nil, attemptID: attemptID, memoryByteCount: count, consistency:nil, grant: grant, input: input, gate: gate, port: port)
        } catch {
            if let f = error as? ContentFailure { throw budget.forward(f) }
            if let f = error as? ContentBudgetFailure { throw budget.forward(f.failure) }
            if error is CancellationError { throw budget.observe(.cancelled, phase: .acquisition) }
            throw budget.observe(.upstreamFailure, phase: .acquisition)
        }
    }

    /// Called only after the registered host permit has been consumed. The
    /// actual cursor and gate use the same pre-authorized attempt identity.
    package static func openAuthorized(permit: _ContentMemoryHostPermit, selection: _ContentAdmittedSourceRegistration,
                                       bytes: [UInt8], budget: _ContentBudgetLedger) throws -> Self {
        // A duplicate caller is refused without poisoning the admitted caller's
        // shared ledger; actual owner failures remain latched by their owners.
        let prepared = try permit.consume(selection:selection,budget:budget)
        do {
            try prepared.check(budget:budget)
            guard let count = UInt64(exactly:bytes.count) else { throw budget.observe(.counterOverflow,phase:.admission) }
            guard count <= prepared.maximumInputBytes else { throw budget.observe(.sourceLimitExceeded,phase:.admission) }
            try budget.charge(.stages,amount:1) // actual provider stage
            let (_,port) = try _ContentMemoryByteInputPort.memory(bytes:bytes,maxUnit:prepared.maximumUnitBytes,budget:budget,hashBytes:prepared.hashBytes)
            let grantRegion = try _ContentResidentRegion.admit(bytes:512,lifetime:.init(onRelease:{}),budget:budget)
            let grant = _ContentMemorySourceGrant(name:prepared.name,region:grantRegion,budget:budget,
                attemptID:prepared.attemptID,byteCount:count,maximumUnitBytes:prepared.maximumUnitBytes,port:port)
            let (input,gate) = try _ContentMemoryByteInputPort.bindMemory(port:port,maxUnit:prepared.maximumUnitBytes,
                budget:budget,grant:grant,attemptID:prepared.attemptID)
            try prepared.check(budget:budget)
            return .init(name:prepared.name,region:prepared.region,budget:budget,authorizedSelection:selection,attemptID:prepared.attemptID,
                         memoryByteCount:count,consistency:prepared.consistency,grant:grant,input:input,gate:gate,port:port)
        } catch {
            if let f = error as? ContentFailure { throw budget.forward(f) }
            if let f = error as? ContentBudgetFailure { throw budget.forward(f.failure) }
            if error is CancellationError { throw budget.observe(.cancelled,phase:.acquisition) }
            throw budget.observe(.upstreamFailure,phase:.acquisition)
        }
    }

    package func check(budget receiving: _ContentBudgetLedger) throws {
        guard receiving === budget else { throw receiving.observe(.evidenceMismatch, phase: .acquisition) }
        try region.check(budget: receiving)
        try grant.check(attemptID:attemptID,maximumUnitBytes:grant.maximumUnitBytes,port:port,budget:receiving)
        try receiving.checkCancellation()
    }

    /// An authorized attempt is bound to the actual registration selected by
    /// its consumed permit, not merely any registration on the same ledger.
    /// Legacy unpermitted openings retain their existing provisional behavior.
    package func check(selection: _ContentAdmittedSourceRegistration, budget receiving: _ContentBudgetLedger) throws {
        try check(budget:receiving); try selection.check(budget:receiving)
        if let authorizedSelection, authorizedSelection !== selection {
            throw receiving.observe(.evidenceMismatch,phase:.admission)
        }
        try receiving.checkCancellation()
    }

    /// The independently retained name does not keep source bytes or the
    /// attempt's cleanup authority alive after the attempt itself is gone.
    package var admittedName: _ContentAdmittedSourceName { name }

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
