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
    fileprivate init(port: _ContentMemoryByteInputPort) { self.port = port; claim = .init() }
    public func makeAsyncIterator() -> Iterator { .init(port: port, admitted: claim.claim()) }
    public struct Iterator: AsyncIteratorProtocol {
        private let port: _ContentMemoryByteInputPort
        private let admitted: Bool
        fileprivate init(port: _ContentMemoryByteInputPort, admitted: Bool) { self.port = port; self.admitted = admitted }
        public mutating func next() async throws -> ContentByteChunk? {
            guard admitted else { throw ContentFailure(code: .concurrentSourceOperation, phase: .acquisition) }
            return try await port.next()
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
    package static func memory(bytes: [UInt8], maxUnit: UInt64, budget: _ContentBudgetLedger) throws -> (ContentByteInput, _ContentMemoryByteInputPort) {
        guard maxUnit > 0 else { throw budget.observe(.invalidProfileConfiguration, phase: .admission) }
        let region = try _ContentResidentRegion.admit(bytes: 1024, lifetime: .init(onRelease: {}), budget: budget)
        let pump = try _ContentMemoryBytePump(bytes: bytes, budget: budget)
        try region.check(budget: budget); try budget.checkCancellation()
        let port = _ContentMemoryByteInputPort(pump: pump, budget: budget, region: region, maxUnit: maxUnit)
        return (ContentByteInput(port: port), port)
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
