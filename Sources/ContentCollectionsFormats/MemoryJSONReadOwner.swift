import ContentCollectionsCore
import ContentCollectionsAcquisition

/// A private operation owner joining the existing token-gated memory input and
/// strict JSON decoder. It has no host grant, public source/attempt identity, extractor,
/// coverage/consistency receipt, or source-envelope authority.
package actor _ContentMemoryJSONReadOwner {
    private enum State { case ready, reading, exhausted, finishing, finished, aborted, failed(ContentFailure) }
    private var state: State = .ready
    private let attempt: _ContentMemorySourceAttempt?
    private let gate: _ContentByteDemandGate
    private let port: _ContentMemoryByteInputPort
    private let decoder: _ContentJSONDocumentDecoder
    private let budget: _ContentBudgetLedger
    private let region: _ContentResidentRegion
    #if DEBUG
    private var afterDecode: (@Sendable () async -> Void)?
    private var afterProviderFinish: (@Sendable () async -> Void)?
    package func _setAfterDecode(_ hook: (@Sendable () async -> Void)?) { afterDecode = hook }
    package func _setAfterProviderFinish(_ hook: (@Sendable () async -> Void)?) { afterProviderFinish = hook }
    #endif
    package init(bytes: [UInt8], maxUnit: UInt64, budget: _ContentBudgetLedger, source: ContentSourceID? = nil) throws {
        self.budget = budget
        let region = try _ContentResidentRegion.admit(bytes:1024,lifetime:.init(onRelease:{}),budget:budget)
        let attempt = try source.map { try _ContentMemorySourceAttempt.open(source:$0,bytes:bytes,maxUnit:maxUnit,budget:budget) }
        let (input, gate, port): (ContentByteInput, _ContentByteDemandGate, _ContentMemoryByteInputPort)
        if let attempt { (input, gate, port) = (attempt.input, attempt.gate, attempt.port) }
        else { (input, gate, port) = try _ContentMemoryByteInputPort.operationBoundMemory(bytes:bytes,maxUnit:maxUnit,budget:budget) }
        let decoder = try _ContentJSONDocumentDecoder(input:input,budget:budget)
        try region.check(budget:budget); try budget.checkCancellation()
        self.attempt = attempt; self.gate = gate; self.port = port; self.decoder = decoder; self.region = region
    }
    package init(attempt: _ContentMemorySourceAttempt, budget: _ContentBudgetLedger) throws {
        self.budget = budget
        try attempt.check(budget: budget)
        let region = try _ContentResidentRegion.admit(bytes:1024,lifetime:.init(onRelease:{}),budget:budget)
        let decoder = try _ContentJSONDocumentDecoder(input:attempt.input,budget:budget)
        try region.check(budget:budget); try budget.checkCancellation()
        self.attempt = attempt; self.gate = attempt.gate; self.port = attempt.port
        self.decoder = decoder; self.region = region
    }
    private func map(_ error:Error) -> ContentFailure {
        if let f = error as? ContentFailure { return budget.forward(f) }
        if let f = error as? ContentBudgetFailure { return budget.forward(f.failure) }
        if error is CancellationError { return budget.observe(.cancelled,phase:.acquisition) }
        return budget.observe(.upstreamFailure,phase:.acquisition)
    }
    private func check(_ reading:Bool) throws {
        switch state {
        case .reading where reading, .finishing where !reading:
            try region.check(budget:budget); try budget.checkCancellation()
        case .failed(let cause): throw cause
        default: throw ContentFailure(code:.sourceSessionAborted,phase:.acquisition)
        }
    }
    package func next() async throws -> _ContentJSONDocumentValue? {
        switch state {
        case .reading,.finishing: throw ContentFailure(code:.concurrentSourceOperation,phase:.acquisition)
        case .finished: throw ContentFailure(code:.sourceSessionFinished,phase:.acquisition)
        case .aborted: throw ContentFailure(code:.sourceSessionAborted,phase:.acquisition)
        case .failed(let cause): throw cause
        case .exhausted:
            do { try region.check(budget:budget); try budget.checkCancellation(); return nil }
            catch { let cause=map(error); state = .failed(cause); throw cause }
        case .ready: break
        }
        state = .reading
        do {
            try check(true); let token = try await gate.begin(); try check(true)
            let value = try await decoder.next(); try check(true)
            #if DEBUG
            if let hook = afterDecode { await hook(); try check(true) }
            #endif
            try await gate.end(token); try check(true)
            state = value == nil ? .exhausted : .ready
            return value
        } catch {
            if case .aborted = state { throw ContentFailure(code:.sourceSessionAborted,phase:.acquisition) }
            if case .failed(let cause) = state { throw cause }
            let cause = map(error); state = .failed(cause)
            await gate.revoke(); await decoder.abort()
            throw cause
        }
    }
    /// Local provider counts only, after real decoder EOF and cursor finalize.
    /// This is not an extractor report or completed source observation.
    package func finish() async throws -> _ContentMemoryByteSummary {
        switch state {
        case .ready: throw ContentFailure(code:.sourceNotExhausted,phase:.acquisition)
        case .reading,.finishing: throw ContentFailure(code:.concurrentSourceOperation,phase:.acquisition)
        case .finished: throw ContentFailure(code:.sourceSessionFinished,phase:.acquisition)
        case .aborted: throw ContentFailure(code:.sourceSessionAborted,phase:.acquisition)
        case .failed(let cause): throw cause
        case .exhausted: break
        }
        state = .finishing
        do {
            try check(false); let summary = try await port.finish(); try check(false)
            #if DEBUG
            if let hook = afterProviderFinish { await hook(); try check(false) }
            #endif
            state = .finished; return summary
        } catch {
            if case .aborted = state { throw ContentFailure(code:.sourceSessionAborted,phase:.acquisition) }
            if case .failed(let cause) = state { throw cause }
            let cause = map(error); state = .failed(cause)
            await gate.revoke(); await decoder.abort(); throw cause
        }
    }
    package func abort() async {
        switch state {
        case .finished,.aborted: return
        case .failed: await gate.revoke(); await decoder.abort()
        case .ready,.reading,.exhausted,.finishing:
            if let cause = budget.snapshot().primary { state = .failed(cause) } else { state = .aborted }
            await gate.revoke(); await decoder.abort()
        }
    }
}
