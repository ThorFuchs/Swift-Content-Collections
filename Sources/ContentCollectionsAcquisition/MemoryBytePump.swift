import ContentCollectionsCore

/// One demand owner around the private memory cursor. It has no decoder,
/// extractor, grant or completed-source authority. Actor reentrancy is
/// explicitly guarded across the real cursor suspension.
package actor _ContentMemoryBytePump {
    private enum State { case ready, reading, exhausted, finishing, finished, aborted, failed(ContentFailure) }
    private var state: State = .ready
    private let cursor: _ContentMemoryByteCursor
    private let budget: _ContentBudgetLedger
    #if DEBUG
    private var afterClaim: (@Sendable () async -> Void)?
    private var afterFinish: (@Sendable () async -> Void)?
    package func _setAfterClaim(_ hook: (@Sendable () async -> Void)?) { afterClaim = hook }
    package func _setAfterFinish(_ hook: (@Sendable () async -> Void)?) { afterFinish = hook }
    #endif
    package init(bytes: [UInt8], budget: _ContentBudgetLedger, hashBytes: Bool = false) throws {
        self.budget = budget; cursor = try _ContentMemoryByteCursor(bytes: bytes, budget: budget, hashBytes: hashBytes)
    }
    private func map(_ error: Error) -> ContentFailure {
        if let f = error as? ContentFailure { return budget.forward(f) }
        if let f = error as? ContentBudgetFailure { return budget.forward(f.failure) }
        if error is CancellationError { return budget.observe(.cancelled, phase: .acquisition) }
        return budget.observe(.upstreamFailure, phase: .acquisition)
    }
    private func ensureReading() throws {
        switch state {
        case .reading: try budget.checkCancellation()
        case .failed(let cause): throw cause
        default: throw ContentFailure(code:.sourceSessionAborted, phase:.acquisition)
        }
    }
    package func next(maximumUnitBytes: UInt64) async throws -> _ContentMemoryByteChunk? {
        switch state {
        case .reading, .finishing: throw ContentFailure(code:.concurrentSourceOperation,phase:.acquisition)
        case .finished: throw ContentFailure(code:.sourceSessionFinished,phase:.acquisition)
        case .aborted: throw ContentFailure(code:.sourceSessionAborted,phase:.acquisition)
        case .failed(let error): throw error
        case .exhausted:
            do { try budget.checkCancellation(); return nil } catch { let cause = map(error); state = .failed(cause); throw cause }
        case .ready: break
        }
        state = .reading
        do {
            try ensureReading()
            #if DEBUG
            if let hook = afterClaim { await hook(); try ensureReading() }
            #endif
            let chunk = try await cursor.next(maximumUnitBytes:maximumUnitBytes)
            try ensureReading()
            state = chunk == nil ? .exhausted : .ready
            return chunk
        } catch {
            if case .aborted = state { throw ContentFailure(code:.sourceSessionAborted,phase:.acquisition) }
            if case .failed(let cause) = state { throw cause }
            let cause = map(error); state = .failed(cause); throw cause
        }
    }
    package func finish() async throws -> _ContentMemoryByteSummary {
        switch state {
        case .reading, .finishing: throw ContentFailure(code:.concurrentSourceOperation,phase:.acquisition)
        case .ready: throw ContentFailure(code:.sourceNotExhausted,phase:.acquisition)
        case .finished: throw ContentFailure(code:.sourceSessionFinished,phase:.acquisition)
        case .aborted: throw ContentFailure(code:.sourceSessionAborted,phase:.acquisition)
        case .failed(let error): throw error
        case .exhausted: break
        }
        state = .finishing
        do {
            try budget.checkCancellation()
            let summary = try await cursor.finish()
            #if DEBUG
            if let hook = afterFinish { await hook() }
            #endif
            switch state {
            case .finishing: try budget.checkCancellation()
            case .failed(let cause): throw cause
            default: throw ContentFailure(code:.sourceSessionAborted,phase:.acquisition)
            }
            state = .finished; return summary
        } catch {
            if case .aborted = state { throw ContentFailure(code:.sourceSessionAborted,phase:.acquisition) }
            if case .failed(let cause) = state { throw cause }
            let cause = map(error); state = .failed(cause); throw cause
        }
    }
    package func abort() async {
        switch state {
        case .finished, .aborted: return
        case .failed: await cursor.abort()
        case .ready, .reading, .exhausted, .finishing:
            if let cause = budget.snapshot().primary { state = .failed(cause) } else { state = .aborted }
            await cursor.abort()
        }
    }
}
