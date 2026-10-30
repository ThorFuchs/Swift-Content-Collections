import ContentCollectionsCore
import _ContentDigestSupport

/// A private finite provider primitive, not a source session or completion
/// certificate. The owner supplies the already authorized in-memory bytes and
/// must retain this cursor while any provider operation is active.
package final class _ContentMemoryByteChunk: Sendable {
    package let sequence: UInt64
    package let bytes: [UInt8]
    private let lease: ContentBudgetLease
    fileprivate init(sequence: UInt64, bytes: [UInt8], lease: ContentBudgetLease) {
        self.sequence = sequence; self.bytes = bytes; self.lease = lease
    }
}

/// Local provider observations have no acquisition or sealing authority.
package struct _ContentMemoryByteSummary: Sendable {
    package let units: UInt64
    package let bytes: UInt64
    package let observedBlob: ContentBlobID?
    private let digestRegion: _ContentResidentRegion?
    fileprivate init(units: UInt64, bytes: UInt64, observedBlob: ContentBlobID?, digestRegion: _ContentResidentRegion?) {
        self.units = units; self.bytes = bytes; self.observedBlob = observedBlob; self.digestRegion = digestRegion
    }
}

package actor _ContentMemoryByteCursor {
    private enum State { case ready, exhausted, finished, aborted, failed(ContentFailure) }
    private var state: State = .ready
    private var input: [UInt8]?
    private var inputLease: ContentBudgetLease?
    private let budget: _ContentBudgetLedger
    private let hashBytes: Bool
    private var position = 0
    private var units: UInt64 = 0
    private var observedBytes: UInt64 = 0
    /// The fixed local limit is an explicit finite private profile, not an RSS
    /// promise or an increase to an ancestor's operational policy.
    package static let maximumInputBytes: UInt64 = 8_388_608
    package static let maximumChunkBytes: UInt64 = 262_144
    #if DEBUG
    package var _beforePublication: (@Sendable () throws -> Void)?
    private var _afterDigestUpdate: (@Sendable () throws -> Void)?
    package func _setAfterDigestUpdate(_ hook: (@Sendable () throws -> Void)?) { _afterDigestUpdate = hook }
    package func _setBeforePublication(_ hook: (@Sendable () throws -> Void)?) { _beforePublication = hook }
    #endif
    package init(bytes: [UInt8], budget: _ContentBudgetLedger, hashBytes: Bool = false) throws {
        self.budget = budget; self.hashBytes = hashBytes
        let count = UInt64(bytes.count)
        guard count <= Self.maximumInputBytes else { throw budget.observe(.sourceLimitExceeded, phase: .acquisition) }
        let (amount, overflow) = count.addingReportingOverflow(512)
        guard !overflow else { throw budget.observe(.counterOverflow, phase: .acquisition) }
        try budget.checkCancellation(); try budget.charge(.operations, amount: 1)
        let lease = try budget.reserve(.retainedBytes, amount: amount)
        do {
            try budget.checkCancellation()
            input = bytes; inputLease = lease
        } catch { lease.release(); throw error }
    }
    private func failure(_ error: Error) -> ContentFailure {
        if let f = error as? ContentFailure { return budget.forward(f) }
        if let f = error as? ContentBudgetFailure { return budget.forward(f.failure) }
        if error is CancellationError { return budget.observe(.cancelled, phase: .acquisition) }
        return budget.observe(.upstreamFailure, phase: .acquisition)
    }
    private func terminal(_ error: Error) -> ContentFailure {
        let cause = failure(error); state = .failed(cause); input = nil; inputLease = nil; return cause
    }
    package func next(maximumUnitBytes: UInt64) throws -> _ContentMemoryByteChunk? {
        switch state {
        case .exhausted:
            do { try budget.checkCancellation(); return nil } catch { throw terminal(error) }
        case .finished: throw ContentFailure(code: .sourceSessionFinished, phase: .acquisition)
        case .aborted: throw ContentFailure(code: .sourceSessionAborted, phase: .acquisition)
        case .failed(let cause): throw cause
        case .ready: break
        }
        do {
            try budget.checkCancellation(); try budget.charge(.operations, amount: 1)
            guard let input else { throw budget.observe(.accountingFailure, phase: .acquisition) }
            if position == input.count { state = .exhausted; return nil }
            guard maximumUnitBytes > 0 else { throw budget.observe(.sourceLimitExceeded, phase: .acquisition) }
            let count = min(UInt64(input.count - position), min(maximumUnitBytes, Self.maximumChunkBytes))
            guard let length = Int(exactly: count) else { throw budget.observe(.counterOverflow, phase: .acquisition) }
            let (leaseBytes, overflow) = count.addingReportingOverflow(512)
            guard !overflow else { throw budget.observe(.counterOverflow, phase: .acquisition) }
            let lease = try budget.reserve(.retainedBytes, amount: leaseBytes)
            do {
                // Source consumption is irreversible, even on a late failure.
                try budget.charge(.sourceBytes, amount: count)
                var bytes = [UInt8](); bytes.reserveCapacity(length)
                var offset = 0
                let quantum = Int(min(budget.cancellationQuantum, 1024))
                while offset < length {
                    try budget.checkCancellation()
                    let n = min(quantum, length - offset)
                    try budget.charge(.workUnits, amount: UInt64(n))
                    bytes.append(contentsOf: input[(position + offset)..<(position + offset + n)])
                    offset += n
                }
                let (nextUnits, uOverflow) = units.addingReportingOverflow(1)
                let (nextBytes, bOverflow) = observedBytes.addingReportingOverflow(count)
                guard !uOverflow && !bOverflow else { throw budget.observe(.counterOverflow, phase: .acquisition) }
                #if DEBUG
                try _beforePublication?()
                #endif
                try budget.checkCancellation()
                let result = _ContentMemoryByteChunk(sequence: units, bytes: bytes, lease: lease)
                position += length; units = nextUnits; observedBytes = nextBytes
                return result
            } catch { lease.release(); throw error }
        } catch { throw terminal(error) }
    }
    package func finish() throws -> _ContentMemoryByteSummary {
        switch state {
        case .ready: throw ContentFailure(code: .sourceNotExhausted, phase: .acquisition)
        case .finished: throw ContentFailure(code: .sourceSessionFinished, phase: .acquisition)
        case .aborted: throw ContentFailure(code: .sourceSessionAborted, phase: .acquisition)
        case .failed(let cause): throw cause
        case .exhausted: break
        }
        do {
            try budget.checkCancellation(); try budget.charge(.operations, amount: 1)
            var blob: ContentBlobID?
            var digestRegion: _ContentResidentRegion?
            if hashBytes {
                guard let input, position == input.count, observedBytes == UInt64(input.count) else {
                    throw budget.observe(.invalidSourceReport,phase:.acquisition)
                }
                let count = UInt64(input.count), quantum = min(budget.cancellationQuantum,1024)
                let updates = count / quantum + (count % quantum == 0 ? 0 : 1)
                let (scaled, overflow) = updates.multipliedReportingOverflow(by:128)
                let (cost, extraOverflow) = scaled.addingReportingOverflow(256)
                guard !overflow && !extraOverflow else { throw budget.observe(.counterOverflow,phase:.acquisition) }
                let resultRegion = try _ContentResidentRegion.admit(bytes:512,lifetime:.init(onRelease:{}),budget:budget)
                let call = try budget.admitUnreportedCall(work:cost,numeric:nil,live:5152,minimumWork:cost,minimumLive:5152)
                var digest: SCCDigest?
                defer { digest = nil; call.allowance.consumeRemaining(); call.retention.release() }
                let limits = try SCCDigestLimits(frameBytes:count,parts:0,labelBytes:0,chunkBytes:quantum)
                digest = try SCCDigest(rawByteCount:count,limits:limits) { [budget] event in
                    try budget.checkCancellation()
                    switch event {
                    case .bytes(let n): try budget.charge(.workUnits,amount:n)
                    case .begin,.finalize,.result: try budget.charge(.operations,amount:1)
                    }
                    try budget.checkCancellation()
                }
                for start in stride(from:0,to:input.count,by:Int(quantum)) {
                    try budget.checkCancellation()
                    try digest!.update(input[start..<min(start + Int(quantum),input.count)])
                    #if DEBUG
                    try _afterDigestUpdate?()
                    #endif
                }
                blob = try ContentBlobID(verifiedBytes:digest!.finalize())
                try resultRegion.check(budget:budget); try budget.checkCancellation()
                digestRegion = resultRegion
            }
            try budget.checkCancellation()
            let summary = _ContentMemoryByteSummary(units:units,bytes:observedBytes,observedBlob:blob,digestRegion:digestRegion)
            state = .finished; input = nil; inputLease = nil
            return summary
        } catch { throw terminal(error) }
    }
    package func abort() {
        switch state {
        case .finished, .aborted: return
        case .failed: input = nil; inputLease = nil // preserve the first terminal cause
        case .ready, .exhausted: input = nil; inputLease = nil; state = .aborted
        }
    }
}
