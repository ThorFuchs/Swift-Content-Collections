import ContentCollectionsCore
import JSON
import _ContentDigestSupport

/// Private logical bounds. Zero denies usage, except a positive depth/quantum is
/// required. These are not public defaults or allocator/RSS promises.
package struct _SCCVLimits: Sendable {
    package var wireBytes: UInt64 = 262144
    package var nodes: UInt64 = 4096
    package var items: UInt64 = 4096
    package var stringBytes: UInt64 = 262144
    package var keyBytes: UInt64 = 65536
    package var textBytes: UInt64 = 262144
    package var depth: UInt64 = 64
    package var numberTokenBytes: UInt64 = 8192
    package var numberDigits: UInt64 = 4096
    package var absoluteExponent: UInt64 = 1000000
    package var quantum: UInt64 = 1024
    package init() {}
}
package enum _SCCVJSONCall: String { case admission, numberParse, numberRender, objectBuild, ordinalInteger, residentKey }
/// Selected before any call. No retry escalation or change to the old schedule.
package enum _SCCVCallPolicy:String { case standard = "sccv-owner-logical-v1", residentRoot = "sccv-json-resident-root-v1" }
/// Candidate call admission only. Selecting this does not attest the loaded
/// JSON binary or change the persisted codec/semantic profile. The existing
/// selected dependency continues to use the inherited schedule by default.
package enum _SCCVCompositionAccounting: String, Sendable {
    case inherited = "sccv-composition-inherited-v1"
    case json19Candidate = "sccv-composition-json19-candidate-v1"
}
/// Failure attribution only. Existing profiles retain their exact observations;
/// the new schema lane must not call a private wire/node cap a shared quota.
package enum _SCCVLocalCapProjection { case inherited, schemaIdentity }
package enum _SCCVEvent: Equatable {
    case entry, work, jsonAdmitted(_SCCVJSONCall), jsonEntered(_SCCVJSONCall), jsonReturned(_SCCVJSONCall)
    case cryptoAdmitted, cryptoBegin, cryptoBytes, cryptoUpdated, cryptoFinalize, cryptoResult
}

/// Trusted owning callers MUST retain the bundle for the lifetime of every
/// extracted copyable JSON/byte alias. Swift's copyable carriers cannot enforce
/// that protocol. No public value/handle or accepted artifact is returned here.
package final class _SCCVBytes: Sendable {
    package let bytes: [UInt8]
    fileprivate let region: ContentBudgetLease
    init(_ bytes: [UInt8], region: ContentBudgetLease) { self.bytes = bytes; self.region = region }
}
package final class _SCCVDecoded: Sendable {
    package let value: JSON
    private let region: ContentBudgetLease
    init(_ value: JSON, region: ContentBudgetLease) { self.value = value; self.region = region }
}
package final class _SCCVBlob {
    package let id: ContentBlobID
    private let region: ContentBudgetLease
    init(_ id: ContentBlobID, region: ContentBudgetLease) { self.id = id; self.region = region }
}
package struct _SCCVEncoded {
    package let wire: _SCCVBytes
    package let blob: _SCCVBlob
}

