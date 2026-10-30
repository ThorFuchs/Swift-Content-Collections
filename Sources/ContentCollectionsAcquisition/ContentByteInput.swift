import ContentCollectionsCore
import Synchronization

/// A provider-owned immutable byte unit. Its admitted reservation remains live
/// while the chunk is retained. Borrowed bytes are valid only in the callback.
public struct ContentByteChunk: Sendable {
    private let owner: _ContentMemoryByteChunk
    public var sequence: UInt64 { owner.sequence }
    public var count: Int { owner.bytes.count }
    public func withUnsafeBytes<Result>(_ body: (UnsafeRawBufferPointer) throws -> Result) rethrows -> Result {
        try owner.bytes.withUnsafeBytes(body)
    }
    fileprivate init(owner: _ContentMemoryByteChunk) { self.owner = owner }
}

private final class ByteIteratorClaim: Sendable {
    private let claimed = Mutex(false)
    func claim() -> Bool {
        claimed.withLock { value in
            if value { return false }
            value = true; return true
        }
    }
}

/// A restricted one-iterator source input. Only an Acquisition owner can
/// construct it; it exposes no provider, grant or external I/O callback.
public struct ContentByteInput: AsyncSequence, Sendable {
    public typealias Element = ContentByteChunk
    private let port: _ContentMemoryByteInputPort
    private let claim: ByteIteratorClaim
    private let gate: _ContentByteDemandGate?
    fileprivate init(port: _ContentMemoryByteInputPort, gate: _ContentByteDemandGate? = nil) { self.port = port; self.gate = gate; claim = .init() }
    public func makeAsyncIterator() -> Iterator { .init(port: port, gate: gate, admitted: claim.claim()) }
    public struct Iterator: AsyncIteratorProtocol {
        private let port: _ContentMemoryByteInputPort
        private let admitted: Bool
        private let gate: _ContentByteDemandGate?
        fileprivate init(port: _ContentMemoryByteInputPort, gate: _ContentByteDemandGate?, admitted: Bool) { self.port = port; self.gate = gate; self.admitted = admitted }
        public mutating func next() async throws -> ContentByteChunk? {
            guard admitted else { throw ContentFailure(code: .concurrentSourceOperation, phase: .acquisition) }
            guard let gate else { return try await port.next() }
            let token = try await gate.beginPull()
            do {
                let chunk = try await port.next()
                try await gate.completePull(token)
                return chunk
            } catch { throw await gate.failPull(token, error: error) }
        }
    }
}

