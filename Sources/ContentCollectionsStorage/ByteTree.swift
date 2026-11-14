import ContentCollectionsCore
import _ContentDigestSupport

package enum _SCCPhysicalDomain: String { case byteNode = "scc.byte-node.v1", tablePage = "scc.table-page.v1" }

/// CC04 logical-v1: finite private operation policy, not an allocator/RSS bound.
package struct _SCCKLimits {
    package var totalBytes: UInt64 = 33554432
    package var outputBytes: UInt64 = 33554432
    package var proofBytes: UInt64 = 67108864
    package var nodes: UInt64 = 4096
    package var frameBytes: UInt64 = 65559
    package var depth: UInt64 = 6
    package init() {}
}
package struct _SCCKID: Equatable, Hashable, Sendable {
    package let bytes: [UInt8]
    package var description: String { "o1-" + bytes.map { String(formatByte: $0) }.joined() }
    init(_ bytes: [UInt8]) throws {
        guard bytes.count == 32 else { throw ContentFailure(code: .physicalObjectInvalid, phase: .verification) }
        self.bytes = bytes
    }
}
private extension String {
    init(formatByte byte: UInt8) {
        let hex = Array("0123456789abcdef".utf8)
        self = String(decoding: [hex[Int(byte >> 4)], hex[Int(byte & 15)]], as: UTF8.self)
    }
}
package struct _SCCKShape {
    package let total: UInt64
    package let counts: [UInt64]
    package var height: Int { counts.count - 1 }
    package static func ceil(_ n: UInt64, _ d: UInt64) -> UInt64 { n / d + (n % d == 0 ? 0 : 1) }
    package init(total: UInt64) {
        self.total = total
        var levels = [max(1, Self.ceil(total, 65536))]
        while levels.last! > 1 { levels.append(Self.ceil(levels.last!, 256)) }
        counts = levels
    }
    /// No padded byte capacity is computed: a theoretical root span may be 2^64.
    package func extent(level: Int, firstLeaf: UInt64) -> (start: UInt64, length: UInt64, leaves: UInt64) {
        precondition(level >= 0 && level <= height && firstLeaf < counts[0])
        let capacity = UInt64(1) << (level * 8)
        let leaves = min(capacity, counts[0] - firstLeaf)
        let start = firstLeaf * 65536 // firstLeaf <= (U64.max-1)/65536
        let (padded, overflow) = leaves.multipliedReportingOverflow(by: 65536)
        return (start, overflow ? total - start : min(padded, total - start), leaves)
    }
}
package struct _SCCKChild { package let length: UInt64; package let id: _SCCKID }
package final class _SCCKNode {
    package let level: Int
    package let start: UInt64
    package let length: UInt64
    package let children: [_SCCKChild]
    package let payload: Range<Int> // Borrow frame through its owning object.
    private let lease: ContentBudgetLease
    init(level: Int, start: UInt64, length: UInt64, children: [_SCCKChild], payload: Range<Int>, lease: ContentBudgetLease) {
        self.level = level; self.start = start; self.length = length; self.children = children; self.payload = payload; self.lease = lease
    }
}
/// Retain this bundle while any extracted frame alias is live. Stage retention is
/// independently reserved for each emitted object, including provisional nodes.
package final class _SCCKObject {
    package let id: _SCCKID
    package let bytes: [UInt8]
    private let lease: ContentBudgetLease
    init(id: _SCCKID, bytes: [UInt8], lease: ContentBudgetLease) { self.id = id; self.bytes = bytes; self.lease = lease }
}
package protocol _SCCKStage: AnyObject {
    /// Immutable exact-ID put. Implementations must refuse conflicting bytes.
    func put(_ object: _SCCKObject) throws
    func finish() throws
    /// Close/abort session only; emitted objects may remain provisionally owned.
    func abort()
}
package protocol _SCCKFetch: AnyObject {
    /// Synchronous bounded borrowed frame; source owner retains bundle/aliases
    /// through return. Caller pre-reserves its proof/copy region before invocation.
    func fetch(_ id: _SCCKID, maximumBytes: UInt64) throws -> _SCCKObject?
}
package struct _SCCKAnchor {
    package let blob: ContentBlobID
    package let total: UInt64
    package let root: _SCCKID
    package let height: Int
    package init(blob: ContentBlobID, total: UInt64, root: _SCCKID, height: Int) {
        self.blob = blob; self.total = total; self.root = root; self.height = height
    }
}
/// A physical-completion fact, never an artifact/seal/read grant. Only finalizer
/// transition constructs this bundle; copying anchor observations cannot mint it.
package final class _SCCKLayout {
    package let anchor: _SCCKAnchor
    package let profile = "scck-1"
    private let lease: ContentBudgetLease
    fileprivate init(_ anchor: _SCCKAnchor, lease: ContentBudgetLease) { self.anchor = anchor; self.lease = lease }
}
package final class _SCCKPrepared {
    package let bytes: [UInt8]
    package let fullRawVerified: Bool
    private let lease: ContentBudgetLease
    fileprivate init(_ bytes: [UInt8], full: Bool, lease: ContentBudgetLease) { self.bytes = bytes; fullRawVerified = full; self.lease = lease }
}
/// A bounded byte observation, not a plan revision or an admission receipt.
/// The returned digest remains charged to the actual receiving ledger.
package final class _SCCPlanDigestObservation {
    package let bytes: [UInt8]
    private let lease: ContentBudgetLease
    fileprivate init(bytes: [UInt8], lease: ContentBudgetLease) {
        self.bytes = bytes; self.lease = lease
    }
}
/// Fixed S13 section names and their associated payload profiles. Selecting a
/// name here does not validate the supplied payload or admit a plan section.
package enum _SCCPlanSection: String, CaseIterable {
    case resources, decoders, sources, targets, stages, semantics, views
    case publications, exposures, policies, registrations
    package var payloadProfile: String { "plan-\(rawValue)-v1" }
}
/// A section-domain byte observation, never a section revision or receipt.
package final class _SCCPlanSectionDigestObservation {
    package let bytes: [UInt8]
    private let lease: ContentBudgetLease
    fileprivate init(bytes: [UInt8], lease: ContentBudgetLease) { self.bytes = bytes; self.lease = lease }
}
package enum _SCCKEvent: String {
    case entry, work, rawAdmitted, rawBegin, rawBytes, rawUpdated, rawFinalize, rawResult
    case nodeAdmitted, nodeBegin, nodeBytes, nodeUpdated, nodeFinalize, nodeResult
    case emission, emitted, stageFinish, stageFinished, fetch, fetched, result
}
/// Shared executing owner. No native/Crypto/stage/fetch callback runs under a
/// ledger lock. All opaque calls consume their whole admitted escrow.
package final class _SCCKOwner {
    package static let profile = "scck-owner-logical-v1"
    package static let builderRegion: UInt64 = 1048576
    package let budget: _ContentBudgetLedger
    package let limits: _SCCKLimits
    package let quantum: UInt64
    private let rowPayload: Bool
    #if DEBUG
    package var _probe: ((_SCCKEvent) -> Void)?
    package fileprivate(set) var _lastDigestChunkBytes: UInt64?
    package fileprivate(set) var _lastDigestByteCount: UInt64?
    package fileprivate(set) var _lastDigestCallWork: UInt64?
    #endif
    package init(budget: _ContentBudgetLedger, limits: _SCCKLimits = .init(), rowPayload: Bool = false) throws {
        self.budget = budget; self.limits = limits; self.rowPayload = rowPayload; quantum = budget.cancellationQuantum
        guard [limits.totalBytes, limits.outputBytes, limits.proofBytes, limits.nodes, limits.frameBytes].allSatisfy({ $0 <= UInt64(Int.max) }),
              limits.frameBytes <= 65559, limits.depth <= 6 else { throw budget.observe(.invalidProfileConfiguration, phase: .admission) }
    }
    func fail(_ code: ContentFailureCode) -> ContentFailure { budget.snapshot().primary ?? budget.observe(rowPayload && code == .physicalObjectInvalid ? .artifactIntegrityFailure : code, phase: .verification) }
    func map(_ error: Error) -> ContentFailure {
        if let f = error as? ContentFailure { return budget.forward(f) }
        if let f = error as? ContentBudgetFailure { return budget.forward(f.failure) }
        if error is CancellationError { return fail(.cancelled) }
        if let f = error as? SCCDigestFailure {
            switch f {
            case .invalidPolicy: return fail(.invalidProfileConfiguration)
            case .capacity: return fail(.limitExceeded)
            case .overflow: return fail(.counterOverflow)
            case .cancelled: return fail(.cancelled)
            default: return fail(.accountingFailure)
            }
        }
        return fail(.upstreamFailure)
    }
    func event(_ e: _SCCKEvent) throws {
        try budget.checkCancellation()
        #if DEBUG
        _probe?(e)
        #endif
        try budget.checkCancellation()
    }
    func work(_ count: UInt64) throws {
        var remaining = count
        while remaining > 0 { let n = min(quantum, remaining); try budget.charge(.workUnits, amount: n); remaining -= n; try event(.work) }
    }
    func invocation() throws { try budget.charge(.operations, amount: 1); try work(1) }
    func cap(_ n: UInt64, _ max: UInt64, code: ContentFailureCode = .limitExceeded) throws {
        guard n <= max else { throw fail(code) }
    }
    func add(_ a: UInt64, _ b: UInt64, physical: Bool = false) throws -> UInt64 {
        let (n, overflow) = a.addingReportingOverflow(b)
        guard !overflow else {
            if physical { throw fail(.physicalObjectInvalid) }
            throw fail(.counterOverflow)
        }
        return n
    }
    func u64(_ value: UInt64) -> [UInt8] { (0..<8).reversed().map { UInt8(truncatingIfNeeded: value >> ($0 * 8)) } }
    func parse(_ bytes: [UInt8]) throws -> _SCCKNode {
        try invocation()
        guard bytes.count <= 65559 else { throw fail(.physicalObjectInvalid) }
        try cap(UInt64(bytes.count), limits.frameBytes)
        let parseLease = try budget.reserve(.retainedBytes, amount: 65536) // fixed node/256-child metadata region
        try work(UInt64(bytes.count))
        var index = 0
        func take(_ n: Int) throws -> ArraySlice<UInt8> {
            guard n <= bytes.count - index else { throw fail(.physicalObjectInvalid) }
            defer { index += n }; return bytes[index..<index+n]
        }
        func integer(_ n: Int) throws -> UInt64 { try take(n).reduce(UInt64(0)) { ($0 << 8) | UInt64($1) } }
        guard Array(try take(6)) == [83,67,67,75,0,1] else { throw fail(.physicalObjectInvalid) }
        let tag = try integer(1)
        if tag == 0 {
            let start = try integer(8), length = try integer(8)
            _ = try add(start, length, physical: true)
            guard length <= 65536, length == UInt64(bytes.count-index) else { throw fail(.physicalObjectInvalid) }
            return .init(level: 0, start: start, length: length, children: [], payload: index..<bytes.count, lease: parseLease)
        }
        guard tag == 1 else { throw fail(.physicalObjectInvalid) }
        let level = try integer(2), start = try integer(8), length = try integer(8), count = try integer(8)
        guard (1...6).contains(level), (1...256).contains(count), count == UInt64((bytes.count-index)/40), (bytes.count-index)%40 == 0 else { throw fail(.physicalObjectInvalid) }
        _ = try add(start, length, physical: true)
        var children: [_SCCKChild] = [], sum: UInt64 = 0
        for _ in 0..<Int(count) {
            try work(40)
            let size = try integer(8)
            guard size > 0 else { throw fail(.physicalObjectInvalid) }
            sum = try add(sum, size, physical: true)
            children.append(.init(length: size, id: try _SCCKID(Array(take(32)))))
        }
        guard sum == length else { throw fail(.physicalObjectInvalid) }
        return .init(level: Int(level), start: start, length: length, children: children, payload: 0..<0, lease: parseLease)
    }
    func nodeID(_ bytes: [UInt8]) throws -> _SCCKID { try physicalID(bytes, domain: .byteNode) }
    func physicalID(_ bytes: [UInt8], domain: _SCCPhysicalDomain) throws -> _SCCKID {
        try cap(UInt64(bytes.count), limits.frameBytes)
        let hash = try _SCCKHash(owner: self, count: UInt64(bytes.count), node: true, domain: domain.rawValue)
        do {
            for start in stride(from: 0, to: bytes.count, by: Int(quantum)) { try hash.update(bytes[start..<min(start+Int(quantum),bytes.count)]) }
            return try _SCCKID(hash.finish())
        } catch { hash.close(); throw map(error) }
    }
    /// A continuation checksum is not a physical-object identity or authority.
    /// Reuses the same bounded, fully debited Crypto owner as the tree codec.
    func continuationChecksum(_ bytes: [UInt8]) throws -> [UInt8] {
        try cap(UInt64(bytes.count), 65536)
        let hash = try _SCCKHash(owner: self, count: UInt64(bytes.count), node: true, domain: "scc.continuation.v1")
        do {
            for start in stride(from: 0, to: bytes.count, by: Int(quantum)) {
                try hash.update(bytes[start..<min(start + Int(quantum), bytes.count)])
            }
            return try hash.finish()
        } catch { hash.close(); throw map(error) }
    }
    /// Hash borrowed, already owned bytes using S13's one-part plan domain.
    /// This primitive validates neither SCCV nor plan sections. Its caller must
    /// retain/account the input throughout the call; arbitrary bytes can never
    /// become an admitted plan, ContentRevisionID or completion authority here.
    package func planDigestObservation(_ bytes: [UInt8]) throws -> _SCCPlanDigestObservation {
        try budget.checkCancellation()
        try cap(UInt64(bytes.count), limits.totalBytes)
        let lease = try budget.reserve(.retainedBytes, amount: 128)
        let hash: _SCCKHash
        do { hash = try _SCCKHash(owner: self, count: UInt64(bytes.count), node: true, domain: "scc.plan.v1") }
        catch { lease.release(); throw map(error) }
        do {
            for start in stride(from: 0, to: bytes.count, by: Int(quantum)) {
                try hash.update(bytes[start..<min(start + Int(quantum), bytes.count)])
            }
            let digest = try hash.finish()
            try event(.result)
            return _SCCPlanDigestObservation(bytes: digest, lease: lease)
        } catch { hash.close(); lease.release(); throw map(error) }
    }
    /// Hash borrowed bytes using S13's exact three-part section domain. The
    /// caller owns the input during this synchronous operation. Payload parsing,
    /// typed classification and admission belong to their respective owners.
    package func planSectionDigestObservation(_ section: _SCCPlanSection, bytes: [UInt8]) throws -> _SCCPlanSectionDigestObservation {
        let label = "scc.plan-section.v1"
        try event(.entry); try cap(UInt64(bytes.count), limits.totalBytes)
        let resultLease = try budget.reserve(.retainedBytes, amount: 128)
        var transferred = false
        defer { if !transferred { resultLease.release() } }
        do {
            let scratch = try budget.reserve(.retainedBytes, amount:512)
            defer { scratch.release() }
            let name = Array(section.rawValue.utf8), profile = Array(section.payloadProfile.utf8)
            let counts = [UInt64(name.count), UInt64(profile.count), UInt64(bytes.count)]
            var payload: UInt64 = 0, updates = _SCCKShape.ceil(6,quantum) + 5 * _SCCKShape.ceil(8,quantum)
            updates = try add(updates, _SCCKShape.ceil(UInt64(label.utf8.count),quantum))
            for count in counts {
                payload = try add(payload,count); updates = try add(updates,_SCCKShape.ceil(count,quantum))
            }
            let (scaled, overflow) = updates.multipliedReportingOverflow(by:128)
            guard !overflow else { throw fail(.counterOverflow) }
            let cost = try add(256,scaled), frame = try add(payload,try add(46,UInt64(label.utf8.count)))
            try invocation()
            let call = try budget.admitUnreportedCall(work:cost,numeric:nil,live:5152,minimumWork:cost,minimumLive:5152)
            defer { call.allowance.consumeRemaining(); call.retention.release() }
            try event(.nodeAdmitted)
            let limits = try SCCDigestLimits(frameBytes:frame,parts:3,labelBytes:UInt64(label.utf8.count),chunkBytes:quantum)
            let digest = try SCCDigest(label:label,partCount:3,limits:limits) { [self] boundary in
                switch boundary {
                case .begin: try event(.nodeBegin)
                case .bytes(let count): try work(count); try event(.nodeBytes)
                case .finalize: try event(.nodeFinalize)
                case .result: try event(.nodeResult)
                }
            }
            for part in [name,profile,bytes] {
                try budget.checkCancellation(); try digest.beginPart(byteCount:UInt64(part.count))
                for start in stride(from:0,to:part.count,by:Int(quantum)) {
                    try budget.checkCancellation()
                    try digest.update(part[start..<min(start + Int(quantum),part.count)])
                    try event(.nodeUpdated)
                }
                try digest.endPart()
            }
            let result = try digest.finalize(); try event(.result)
            transferred = true
            return _SCCPlanSectionDigestObservation(bytes:result,lease:resultLease)
        } catch { throw map(error) }
    }
}
/// Actual SCCDigest context + pending full opaque debit + scratch lease. Raw
/// updates use the effective quantum within canonical leaves, independent of
/// source chunk splits. The default1024-byte schedule is unchanged.
private final class _SCCKHash {
    private let owner: _SCCKOwner
    private let node: Bool
    private var call: _ContentUnreportedCall?
    private var digest: SCCDigest?
    init(owner: _SCCKOwner, count: UInt64, node: Bool, domain: String = "scc.byte-node.v1") throws {
        self.owner = owner; self.node = node
        let quantum = owner.quantum
        let headers = node ? _SCCKShape.ceil(6,quantum) + 3 * _SCCKShape.ceil(8,quantum) + _SCCKShape.ceil(UInt64(domain.utf8.count),quantum) : 0
        // Raw input is updated at canonical leaf boundaries. A quantum such as
        // 13 does not divide65536, so each leaf's tail is a separate actual call.
        let payloadUpdates = node ? _SCCKShape.ceil(count,quantum)
            : count / 65536 * _SCCKShape.ceil(65536,quantum) + _SCCKShape.ceil(count % 65536,quantum)
        let updates = try owner.add(payloadUpdates, headers)
        let (scaled, overflow) = updates.multipliedReportingOverflow(by: 128)
        guard !overflow else { throw owner.fail(.counterOverflow) }
        let cost = try owner.add(256, scaled)
        try owner.invocation()
        call = try owner.budget.admitUnreportedCall(work: cost, numeric: nil, live: 5152, minimumWork: cost, minimumLive: 5152)
        do {
            try owner.event(node ? .nodeAdmitted : .rawAdmitted)
            let limits = try SCCDigestLimits(frameBytes: node ? owner.add(count, UInt64(30 + domain.utf8.count)) : count,
                                            parts: node ? 1 : 0, labelBytes: node ? UInt64(domain.utf8.count) : 0, chunkBytes: quantum)
            #if DEBUG
            owner._lastDigestChunkBytes = UInt64(limits.chunkBytes)
            owner._lastDigestCallWork = cost
            #endif
            let hook: (SCCDigestBoundary) throws -> Void = { [owner] boundary in
                switch boundary {
                case .begin: try owner.event(node ? .nodeBegin : .rawBegin)
                case .bytes(let n):
                    #if DEBUG
                    owner._lastDigestByteCount = n
                    #endif
                    try owner.work(n); try owner.event(node ? .nodeBytes : .rawBytes)
                case .finalize: try owner.event(node ? .nodeFinalize : .rawFinalize)
                case .result: try owner.event(node ? .nodeResult : .rawResult)
                }
            }
            if node {
                digest = try SCCDigest(label: domain, partCount: 1, limits: limits, boundary: hook)
                try owner.budget.checkCancellation(); try digest!.beginPart(byteCount: count)
            } else { digest = try SCCDigest(rawByteCount: count, limits: limits, boundary: hook) }
            try owner.budget.checkCancellation()
        } catch { close(); throw owner.map(error) }
    }
    func update(_ bytes: ArraySlice<UInt8>) throws {
        guard let digest else { throw owner.fail(.accountingFailure) }
        do { try owner.budget.checkCancellation(); try digest.update(bytes); try owner.event(node ? .nodeUpdated : .rawUpdated) }
        catch { close(); throw owner.map(error) }
    }
    func finish() throws -> [UInt8] {
        guard let digest else { throw owner.fail(.accountingFailure) }
        defer { close() }
        do {
            if node { try digest.endPart(); try owner.budget.checkCancellation() }
            let bytes = try digest.finalize(); try owner.budget.checkCancellation(); return bytes
        } catch { throw owner.map(error) }
    }
    func close() { digest = nil; call?.allowance.consumeRemaining(); call?.retention.release(); call = nil }
    deinit { close() }
}

