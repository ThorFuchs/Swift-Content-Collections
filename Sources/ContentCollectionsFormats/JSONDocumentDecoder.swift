import ContentCollectionsCore
import ContentCollectionsAcquisition
import JSON
import JSONStreaming

/// One owned copy of the restricted source chunk is admitted before passing it
/// to the public sibling. JSONStreaming copies a chunk before asking for the
/// next one; the previous source copy is held until that next request.
private struct JSONInput: AsyncSequence {
    typealias Element = JSONByteChunk
    let input: ContentByteInput
    let budget: _ContentBudgetLedger
    func makeAsyncIterator() -> Iterator { .init(source:input.makeAsyncIterator(),budget:budget) }
    struct Iterator: AsyncIteratorProtocol {
        var source: ContentByteInput.Iterator
        let budget: _ContentBudgetLedger
        var previous: ContentBudgetLease?
        mutating func next() async throws -> JSONByteChunk? {
            previous?.release(); previous = nil
            try budget.checkCancellation()
            guard let chunk = try await source.next() else { try budget.checkCancellation(); return nil }
            try budget.checkCancellation()
            let count = UInt64(chunk.count), (amount,overflow) = count.addingReportingOverflow(512)
            guard !overflow else { throw budget.observe(.counterOverflow,phase:.decoding) }
            let lease = try budget.reserve(.retainedBytes,amount:amount)
            do {
                var bytes: [UInt8] = []; bytes.reserveCapacity(chunk.count)
                try chunk.withUnsafeBytes { buffer in
                    var offset = 0; let quantum = Int(Swift.min(budget.cancellationQuantum,1024))
                    while offset < buffer.count {
                        try budget.checkCancellation(); let n = Swift.min(quantum,buffer.count-offset)
                        try budget.charge(.workUnits,amount:UInt64(n))
                        bytes.append(contentsOf:buffer[offset..<offset+n]); offset += n
                    }
                }
                try budget.checkCancellation(); previous = lease
                return JSONByteChunk(bytes)
            } catch { lease.release(); throw error }
        }
    }
}

/// This narrow box is called only by the decoder's exclusive reading state.
/// It is retained through every suspension; abort never mutates the iterator.
/// The annotation permits the selected sibling's non-Sendable iterator to cross
/// the async boundary, not concurrent calls or shared parser access.
private final class JSONIteratorOwner: @unchecked Sendable {
    typealias Stream = JSONValueSequence<JSONInput>
    private var iterator: Stream.Iterator
    init(_ iterator: Stream.Iterator) { self.iterator = iterator }
    func next() async throws -> JSON? {
        var current = iterator
        defer { iterator = current }
        return try await current.next()
    }
}

/// A decoded value retains the conservative native output region. It is not a
/// source record or completion receipt; callers retain this owner for aliases.
package final class _ContentJSONDocumentValue: Sendable {
    package let value: JSON
    package let effectiveLimits: JSONLimits
    private let region: _ContentResidentRegion
    fileprivate init(value:JSON,region:_ContentResidentRegion,effectiveLimits:JSONLimits) {
        self.value = value; self.region = region; self.effectiveLimits = effectiveLimits
    }
}

/// Issued only by the actual decoder after its strict grammar reaches EOF.
/// This is a private stage witness, not a completed source envelope.
package final class _ContentJSONTerminalEvidence: Sendable {
    private let attemptID: ContentSourceAttemptID
    private let region: _ContentResidentRegion
    private let budget: _ContentBudgetLedger
    package let effectiveOptionsRevision: [UInt8]
    fileprivate init(attemptID: ContentSourceAttemptID, region: _ContentResidentRegion,
                     budget: _ContentBudgetLedger, effectiveOptionsRevision: [UInt8]) {
        self.attemptID = attemptID; self.region = region; self.budget = budget
        self.effectiveOptionsRevision = effectiveOptionsRevision
    }
    package func verify(attemptID actual: ContentSourceAttemptID, budget receiving: _ContentBudgetLedger) throws {
        guard receiving === budget, actual == attemptID else { throw receiving.observe(.evidenceMismatch,phase:.acquisition) }
        try region.check(budget:receiving); try receiving.checkCancellation()
    }
}

/// One definition used by the real decoder and the profile identity codec.
package enum _ContentJSONDocumentDefinition {
    package static func limits(work: UInt64, numeric: UInt64, live: UInt64, quantum: UInt64) -> JSONLimits {
        var limits = JSONLimits.balanced
        limits[.workUnits] = work; limits[.numericWorkUnits] = numeric
        limits[.retainedBytes] = live; limits[.chunkBytes] = 262_144
        limits[.cancellationQuantum] = Swift.min(quantum,1024)
        return limits
    }
}