/// Private testable memory-input owner. The returned summary is not a source
/// completion receipt. The future source-session operation token must still be
/// connected before this can be supplied to a public decoder pipeline.
package actor _ContentMemoryByteInputPort {
    private enum State { case ready, reading, exhausted, finishing, finished, aborted, failed(ContentFailure) }
    private var state: State = .ready
    private let pump: _ContentMemoryBytePump
    private let budget: _ContentBudgetLedger
    private let region: _ContentResidentRegion
    private let maxUnit: UInt64
    private init(pump: _ContentMemoryBytePump, budget: _ContentBudgetLedger, region: _ContentResidentRegion, maxUnit: UInt64) {
        self.pump = pump; self.budget = budget; self.region = region; self.maxUnit = maxUnit
    }
    package static func memory(bytes: [UInt8], maxUnit: UInt64, budget: _ContentBudgetLedger, hashBytes: Bool = false) throws -> (ContentByteInput, _ContentMemoryByteInputPort) {
        guard maxUnit > 0 else { throw budget.observe(.invalidProfileConfiguration, phase: .admission) }
        let region = try _ContentResidentRegion.admit(bytes: 1024, lifetime: .init(onRelease: {}), budget: budget)
        let pump = try _ContentMemoryBytePump(bytes: bytes, budget: budget, hashBytes: hashBytes)
        try region.check(budget: budget); try budget.checkCancellation()
        let port = _ContentMemoryByteInputPort(pump: pump, budget: budget, region: region, maxUnit: maxUnit)
        return (ContentByteInput(port: port), port)
    }
    package static func operationBoundMemory(bytes: [UInt8], maxUnit: UInt64, budget: _ContentBudgetLedger, hashBytes: Bool = false) throws -> (ContentByteInput, _ContentByteDemandGate, _ContentMemoryByteInputPort) {
        let (_, port) = try memory(bytes: bytes, maxUnit: maxUnit, budget: budget, hashBytes: hashBytes)
        let gate = try _ContentByteDemandGate(port:port,budget:budget,grant:nil,attemptID:nil,maxUnit:maxUnit)
        return (ContentByteInput(port:port,gate:gate),gate,port)
    }
    package static func bindMemory(port: _ContentMemoryByteInputPort, maxUnit: UInt64, budget: _ContentBudgetLedger,
                                   grant: _ContentMemorySourceGrant, attemptID: ContentSourceAttemptID) throws -> (ContentByteInput, _ContentByteDemandGate) {
        try grant.check(attemptID:attemptID,maximumUnitBytes:maxUnit,port:port,budget:budget)
        let gate = try _ContentByteDemandGate(port:port,budget:budget,grant:grant,attemptID:attemptID,maxUnit:maxUnit)
        try grant.claim(attemptID:attemptID,maximumUnitBytes:maxUnit,port:port,budget:budget)
        return (ContentByteInput(port:port,gate:gate),gate)
    }
    private func map(_ error: Error) -> ContentFailure {
        if let f = error as? ContentFailure { return budget.forward(f) }
        if let f = error as? ContentBudgetFailure { return budget.forward(f.failure) }
        if error is CancellationError { return budget.observe(.cancelled, phase: .acquisition) }
        return budget.observe(.upstreamFailure, phase: .acquisition)
    }
    private func check(_ reading: Bool) throws {
        switch state {
        case .reading where reading, .finishing where !reading: try region.check(budget: budget); try budget.checkCancellation()
        case .failed(let error): throw error
        default: throw ContentFailure(code: .sourceSessionAborted, phase: .acquisition)
        }
    }
    fileprivate func next() async throws -> ContentByteChunk? {
        switch state {
        case .reading, .finishing: throw ContentFailure(code: .concurrentSourceOperation, phase: .acquisition)
        case .finished: throw ContentFailure(code: .sourceSessionFinished, phase: .acquisition)
        case .aborted: throw ContentFailure(code: .sourceSessionAborted, phase: .acquisition)
        case .failed(let error): throw error
        case .exhausted:
            do { try region.check(budget: budget); try budget.checkCancellation(); return nil }
            catch { let cause = map(error); state = .failed(cause); throw cause }
        case .ready: break
        }
        state = .reading
        do {
            try check(true)
            let chunk = try await pump.next(maximumUnitBytes: maxUnit)
            try check(true)
            guard let chunk else { state = .exhausted; return nil }
            let result = ContentByteChunk(owner: chunk)
            try check(true); state = .ready; return result
        } catch {
            if case .aborted = state { throw ContentFailure(code: .sourceSessionAborted, phase: .acquisition) }
            if case .failed(let cause) = state { throw cause }
            let cause = map(error); state = .failed(cause); throw cause
        }
    }
    package func finish() async throws -> _ContentMemoryByteSummary {
        switch state {
        case .ready: throw ContentFailure(code: .sourceNotExhausted, phase: .acquisition)
        case .reading, .finishing: throw ContentFailure(code: .concurrentSourceOperation, phase: .acquisition)
        case .finished: throw ContentFailure(code: .sourceSessionFinished, phase: .acquisition)
        case .aborted: throw ContentFailure(code: .sourceSessionAborted, phase: .acquisition)
        case .failed(let error): throw error
        case .exhausted: break
        }
        state = .finishing
        do {
            try check(false); let summary = try await pump.finish(); try check(false)
            state = .finished; return summary
        } catch {
            if case .aborted = state { throw ContentFailure(code: .sourceSessionAborted, phase: .acquisition) }
            if case .failed(let cause) = state { throw cause }
            let cause = map(error); state = .failed(cause); throw cause
        }
    }
    package func abort() async {
        switch state {
        case .finished, .aborted: return
        case .failed: await pump.abort()
        case .ready, .reading, .exhausted, .finishing:
            if let cause = budget.snapshot().primary { state = .failed(cause) } else { state = .aborted }
            await pump.abort()
        }
    }
    #if DEBUG
    package func _setAfterClaim(_ hook: (@Sendable () async -> Void)?) async { await pump._setAfterClaim(hook) }
    package func _testNext() async throws -> ContentByteChunk? { try await next() }
    #endif
}

/// An invocation-local demand capability; it is neither a grant nor a source
/// completion receipt. Its lease follows any retained alias after revocation.
package final class _ContentByteDemandToken: Sendable {
    private let region: _ContentResidentRegion
    fileprivate init(region: _ContentResidentRegion) { self.region = region }
}