/// One owner-issued operation/ancestor tree, no reset or fresh-root retries.
package final class _SCCVCodec {
    package static let profile = "sccv-owner-logical-v1"
    package static let cryptoProfile = "scc-crypto-raw-owner-v1"
    let budget: _ContentBudgetLedger
    let limits: _SCCVLimits
    let callPolicy: _SCCVCallPolicy
    let compositionAccounting: _SCCVCompositionAccounting
    let regionBytes: UInt64
    let quantum: UInt64
    private let localCapProjection: _SCCVLocalCapProjection
    private let checkOwner: (() throws -> Void)?
    private var quantumWork: UInt64 = 0
    #if DEBUG
    package var _probe: ((_SCCVEvent) -> Void)?
    package private(set) var _lastNativeLimits: JSONLimits?
    package private(set) var _lastCryptoChunkBytes: UInt64?
    #endif
    package init(budget: _ContentBudgetLedger, limits: _SCCVLimits = .init(), callPolicy: _SCCVCallPolicy = .standard,
                 compositionAccounting: _SCCVCompositionAccounting? = nil,
                 localCapProjection: _SCCVLocalCapProjection = .inherited, checkOwner: (() throws -> Void)? = nil) throws {
        self.budget = budget; self.limits = limits; self.callPolicy = callPolicy
        self.compositionAccounting = compositionAccounting ?? (_ContentJSONEngineProfile.selected == .json19 ? .json19Candidate : .inherited)
        self.checkOwner = checkOwner
        self.localCapProjection = localCapProjection
        quantum = min(limits.quantum, budget.cancellationQuantum)
        let values = [limits.wireBytes, limits.nodes, limits.items, limits.stringBytes, limits.keyBytes, limits.textBytes,
                      limits.depth, limits.numberTokenBytes, limits.numberDigits, limits.absoluteExponent]
        guard values.allSatisfy({ $0 < UInt64(Int.max) }), limits.depth > 0, limits.depth <= 128,
              (1...1024).contains(limits.quantum), limits.absoluteExponent <= 1000000 else {
            throw budget.observe(.invalidProfileConfiguration, phase: .admission)
        }
        // v1 conservative logical region covers geometric output growth, borrowed
        // frame-to-String overlap, numeric lexeme/coefficient/render buffers,
        // containers, exact-key index/member metadata and bounded recursion frames.
        var size: UInt64 = 65536
        for (count, weight) in [(limits.wireBytes, UInt64(8)), (limits.nodes, 512), (limits.depth, 128)] {
            let (bytes, o1) = count.multipliedReportingOverflow(by: weight)
            let (next, o2) = size.addingReportingOverflow(bytes)
            guard !o1 && !o2 else { throw budget.observe(.counterOverflow, phase: .admission,
                resource: .init(metric: .retainedBytes, limit: UInt64(Int.max), attempted: nil, overflow: true)) }
            guard next < UInt64(Int.max) else { throw budget.observe(.limitExceeded, phase: .admission,
                resource: .init(metric: .retainedBytes, limit: UInt64(Int.max) - 1, attempted: next, overflow: false)) }
            size = next
        }
        regionBytes = size
    }
    func event(_ value: _SCCVEvent, after: Bool = true) throws {
        try budget.checkCancellation(); try checkOwner?()
        #if DEBUG
        _probe?(value) // No ledger lock is held over an owner/test callback.
        #endif
        if after { try budget.checkCancellation(); try checkOwner?() }
    }
    func work(_ units: UInt64 = 1) throws {
        precondition(units <= 1024) // Fixed framing or an owned bounded byte/node chunk.
        if units == 0 { try budget.checkCancellation(); return }
        var remaining = units
        while remaining > 0 {
            let count = min(remaining, quantum - quantumWork)
            try budget.charge(.workUnits, amount: count)
            quantumWork += count; remaining -= count
            if quantumWork == quantum { quantumWork = 0; try event(.work) }
        }
    }
    func fail(_ code: ContentFailureCode = .artifactEncodingInvalid) -> ContentFailure { budget.snapshot().primary ?? budget.observe(code, phase: .decoding) }
    func cap(_ amount: UInt64, _ maximum: UInt64, _ metric: ContentBudgetMetric = .outputBytes) throws {
        guard amount <= maximum else {
            if localCapProjection == .schemaIdentity {
                let actualCapacity = metric.kind == .capacity && budget.snapshot().caps[metric] == maximum
                throw budget.observe(.limitExceeded, phase: .schema,
                    resource: actualCapacity ? .init(metric: metric, limit: maximum, attempted: amount, overflow: false) : nil)
            }
            throw budget.observe(.limitExceeded, phase: .decoding,
                resource: .init(metric: metric, limit: maximum, attempted: amount, overflow: false))
        }
    }
    func adding(_ a: UInt64, _ b: UInt64) throws -> UInt64 {
        let (result, overflow) = a.addingReportingOverflow(b)
        guard !overflow else { throw budget.observe(.counterOverflow, phase: .decoding,
            resource: .init(metric: .workUnits, limit: UInt64.max, attempted: nil, overflow: true)) }
        return result
    }
    func map(_ error: Error) -> ContentFailure {
        if let failure = error as? ContentFailure { return budget.forward(failure) }
        if let failure = error as? ContentBudgetFailure { return budget.forward(failure.failure) }
        if error is CancellationError { return fail(.cancelled) }
        if let json = error as? JSONFailure {
            switch json.category {
            case .resource: return budget.observe(json.code == .counterOverflow ? .counterOverflow : .limitExceeded,
                phase: .decoding, resource: json.resource.map { .init(json: $0) })
            case .configuration: return fail(.invalidProfileConfiguration)
            case .syntax, .conversion: return fail()
            default: return fail(.upstreamFailure)
            }
        }
        if let digest = error as? SCCDigestFailure {
            switch digest {
            case .invalidPolicy: return fail(.invalidProfileConfiguration)
            case .capacity: return fail(.limitExceeded)
            case .overflow: return fail(.counterOverflow)
            case .cancelled: return fail(.cancelled)
            case .state, .lengthMismatch, .partCount: return fail(.accountingFailure)
            }
        }
        return fail(.upstreamFailure)
    }
    func json<T>(_ call: _SCCVJSONCall, keyBytes: UInt64? = nil, _ body: (JSONLimits) throws -> T) throws -> T {
        guard keyBytes == nil || (call == .residentKey && keyBytes! <= 1024) else { throw fail(.invalidProfileConfiguration) }
        try budget.charge(.operations, amount: 1)
        let requested: UInt64 = callPolicy == .residentRoot && (call == .admission || call == .objectBuild) ? 1048576 : 65536
        // JSON 1.9's composition completion retains a 424-byte statistics
        // report and charges work for all 49 counters. These are minimums for
        // the smallest actual admission, not a promise that larger values fit.
        // Clamp against every real ancestor; never top up or retry a failed call.
        let candidateComposition = compositionAccounting == .json19Candidate && call == .admission
        let attempt = try budget.admitUnreportedCall(work: requested, numeric: 4096, live: min(16777216, regionBytes),
            minimumWork: candidateComposition ? 51 : 1, minimumLive: candidateComposition ? 456 : 1)
        defer { attempt.allowance.consumeRemaining(); attempt.retention.release() }
        do {
            var native = JSONLimits.balanced // exact selected 49-value base
            native[.workUnits] = attempt.work; native[.numericWorkUnits] = attempt.numeric!
            native[.retainedBytes] = attempt.live; native[.maxDepth] = min(limits.depth, budget.snapshot().caps[.valueDepth]!)
            native[.nodes] = limits.nodes; native[.arrayItems] = limits.items; native[.objectMembers] = limits.items
            native[.inputBytes] = limits.wireBytes; native[.outputBytes] = limits.wireBytes
            native[.keyBytes] = min(keyBytes ?? limits.keyBytes, budget.snapshot().caps[.persistedJSONKeyBytes]!)
            native[.stringBytes] = limits.stringBytes; native[.aggregateTextBytes] = limits.textBytes
            native[.numberTokenBytes] = limits.numberTokenBytes; native[.numberDigits] = limits.numberDigits
            native[.absoluteExponent] = limits.absoluteExponent; native[.cancellationQuantum] = quantum
            try native.validate()
            #if DEBUG
            _lastNativeLimits = native // One fixed 49-value instrumentation slot.
            #endif
            try event(.jsonAdmitted(call))
            // No owner recheck after this DEBUG hook: a Task cancellation here
            // reaches the actual sibling's own checkpoint, then owner mapping.
            try event(.jsonEntered(call), after: false)
            let result = try body(native)
            try event(.jsonReturned(call))
            // The outer pre-reserved region already covers returned native data;
            // only synchronous scratch is released, never a reported peak/refund.
            return result
        } catch { throw map(error) }
    }
    func admit(_ value: JSON) throws -> JSON {
        try json(.admission) { options in try JSON.withComposition(limits: options) { scope in try scope.admitTrusted(value) }.result }
    }
    package func rawBlob(_ input: _SCCVBytes) throws -> _SCCVBlob {
        try event(.entry)
        let count = UInt64(input.bytes.count)
        try cap(count, limits.wireBytes)
        let updates = count / quantum + (count % quantum == 0 ? 0 : 1)
        let (scaled, overflow) = updates.multipliedReportingOverflow(by: 128)
        guard !overflow else { throw fail(.counterOverflow) }
        let cost = try adding(256, scaled)
        let chunk = Int(quantum)
        try budget.charge(.operations, amount: 1)
        let call = try budget.admitUnreportedCall(work: cost, numeric: nil, live: 5152, minimumWork: cost, minimumLive: 5152)
        var digest: SCCDigest?
        defer {
            digest = nil // Destroy context AND captured input before releasing ownership.
            call.allowance.consumeRemaining(); call.retention.release()
        }
        do {
            try event(.cryptoAdmitted)
            let resultLease = try budget.reserve(.retainedBytes, amount: 64)
            var transferred = false
            defer { if !transferred { resultLease.release() } }
            digest = try SCCDigest(rawByteCount: count, limits: .init(frameBytes: limits.wireBytes, parts: 0, labelBytes: 0, chunkBytes: quantum), boundary: { [input, self] boundary in
                withExtendedLifetime(input) {}
                switch boundary {
                case .begin: try event(.cryptoBegin)
                case .bytes(let bytes):
                    #if DEBUG
                    _lastCryptoChunkBytes = bytes
                    #endif
                    try work(bytes); try event(.cryptoBytes)
                case .finalize: try event(.cryptoFinalize)
                case .result: try event(.cryptoResult)
                }
            })
            try budget.checkCancellation() // actual context constructor returned
            for start in stride(from: 0, to: input.bytes.count, by: chunk) {
                try budget.checkCancellation()
                try digest!.update(input.bytes[start..<min(start + chunk, input.bytes.count)])
                try event(.cryptoUpdated) // actual opaque update returned
            }
            let bytes = try digest!.finalize()
            try budget.checkCancellation()
            let id = try ContentBlobID(verifiedBytes: bytes)
            try budget.checkCancellation()
            transferred = true
            return _SCCVBlob(id, region: resultLease)
        } catch { throw map(error) }
    }
}