/// Non-Sendable reference state machine. One leaf buffer and <=256 descriptors
/// per level (seven levels maximum); never retains emitted frames or raw input.
package final class _SCCKBuilder {
    private enum State { case open, busy, terminal }
    private var state = State.open
    private let owner: _SCCKOwner
    private let stage: any _SCCKStage
    private let shape: _SCCKShape
    private var region: ContentBudgetLease?
    private var raw: _SCCKHash?
    private var buffer: [UInt8] = []
    private struct Ref { let id: _SCCKID; let start: UInt64; let length: UInt64 }
    private var frontier: [[Ref]] = Array(repeating: [], count: 7)
    private var received: UInt64 = 0
    private var emitted: UInt64 = 0
    private var leafStart: UInt64 = 0
    private var sessionClosed = false
    #if DEBUG
    package private(set) var _peakBuffered = 0
    package private(set) var _peakFrontier = 0
    #endif
    package init(owner: _SCCKOwner, total: UInt64, stage: any _SCCKStage) throws {
        self.owner = owner; self.stage = stage; shape = .init(total: total)
        do {
            try owner.event(.entry); try owner.cap(total, owner.limits.totalBytes)
            try owner.cap(UInt64(shape.height), owner.limits.depth)
            region = try owner.budget.reserve(.retainedBytes, amount: _SCCKOwner.builderRegion)
            raw = try _SCCKHash(owner: owner, count: total, node: false)
        } catch { cleanup(abort: true); throw owner.map(error) }
    }
    private func cleanup(abort: Bool) {
        raw?.close(); raw = nil; buffer = []; frontier = Array(repeating: [],count:7)
        if !sessionClosed { sessionClosed = true; if abort { stage.abort() } }
        region?.release(); region = nil
    }
    deinit { cleanup(abort: true) }
    private func check() throws {
        guard state == .busy else { throw owner.fail(.accountingFailure) }
        try owner.budget.checkCancellation()
    }
    private func step<T>(_ body: () throws -> T) throws -> T {
        guard state == .open else { state = .terminal; throw owner.fail(.accountingFailure) }
        state = .busy
        do { try owner.invocation(); let result = try body(); try check(); state = .open; return result }
        catch { state = .terminal; cleanup(abort: true); throw owner.map(error) }
    }
    package func append(_ bytes: ArraySlice<UInt8>) throws {
        try step {
            // Empty calls are charged operation+work no-ops, never EOF/native update.
            try owner.cap(UInt64(bytes.count), 131072)
            let next = try owner.add(received, UInt64(bytes.count))
            guard next <= shape.total else { throw owner.fail(.artifactIntegrityFailure) }
            var index = bytes.startIndex
            while index < bytes.endIndex {
                let count = min(Int(owner.quantum), min(65536-buffer.count, bytes.endIndex-index))
                try owner.work(UInt64(count)); try check()
                buffer.append(contentsOf: bytes[index..<index+count]); index += count
                received += UInt64(count)
                #if DEBUG
                _peakBuffered = max(_peakBuffered,buffer.count)
                #endif
                if buffer.count == 65536 { try leaf() }
            }
        }
    }
    private func object(_ bytes: [UInt8], level: Int, start: UInt64, length: UInt64, lease: ContentBudgetLease) throws -> Ref {
        emitted = try owner.add(emitted, 1); try owner.cap(emitted, owner.limits.nodes)
        let id = try owner.nodeID(bytes)
        let object = _SCCKObject(id:id,bytes:bytes,lease:lease)
        try owner.invocation(); try owner.event(.emission); try check()
        try stage.put(object) // stage may retain this independently leased bundle
        try owner.event(.emitted); try check()
        return Ref(id:id,start:start,length:length)
    }
    private func leaf() throws {
        // Retain raw context/input until actual returns. Source bytes are consumed
        // once; both hashes observe this same owned buffer, no caller digest.
        for start in stride(from:0,to:buffer.count,by:Int(owner.quantum)) { try raw!.update(buffer[start..<min(start+Int(owner.quantum),buffer.count)]); try check() }
        let size = UInt64(buffer.count), frameSize = size+23
        try owner.cap(frameSize,owner.limits.frameBytes)
        let lease = try owner.budget.reserve(.retainedBytes,amount:frameSize*2+256)
        var transferred = false; defer { if !transferred { lease.release() } }
        try owner.work(23)
        var bytes = [UInt8](arrayLiteral:83,67,67,75,0,1,0) + owner.u64(leafStart) + owner.u64(size)
        for start in stride(from:0,to:buffer.count,by:Int(owner.quantum)) {
            let end = min(start+Int(owner.quantum),buffer.count); try owner.work(UInt64(end-start)); try check()
            bytes.append(contentsOf:buffer[start..<end])
        }
        // Mark transferred before callback: a failing stage may retain the bundle.
        transferred = true
        let ref = try object(bytes,level:0,start:leafStart,length:size,lease:lease)
        leafStart = try owner.add(leafStart,size); buffer.removeAll(keepingCapacity:true)
        try push(ref,level:0)
    }
    private func branch(_ refs: [Ref], level: Int) throws -> Ref {
        guard !refs.isEmpty && refs.count <= 256 && level <= shape.height else { throw owner.fail(.accountingFailure) }
        let size = UInt64(33+refs.count*40)
        try owner.cap(size,owner.limits.frameBytes)
        let lease = try owner.budget.reserve(.retainedBytes,amount:size*2+256)
        var transferred = false; defer { if !transferred { lease.release() } }
        var length: UInt64 = 0
        for r in refs { length = try owner.add(length,r.length) }
        try owner.work(33)
        var bytes: [UInt8] = [83,67,67,75,0,1,1,0,UInt8(level)] + owner.u64(refs[0].start) + owner.u64(length) + owner.u64(UInt64(refs.count))
        for r in refs { try owner.work(40); try check(); bytes += owner.u64(r.length); bytes += r.id.bytes }
        transferred = true
        return try object(bytes,level:level,start:refs[0].start,length:length,lease:lease)
    }
    private func push(_ ref: Ref, level: Int) throws {
        try owner.work(1); frontier[level].append(ref)
        #if DEBUG
        _peakFrontier = max(_peakFrontier,frontier.map(\.count).reduce(0,+))
        #endif
        if level < shape.height && frontier[level].count == 256 {
            let refs = frontier[level]; frontier[level] = []
            try push(branch(refs,level:level+1),level:level+1)
        }
    }
    package func finish() throws -> _SCCKLayout {
        let layout = try step {
            guard received == shape.total else { throw owner.fail(.artifactIntegrityFailure) }
            if !buffer.isEmpty || shape.total == 0 { try leaf() }
            if shape.height > 0 {
                for level in 0..<shape.height where !frontier[level].isEmpty {
                    let refs = frontier[level]; frontier[level] = []
                    try push(branch(refs,level:level+1),level:level+1)
                }
            }
            guard frontier[shape.height].count == 1, let root = frontier[shape.height].first,
                  root.start == 0 && root.length == shape.total else { throw owner.fail(.artifactIntegrityFailure) }
            let digest = try raw!.finish(); raw = nil; try check()
            let lease = try owner.budget.reserve(.retainedBytes,amount:256)
            try owner.invocation(); try owner.event(.stageFinish); try check()
            try stage.finish(); try owner.event(.stageFinished); try check()
            try owner.event(.result); try check()
            return try _SCCKLayout(.init(blob: ContentBlobID(verifiedBytes:digest),total:shape.total,root:root.id,height:shape.height),lease:lease)
        }
        state = .terminal; sessionClosed = true; cleanup(abort:false)
        return layout
    }
}