/// Private finite strict single-document JSONStreaming consumer. No source
/// receipt or decoder report is issued. The owning source must still prove
/// provider finalization and extraction completion.
package actor _ContentJSONDocumentDecoder {
    private enum State { case ready, reading, yielded, terminal, aborted, failed(ContentFailure) }
    private var state: State = .ready
    private typealias Stream = JSONValueSequence<JSONInput>
    private var iterator: JSONIteratorOwner?
    private let budget: _ContentBudgetLedger
    private var region: _ContentResidentRegion?
    package let nativeLimits: JSONLimits
    private let evidenceAttemptID: ContentSourceAttemptID?
    private var evidenceIssued = false
    #if DEBUG
    private var afterNative: (@Sendable () async -> Void)?
    package func _setAfterNative(_ hook: (@Sendable () async -> Void)?) { afterNative = hook }
    #endif
    package init(input:ContentByteInput,budget:_ContentBudgetLedger, evidenceAttemptID: ContentSourceAttemptID? = nil) throws {
        self.budget = budget
        self.evidenceAttemptID = evidenceAttemptID
        // No public JSONStreaming work report exists at this selected pin. The
        // whole admitted iterator-lifetime allowance is consumed once, even if
        // the native operation later fails. Region is retained by output owners.
        let call = try budget.admitUnreportedCall(work:8_000_000,numeric:4096,live:33_554_432,
                                                   minimumWork:8_000_000,minimumLive:33_554_432)
        var transferred = false
        defer { call.allowance.consumeRemaining(); if !transferred { call.retention.release() } }
        let region = try _ContentResidentRegion(lease:call.retention,lifetime:.init(onRelease:{}),budget:budget)
        transferred = true
        let limits = _ContentJSONDocumentDefinition.limits(work:call.work,numeric:call.numeric!,live:call.live,
                                                           quantum:budget.cancellationQuantum)
        self.region = region; nativeLimits = limits
        iterator = JSONIteratorOwner(Stream(JSONInput(input:input,budget:budget),options:.init(limits:limits,framing:.singleDocument)).makeAsyncIterator())
        try region.check(budget:budget); try budget.checkCancellation()
    }
    /// A nil result from another object or a public report cannot invoke this
    /// gateway: its own iterator must have reached its terminal state.
    package func terminalEvidence() throws -> _ContentJSONTerminalEvidence {
        switch state {
        case .failed(let failure): throw failure
        case .aborted: throw budget.snapshot().primary ?? ContentFailure(code:.sourceSessionAborted,phase:.decoding)
        case .terminal: break
        case .ready,.reading,.yielded: throw ContentFailure(code:.sourceNotExhausted,phase:.decoding)
        }
        guard let attemptID = evidenceAttemptID else {
            throw ContentFailure(code:.sourceNotExhausted,phase:.decoding)
        }
        guard !evidenceIssued else { throw ContentFailure(code:.concurrentSourceOperation,phase:.decoding) }
        try budget.checkCancellation()
        let revision = try _ContentJSONDocumentProfile.effectiveRevision(limits:nativeLimits,budget:budget)
        let owned = try _ContentResidentRegion.admit(bytes:512,lifetime:.init(onRelease:{}),budget:budget)
        try owned.check(budget:budget); try budget.checkCancellation()
        evidenceIssued = true
        return .init(attemptID:attemptID,region:owned,budget:budget,effectiveOptionsRevision:revision)
    }
    private func map(_ error:Error) -> ContentFailure {
        if let f = error as? ContentFailure { return budget.forward(f) }
        if let f = error as? ContentBudgetFailure { return budget.forward(f.failure) }
        if error is CancellationError { return budget.observe(.cancelled,phase:.decoding) }
        if let f = error as? JSONFailure {
            if f.category == .syntax { return budget.observe(f.code == .unexpectedEOF ? .incompleteSourceInput : .sourceDataRejected,phase:.decoding) }
            if f.category == .resource { return budget.observe(.limitExceeded,phase:.decoding,resource:f.resource.map(ContentFailure.Resource.init(json:))) }
            if f.category == .configuration { return budget.observe(.invalidProfileConfiguration,phase:.decoding) }
        }
        return budget.observe(.upstreamFailure,phase:.decoding)
    }
    package func next() async throws -> _ContentJSONDocumentValue? {
        switch state {
        case .reading: throw ContentFailure(code:.concurrentSourceOperation,phase:.decoding)
        case .terminal:
            do { try budget.checkCancellation(); return nil } catch { let cause = map(error); state = .failed(cause); throw cause }
        case .aborted: throw ContentFailure(code:.sourceSessionAborted,phase:.decoding)
        case .failed(let f): throw f
        case .ready,.yielded: break
        }
        let wasYielded: Bool = { if case .yielded = state { return true }; return false }()
        guard let current = iterator, let region else { throw budget.observe(.accountingFailure,phase:.decoding) }
        iterator = nil; state = .reading
        do {
            try region.check(budget:budget); try budget.checkCancellation()
            let value = try await current.next()
            #if DEBUG
            if let hook = afterNative { await hook() }
            #endif
            switch state {
            case .reading: try region.check(budget:budget); try budget.checkCancellation()
            case .failed(let f): throw f
            default: throw ContentFailure(code:.sourceSessionAborted,phase:.decoding)
            }
            iterator = current
            if let value {
                guard !wasYielded else { throw budget.observe(.invalidSourceReport,phase:.decoding) }
                state = .yielded; return .init(value:value,region:region,effectiveLimits:nativeLimits)
            }
            state = .terminal; iterator = nil; self.region = nil; return nil
        } catch {
            if case .aborted = state { throw ContentFailure(code:.sourceSessionAborted,phase:.decoding) }
            if case .failed(let f) = state { throw f }
            let cause = map(error); state = .failed(cause); iterator = nil; self.region = nil; throw cause
        }
    }
    package func abort() {
        switch state {
        case .aborted,.terminal: return
        case .failed: iterator = nil; region = nil
        case .ready,.reading,.yielded:
            if let cause = budget.snapshot().primary { state = .failed(cause) } else { state = .aborted }
            iterator = nil; region = nil
        }
    }
}
