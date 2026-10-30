import ContentCollectionsCore

/// A local, process-resident attempt for the existing memory input only.
/// Object identity separates simultaneously retained retries; it is not a
/// persistent attempt ID, an authorization grant, or completion evidence.
package final class _ContentMemorySourceAttempt: Sendable {
    private let name: _ContentAdmittedSourceName
    private let region: _ContentResidentRegion
    private let budget: _ContentBudgetLedger
    package let memoryByteCount: UInt64
    package let input: ContentByteInput
    package let gate: _ContentByteDemandGate
    package let port: _ContentMemoryByteInputPort

    private init(name: _ContentAdmittedSourceName, region: _ContentResidentRegion,
                 budget: _ContentBudgetLedger, memoryByteCount: UInt64, input: ContentByteInput,
                 gate: _ContentByteDemandGate, port: _ContentMemoryByteInputPort) {
        self.name = name; self.region = region; self.budget = budget
        self.memoryByteCount = memoryByteCount; self.input = input; self.gate = gate; self.port = port
    }

    package static func open(source: ContentSourceID, bytes: [UInt8], maxUnit: UInt64,
                             budget: _ContentBudgetLedger, hashBytes: Bool = false) throws -> Self {
        do {
            try budget.checkCancellation()
            guard let count = UInt64(exactly: bytes.count) else { throw budget.observe(.counterOverflow, phase: .admission) }
            let name = try _ContentAdmittedSourceName.admit(source, budget: budget)
            let region = try _ContentResidentRegion.admit(bytes: 512, lifetime: .init(onRelease: {}), budget: budget)
            let (input, gate, port) = try _ContentMemoryByteInputPort.operationBoundMemory(bytes: bytes, maxUnit: maxUnit, budget: budget, hashBytes: hashBytes)
            try region.check(budget: budget); try budget.checkCancellation()
            return .init(name: name, region: region, budget: budget, memoryByteCount: count, input: input, gate: gate, port: port)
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