/// Proofs are checked against a trusted owner's expected physical anchor. Anchor
/// acceptance/binding to semantic records/seals belongs to later owner gateways.
package final class _SCCKVerifier {
    private let owner: _SCCKOwner
    private let source: any _SCCKFetch
    private var active = false
    #if DEBUG
    package private(set) var _lastPreparedCapacity: Int?
    #endif
    package init(owner: _SCCKOwner, source: any _SCCKFetch) { self.owner = owner; self.source = source }
    package func prepare(_ anchor: _SCCKAnchor, offset: UInt64, length: UInt64, full: Bool = false) throws -> _SCCKPrepared {
        guard !active else { throw owner.fail(.accountingFailure) }
        active = true; defer { active = false }
        do {
            try owner.event(.entry); try owner.invocation()
            let end = try owner.add(offset,length), shape = _SCCKShape(total:anchor.total)
            guard end <= anchor.total else { throw owner.budget.forward(.init(code:.readLimitExceeded,phase:.reading)) }
            guard anchor.height == shape.height else { throw owner.fail(.physicalObjectInvalid) }
            try owner.cap(UInt64(shape.height),owner.limits.depth)
            guard !full || (offset == 0 && length == anchor.total) else { throw owner.fail(.invalidProfileConfiguration) }
            try owner.cap(length,owner.limits.outputBytes)
            // Covers geometric output copy growth, bounded recursion descriptors,
            // and one fetched frame/parse/hash overlap per level before callback.
            let resultSize = try owner.add(256, try owner.add(length,length))
            let resultLease = try owner.budget.reserve(.retainedBytes,amount:resultSize)
            let proofLease = try owner.budget.reserve(.retainedBytes,amount:UInt64(shape.height+1)*262144)
            defer { proofLease.release() }
            var raw: _SCCKHash? = full ? try _SCCKHash(owner:owner,count:anchor.total,node:false) : nil
            defer { raw?.close() }
            var output: [UInt8] = []
            output.reserveCapacity(Int(length)) // H01: both result/proof regions already admitted.
            #if DEBUG
            _lastPreparedCapacity = output.capacity
            #endif
            try owner.budget.checkCancellation()
            var proofBytes: UInt64 = 0, fetched: UInt64 = 0
            func visit(_ id: _SCCKID, level: Int, firstLeaf: UInt64, root: Bool = false) throws {
                let extent = shape.extent(level:level,firstLeaf:firstLeaf)
                try owner.invocation(); fetched = try owner.add(fetched,1); try owner.cap(fetched,owner.limits.nodes)
                try owner.event(.fetch)
                guard let object = try source.fetch(id,maximumBytes:owner.limits.frameBytes) else { throw owner.fail(.artifactClosureIncomplete) }
                try owner.event(.fetched)
                try owner.cap(UInt64(object.bytes.count),owner.limits.frameBytes)
                proofBytes = try owner.add(proofBytes,UInt64(object.bytes.count)); try owner.cap(proofBytes,owner.limits.proofBytes)
                guard try owner.nodeID(object.bytes) == id else { throw owner.fail(.artifactIntegrityFailure) }
                let node = try owner.parse(object.bytes)
                guard node.level == level, node.start == extent.start, node.length == extent.length else { throw owner.fail(.physicalObjectInvalid) }
                if level == 0 {
                    if full {
                        for start in stride(from:node.payload.lowerBound,to:node.payload.upperBound,by:Int(owner.quantum)) { try raw!.update(object.bytes[start..<min(start+Int(owner.quantum),node.payload.upperBound)]) }
                    }
                    let lo = max(offset,node.start), hi = min(end,try owner.add(node.start,node.length,physical:true))
                    if lo < hi {
                        let start = node.payload.lowerBound+Int(lo-node.start), count = Int(hi-lo)
                        for i in stride(from:0,to:count,by:Int(owner.quantum)) {
                            let n = min(Int(owner.quantum),count-i); try owner.work(UInt64(n))
                            output.append(contentsOf:object.bytes[start+i..<start+i+n])
                        }
                    }
                } else {
                    let childLeaves = UInt64(1) << ((level-1)*8)
                    let count = Int(_SCCKShape.ceil(extent.leaves,childLeaves))
                    guard node.children.count == count else { throw owner.fail(.physicalObjectInvalid) }
                    for i in 0..<count {
                        try owner.work(1)
                        let childLeaf = firstLeaf+UInt64(i)*childLeaves
                        let expected = shape.extent(level:level-1,firstLeaf:childLeaf)
                        guard node.children[i].length == expected.length else { throw owner.fail(.physicalObjectInvalid) }
                        let intersects = length > 0 && offset < expected.start+expected.length && end > expected.start
                        if full || intersects { try visit(node.children[i].id,level:level-1,firstLeaf:childLeaf) }
                    }
                }
                withExtendedLifetime(object) {}
            }
            // Empty requests still verify root/layout, without unrelated fetches.
            try visit(anchor.root,level:shape.height,firstLeaf:0,root:true)
            guard UInt64(output.count) == length else { throw owner.fail(.artifactIntegrityFailure) }
            if full { guard try ContentBlobID(verifiedBytes:raw!.finish()) == anchor.blob else { throw owner.fail(.artifactIntegrityFailure) }; raw = nil }
            try owner.event(.result)
            return _SCCKPrepared(output,full:full,lease:resultLease)
        } catch { throw owner.map(error) }
    }
}