/// Private operation gate for the memory-input prerequisite. The later source
/// session must bind this gate to actual source/attempt authority and recheck
/// after the decoder returns; this gate cannot issue a completed source.
package actor _ContentByteDemandGate {
    private enum State { case idle, active(_ContentByteDemandToken, pulling: Bool), revoked, failed(ContentFailure) }
    private var state: State = .idle
    private let port: _ContentMemoryByteInputPort
    private let budget: _ContentBudgetLedger
    private let region: _ContentResidentRegion
    private let grant: _ContentMemorySourceGrant?
    private let attemptID: ContentSourceAttemptID?
    private let maxUnit: UInt64
    fileprivate init(port: _ContentMemoryByteInputPort, budget: _ContentBudgetLedger,
                     grant: _ContentMemorySourceGrant?, attemptID: ContentSourceAttemptID?, maxUnit: UInt64) throws {
        self.port = port; self.budget = budget; self.grant = grant; self.attemptID = attemptID; self.maxUnit = maxUnit
        region = try _ContentResidentRegion.admit(bytes: 1024, lifetime: .init(onRelease: {}), budget: budget)
    }
    private func healthy() throws {
        try region.check(budget: budget)
        if let grant, let attemptID { try grant.check(attemptID:attemptID,maximumUnitBytes:maxUnit,port:port,budget:budget) }
        try budget.checkCancellation()
    }
    private func map(_ error: Error) -> ContentFailure {
        if let f = error as? ContentFailure { return budget.forward(f) }
        if let f = error as? ContentBudgetFailure { return budget.forward(f.failure) }
        if error is CancellationError { return budget.observe(.cancelled, phase: .acquisition) }
        return budget.observe(.upstreamFailure, phase: .acquisition)
    }
    package func begin() throws -> _ContentByteDemandToken {
        switch state {
        case .active: throw ContentFailure(code: .concurrentSourceOperation, phase: .acquisition)
        case .revoked: throw ContentFailure(code: .sourceSessionAborted, phase: .acquisition)
        case .failed(let cause): throw cause
        case .idle: break
        }
        do {
            try healthy(); try budget.charge(.operations, amount: 1)
            let owned = try _ContentResidentRegion.admit(bytes: 256, lifetime: .init(onRelease: {}), budget: budget)
            try owned.check(budget: budget); try healthy()
            let token = _ContentByteDemandToken(region: owned)
            state = .active(token, pulling: false); return token
        } catch { let cause = map(error); state = .failed(cause); throw cause }
    }
    fileprivate func beginPull() throws -> _ContentByteDemandToken {
        switch state {
        case .idle, .revoked: throw ContentFailure(code: .sourceSessionAborted, phase: .acquisition)
        case .failed(let cause): throw cause
        case .active(_, true): throw ContentFailure(code: .concurrentSourceOperation, phase: .acquisition)
        case .active(let token, false):
            do { try healthy(); state = .active(token, pulling: true); return token }
            catch { let cause = map(error); state = .failed(cause); throw cause }
        }
    }
    fileprivate func completePull(_ token: _ContentByteDemandToken) throws {
        switch state {
        case .active(let active, true) where active === token:
            do { try healthy(); state = .active(token, pulling: false) }
            catch { let cause = map(error); state = .failed(cause); throw cause }
        case .failed(let cause): throw cause
        case .revoked: throw ContentFailure(code: .sourceSessionAborted, phase: .acquisition)
        default: throw ContentFailure(code: .evidenceMismatch, phase: .acquisition)
        }
    }
    fileprivate func failPull(_ token: _ContentByteDemandToken, error: Error) -> ContentFailure {
        switch state {
        case .failed(let cause): return cause
        case .revoked: return ContentFailure(code: .sourceSessionAborted, phase: .acquisition)
        case .active(let active, _) where active === token:
            let cause = map(error); state = .failed(cause); return cause
        default: return ContentFailure(code: .evidenceMismatch, phase: .acquisition)
        }
    }
    package func end(_ token: _ContentByteDemandToken) throws {
        switch state {
        case .active(let active, false) where active === token:
            do { try healthy(); state = .idle }
            catch { let cause = map(error); state = .failed(cause); throw cause }
        case .active(let active, true) where active === token:
            throw ContentFailure(code: .concurrentSourceOperation, phase: .acquisition)
        case .failed(let cause): throw cause
        case .revoked: throw ContentFailure(code: .sourceSessionAborted, phase: .acquisition)
        default: throw ContentFailure(code: .evidenceMismatch, phase: .acquisition)
        }
    }
    package func revoke() async {
        switch state {
        case .revoked: return
        case .failed: await port.abort()
        case .idle, .active:
            if let cause = budget.snapshot().primary { state = .failed(cause) } else { state = .revoked }
            await port.abort()
        }
    }
}
