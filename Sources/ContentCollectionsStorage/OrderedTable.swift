import ContentCollectionsCore
import JSON

/// Finite private table policy. Local dimensions have no default diagnostic
/// registry entry; refusals use null resource. Actual ledger/JSON details survive.
package struct _SCCTLimits {
    package var rows: UInt64 = 10000
    package var pages: UInt64 = 4096
    package var proofBytes: UInt64 = 67108864
    package var keyBytes: UInt64 = 8192
    package var logicalKeyBytes: UInt64 = 8192
    package var queryBytes: UInt64 = 16384
    package var depth: UInt64 = 8
    package var outputBytes: UInt64 = 4194304
    package var resultRows: UInt64 = 1024
    package var rowBytes: UInt64 = 262144
    package init() {}
}
package enum _SCCTEvent: String { case entry, row, page, staged, fetch, fetched, payload, numeric, audit, hint, result }
package final class _SCCTOwner {
    package static let profile = "sccp-owner-logical-v1"
    package let physical: _SCCKOwner
    package let limits: _SCCTLimits
    package var budget: _ContentBudgetLedger { physical.budget }
    package var quantum: UInt64 { physical.quantum }
    #if DEBUG
    package var _probe: ((_SCCTEvent) -> Void)?
    #endif
    package init(budget: _ContentBudgetLedger, limits: _SCCTLimits = .init()) throws {
        self.limits = limits; physical = try .init(budget:budget)
        guard [limits.rows,limits.pages,limits.proofBytes,limits.keyBytes,limits.logicalKeyBytes,limits.queryBytes,limits.depth,limits.outputBytes,limits.resultRows,limits.rowBytes].allSatisfy({$0 <= UInt64(Int.max)}), limits.keyBytes <= 8192, limits.depth <= 64 else { throw physical.fail(.invalidProfileConfiguration) }
    }
    func event(_ event: _SCCTEvent) throws {
        try budget.checkCancellation()
        #if DEBUG
        _probe?(event)
        #endif
        try budget.checkCancellation()
    }
    func work(_ n: UInt64) throws { try physical.work(n) }
    func call() throws { try physical.invocation() }
    func fail(_ code: ContentFailureCode = .physicalObjectInvalid) -> ContentFailure { physical.fail(code) }
    func cap(_ n: UInt64, _ limit: UInt64) throws { try physical.cap(n,limit) }
    func add(_ a: UInt64, _ b: UInt64, physical: Bool = false) throws -> UInt64 { try self.physical.add(a,b,physical:physical) }
    func multiply(_ a: UInt64, _ b: UInt64) throws -> UInt64 {
        let (result,overflow)=a.multipliedReportingOverflow(by:b)
        guard !overflow else {throw fail(.counterOverflow)};return result
    }
    /// Exact raw order; bounded comparison work is charged before each quantum.
    func compare(_ a: [UInt8], _ b: [UInt8]) throws -> Int {
        var i = 0; let count = min(a.count,b.count)
        while i < count {
            let end = min(i+Int(quantum),count); try work(UInt64(end-i))
            while i < end { if a[i] != b[i] { return a[i] < b[i] ? -1 : 1 }; i += 1 }
        }
        try work(1); return a.count == b.count ? 0 : a.count < b.count ? -1 : 1
    }
    func append(_ bytes: ArraySlice<UInt8>, to output: inout [UInt8]) throws {
        var i = bytes.startIndex
        while i < bytes.endIndex { let end = min(i+Int(quantum),bytes.endIndex); try work(UInt64(end-i)); output.append(contentsOf:bytes[i..<end]); i = end }
    }
    func integer(_ value: UInt64, to output: inout [UInt8]) throws { try append(physical.u64(value)[...],to:&output) }
    func field(_ bytes: [UInt8], to output: inout [UInt8]) throws { try integer(UInt64(bytes.count),to:&output); try append(bytes[...],to:&output) }
}
/// Physical observations; neither a row semantic index nor an artifact issuer.
package struct _SCCPRow {
    package let key: [UInt8]
    package let blob: ContentBlobID
    package let root: _SCCKID
    package let length: UInt64
}
package struct _SCCPChild {
    package let first: [UInt8]
    package let last: [UInt8]
    package let rows: UInt64
    package let id: _SCCKID
}
package final class _SCCPPage {
    package let level: Int
    package let rows: [_SCCPRow]
    package let children: [_SCCPChild]
    package let total: UInt64
    package var first: [UInt8]? { level == 0 ? rows.first?.key : children.first?.first }
    package var last: [UInt8]? { level == 0 ? rows.last?.key : children.last?.last }
    private let lease: ContentBudgetLease
    init(level: Int, rows: [_SCCPRow], children: [_SCCPChild], total: UInt64, lease: ContentBudgetLease) {
        self.level=level;self.rows=rows;self.children=children;self.total=total;self.lease=lease
    }
}
package struct _SCCTDescriptor {
    package let profile: String
    package let height: Int
    package let rows: UInt64
    package let root: _SCCKID
}
/// One shared physical codec. Domain is explicit; no accepted constructor here.
package final class _SCCPCodec {
    let owner: _SCCTOwner
    package init(owner: _SCCTOwner) { self.owner = owner }
    func frame(_ level: Int, rows: [_SCCPRow] = [], children: [_SCCPChild] = []) throws -> [UInt8] {
        guard (0...64).contains(level), rows.count <= 819, children.count <= 1169 else {throw owner.fail()}
        var size=level == 0 ? 15:17
        for row in rows {try owner.work(1);guard row.key.count <= 8192 else {throw owner.fail()};size += 80+row.key.count}
        for child in children {try owner.work(1);guard child.first.count <= 8192,child.last.count <= 8192 else {throw owner.fail()};size += 56+child.first.count+child.last.count}
        guard size <= 65536 else {throw owner.fail()}
        try owner.work(level == 0 ? 7:9)
        var out: [UInt8] = [];out.reserveCapacity(size)
        out += [83,67,67,80,0,1,level == 0 ? 0 : 1]
        if level > 0 { out += [UInt8(level>>8),UInt8(truncatingIfNeeded:level)] }
        try owner.integer(UInt64(level == 0 ? rows.count : children.count),to:&out)
        for r in rows { try owner.field(r.key,to:&out); try owner.append(r.blob.bytes[...],to:&out); try owner.append(r.root.bytes[...],to:&out); try owner.integer(r.length,to:&out) }
        for c in children { try owner.field(c.first,to:&out); try owner.field(c.last,to:&out); try owner.integer(c.rows,to:&out); try owner.append(c.id.bytes[...],to:&out) }
        guard out.count <= 65536 else { throw owner.fail() };return out
    }
    package func pageID(_ bytes: [UInt8]) throws -> _SCCKID { try owner.physical.physicalID(bytes,domain:.tablePage) }
    package func parse(_ bytes: [UInt8]) throws -> _SCCPPage {
        try owner.call();guard bytes.count <= 65536 else { throw owner.fail() }
        let lease = try owner.budget.reserve(.retainedBytes,amount:524288)
        let reader = _SCCPWire(bytes,owner:owner)
        guard try reader.take(6) == [83,67,67,80,0,1] else { throw owner.fail() }
        let tag = try reader.int(1);guard tag <= 1 else { throw owner.fail() }
        let level = tag == 0 ? 0 : Int(try reader.int(2))
        guard tag == 0 || (1...64).contains(level) else { throw owner.fail() }
        let count = try reader.int(8)
        guard count <= UInt64(reader.remaining/(level == 0 ? 80 : 56)), level == 0 || count >= 2 else { throw owner.fail() }
        var rows: [_SCCPRow] = [], children: [_SCCPChild] = [], total: UInt64 = 0, previous: [UInt8]?
        for _ in 0..<Int(count) {
            let first = try reader.field(8192)
            if let previous, try owner.compare(previous,first) >= 0 { throw owner.fail() }
            if level == 0 {
                let blob = try ContentBlobID(verifiedBytes:reader.take(32)), root = try _SCCKID(reader.take(32)), length = try reader.int(8)
                rows.append(.init(key:first,blob:blob,root:root,length:length));total = try owner.add(total,1,physical:true);previous = first
            } else {
                let last = try reader.field(8192), childRows = try reader.int(8), id = try _SCCKID(reader.take(32))
                guard try owner.compare(first,last) <= 0, childRows > 0 else { throw owner.fail() }
                total = try owner.add(total,childRows,physical:true)
                children.append(.init(first:first,last:last,rows:childRows,id:id));previous = last
            }
        }
        guard reader.remaining == 0 else { throw owner.fail() }
        return .init(level:level,rows:rows,children:children,total:total,lease:lease)
    }
    func descriptor(_ value: _SCCTDescriptor) throws -> [UInt8] {
        let count=value.profile.utf8.prefix(129).count
        try owner.work(UInt64(count));guard count <= 128,(0...64).contains(value.height) else {throw owner.fail()}
        let label=Array(value.profile.utf8)
        try owner.work(6)
        var bytes:[UInt8]=[];bytes.reserveCapacity(56+count);bytes += [83,67,67,84,0,1];try owner.field(label,to:&bytes)
        try owner.append([UInt8(value.height>>8),UInt8(truncatingIfNeeded:value.height)][...],to:&bytes)
        try owner.integer(value.rows,to:&bytes);try owner.append(value.root.bytes[...],to:&bytes);return bytes
    }
    package func parseDescriptor(_ bytes: [UInt8]) throws -> _SCCTDescriptor {
        try owner.call();guard bytes.count <= 184 else { throw owner.fail() }
        let r = _SCCPWire(bytes,owner:owner);guard try r.take(6) == [83,67,67,84,0,1] else { throw owner.fail() }
        let label = try r.field(128);try owner.work(UInt64(label.count)*2);guard let profile=String(validating:label,as:UTF8.self) else { throw owner.fail() }
        let height = try r.int(2), rows = try r.int(8), root = try _SCCKID(r.take(32))
        guard height <= 64, r.remaining == 0 else { throw owner.fail() }
        return .init(profile:profile,height:Int(height),rows:rows,root:root)
    }
}
private final class _SCCPWire {
    let bytes: [UInt8];let owner: _SCCTOwner;var index = 0
    var remaining: Int { bytes.count-index }
    init(_ bytes: [UInt8], owner: _SCCTOwner) {self.bytes=bytes;self.owner=owner}
    func take(_ n: Int) throws -> [UInt8] {
        guard n <= remaining else { throw owner.fail() };var result:[UInt8]=[];result.reserveCapacity(n)
        try owner.append(bytes[index..<index+n],to:&result);index += n;return result
    }
    func int(_ n: Int) throws -> UInt64 { try take(n).reduce(0) { ($0<<8)|UInt64($1) } }
    func field(_ max: UInt64) throws -> [UInt8] {
        let count=try int(8);guard count <= max, count <= UInt64(remaining) else { throw owner.fail() };return try take(Int(count))
    }
}

private struct _SCCPRef {
    let child: _SCCPChild
    let level: Int
}
/// Reused by producer and full canonical audit. One greedy leaf and delayed
/// previous/current parent group per level; no corpus/level/page inventory.
private final class _SCCPPacker {
    final class Groups { var previous: [_SCCPRef]?;var current: [_SCCPRef]=[];var bytes=17 }
    let owner: _SCCTOwner
    let codec: _SCCPCodec
    let emit: (_SCCKObject) throws -> Void
    private var region: ContentBudgetLease?
    private var leaf: [_SCCPRow]=[]
    private var leafBytes=15
    private var groups: [Int:Groups]=[:]
    private var count: UInt64=0
    private var pages: UInt64=0
    private var previousKey: [UInt8]?
    #if DEBUG
    var peakGroups=0
    var rebalances: [Int:Int]=[:]
    #endif
    init(owner: _SCCTOwner, emit: @escaping (_SCCKObject) throws -> Void) throws {
        self.owner=owner;codec = .init(owner:owner);self.emit=emit
        region=try owner.budget.reserve(.retainedBytes,amount:(owner.limits.depth+1)*1048576)
    }
    func close() { leaf=[];groups=[:];previousKey=nil;region?.release();region=nil }
    deinit { close() }
    func append(_ row: _SCCPRow) throws {
        try owner.cap(UInt64(row.key.count),owner.limits.keyBytes)
        if let previousKey, try owner.compare(previousKey,row.key) >= 0 {throw owner.fail()}
        let next=try owner.add(count,1);try owner.cap(next,owner.limits.rows)
        let size=80+row.key.count
        if leafBytes+size > 65536 {try flushLeaf()}
        try owner.work(UInt64(size));leaf.append(row);leafBytes += size;count=next;previousKey=row.key
    }
    private func page(_ level: Int, rows: [_SCCPRow]=[], refs: [_SCCPRef]=[]) throws -> _SCCPRef {
        try owner.cap(UInt64(level),owner.limits.depth)
        pages=try owner.add(pages,1);try owner.cap(pages,owner.limits.pages)
        var frameSize=level == 0 ? 15:17
        var children:[_SCCPChild]=[]
        for row in rows {try owner.work(1);frameSize += 80+row.key.count}
        for ref in refs {try owner.work(1);frameSize += 56+ref.child.first.count+ref.child.last.count;children.append(ref.child)}
        let lease=try owner.budget.reserve(.retainedBytes,amount:UInt64(frameSize)*2+256)
        let bytes=try codec.frame(level,rows:rows,children:children), id=try codec.pageID(bytes)
        var total: UInt64=UInt64(rows.count)
        if level > 0 {for ref in refs {try owner.work(1);total=try owner.add(total,ref.child.rows)}}
        let first=level == 0 ? rows.first?.key ?? [] : refs.first!.child.first
        let last=level == 0 ? rows.last?.key ?? [] : refs.last!.child.last
        let object=_SCCKObject(id:id,bytes:bytes,lease:lease)
        try owner.call();try owner.event(.page);try emit(object);try owner.event(.staged)
        return .init(child:.init(first:first,last:last,rows:total,id:id),level:level)
    }
    private func flushLeaf() throws {
        let rows=leaf;leaf=[];leafBytes=15
        let ref=try page(0,rows:rows);try accept(ref,level:1)
    }
    private func accept(_ ref: _SCCPRef, level: Int) throws {
        guard level <= Int(owner.limits.depth)+1 else {throw owner.fail(.limitExceeded)}
        let size=56+ref.child.first.count+ref.child.last.count
        let group=groups[level] ?? Groups()
        if group.bytes+size > 65536 {
            if let previous=group.previous {
                // Remove retained state before callback/recursive propagation.
                group.previous=nil;groups[level]=group
                let parent=try page(level,refs:previous);try accept(parent,level:level+1)
            }
            group.previous=group.current;group.current=[];group.bytes=17
        }
        group.current.append(ref);group.bytes += size;groups[level]=group
        #if DEBUG
        peakGroups=max(peakGroups,groups.values.map{($0.previous == nil ? 0 : 1)+($0.current.isEmpty ? 0 : 1)}.reduce(0,+))
        #endif
    }
    func finish() throws -> _SCCPRef {
        if !leaf.isEmpty || count == 0 {try flushLeaf()}
        var level=1
        while level <= Int(owner.limits.depth)+1 {
            let group=groups.removeValue(forKey:level) ?? Groups()
            if group.previous == nil && group.current.count == 1 {
                guard groups.isEmpty, group.current[0].child.rows == count else {throw owner.fail()}
                return group.current[0] // collapse sole-child root, including empty
            }
            if var previous=group.previous {
                group.previous=nil // transfer unique array ownership before redistribution
                if group.current.count == 1 {
                    guard previous.count >= 3 else {throw owner.fail()}
                    group.current.insert(previous.removeLast(),at:0)
                    #if DEBUG
                    rebalances[level,default:0] += 1
                    #endif
                }
                try accept(page(level,refs:previous),level:level+1)
            }
            guard group.current.count >= 2 else {throw owner.fail()}
            try accept(page(level,refs:group.current),level:level+1)
            level += 1
        }
        throw owner.fail(.limitExceeded)
    }
}
package final class _SCCTLayout {
    package let descriptor: _SCCTDescriptor
    package let bytes: [UInt8]
    package let payload: _SCCKLayout
    private let lease: ContentBudgetLease
    fileprivate init(_ descriptor: _SCCTDescriptor, bytes: [UInt8], payload: _SCCKLayout, lease: ContentBudgetLease) {
        self.descriptor=descriptor;self.bytes=bytes;self.payload=payload;self.lease=lease
    }
}
package final class _SCCTBuilder {
    private enum State {case open,busy,terminal}
    private var state=State.open
    private let owner: _SCCTOwner
    private let stage: any _SCCKStage
    private let total: UInt64
    private let profile: String
    private let identity: _SCCIdentityCodec
    private var packer: _SCCPPacker?
    private var received: UInt64=0
    private var closed=false
    #if DEBUG
    package private(set) var _peakGroups=0
    package private(set) var _rebalances: [Int:Int]=[:]
    #endif
    package init(owner: _SCCTOwner, total: UInt64, stage: any _SCCKStage) throws {
        self.owner=owner;self.total=total;self.stage=stage;profile=_SCCIdentityCodec.profile;identity=try .init(owner:owner)
        try start()
    }
    package init(directory owner: _SCCTOwner, total: UInt64, stage: any _SCCKStage) throws {
        self.owner=owner;self.total=total;self.stage=stage;profile=_SCCDirectoryCodec.profile;identity=try .init(owner:owner)
        try start()
    }
    #if DEBUG
    /// Qualification-only raw-key profile; never accepted by the production typed gateway.
    package init(_testPhysical owner: _SCCTOwner, total: UInt64, stage: any _SCCKStage) throws {
        self.owner=owner;self.total=total;self.stage=stage;profile="scc.test.physical-row.v1";identity=try .init(owner:owner)
        try start()
    }
    #endif
    private func start() throws {
        do {try owner.call();try owner.event(.entry);try owner.cap(total,owner.limits.rows)
            packer=try .init(owner:owner,emit:{ [unowned self] object in
                try self.check();try self.stage.put(object);try self.check()
            })
            try owner.budget.checkCancellation()
        } catch {abort();throw owner.physical.map(error)}
    }
    private func check() throws {
        guard state == .busy else {throw owner.fail(.accountingFailure)};try owner.budget.checkCancellation()
    }
    private func abort() {packer?.close();packer=nil;if !closed {closed=true;stage.abort()}}
    deinit {abort()}
    private func step<T>(_ body: () throws -> T) throws -> T {
        guard state == .open else {state = .terminal;throw owner.fail(.accountingFailure)};state = .busy
        do {try owner.call();let result=try body();try check();state = .open;return result}
        catch {state = .terminal;abort();throw owner.physical.map(error)}
    }
    package func append(key: [UInt8], payload: _SCCIdentityPayload) throws {
        try step {
            try owner.event(.row);try owner.cap(UInt64(key.count),owner.limits.keyBytes)
            guard profile != _SCCDirectoryCodec.profile else {throw owner.fail(.artifactIntegrityFailure)}
            if profile == _SCCIdentityCodec.profile {try identity.key(key)}
            guard received < total, payload.belongs(to:stage) else {throw owner.fail(.artifactIntegrityFailure)}
            let a=payload.layout.anchor
            try owner.cap(a.total,owner.limits.rowBytes)
            try packer!.append(.init(key:key,blob:a.blob,root:a.root,length:a.total));received += 1
        }
    }
    package func append(key:[UInt8],payload:_SCCDirectoryPayload)throws {
        try step {
            try owner.event(.row);try owner.cap(UInt64(key.count),owner.limits.keyBytes)
            guard profile == _SCCDirectoryCodec.profile,received < total,payload.belongs(to:stage),
                  try owner.compare(key,payload.key) == 0 else {throw owner.fail(.artifactIntegrityFailure)}
            let a=payload.layout.anchor;try owner.cap(a.total,owner.limits.rowBytes)
            try packer!.append(.init(key:key,blob:a.blob,root:a.root,length:a.total));received += 1
        }
    }
    /// Charged producer boundary, including empty batches; rows still enter once
    /// through append. No sorted-after-collection or hidden source replay.
    package func checkpoint() throws {try step {try owner.event(.row)}}
    package func finish() throws -> _SCCTLayout {
        let result=try step {
            guard received == total else {throw owner.fail(.artifactIntegrityFailure)}
            let root=try packer!.finish()
            #if DEBUG
            _peakGroups=packer!.peakGroups;_rebalances=packer!.rebalances
            #endif
            let d=_SCCTDescriptor(profile:profile,height:root.level,rows:total,root:root.child.id)
            let lease=try owner.budget.reserve(.retainedBytes,amount:512)
            let bytes=try _SCCPCodec(owner:owner).descriptor(d)
            try check()
            let builder=try _SCCKBuilder(owner:owner.physical,total:UInt64(bytes.count),stage:_SCCTStageWindow(stage,owner:owner))
            try builder.append(bytes[...]);let payload=try builder.finish()
            try owner.call();try stage.finish();try check()
            try owner.event(.result);try check()
            return _SCCTLayout(d,bytes:bytes,payload:payload,lease:lease)
        }
        state = .terminal;closed=true;packer?.close();packer=nil;return result
    }
}

package protocol _SCCTHint: AnyObject {func locate(_ key:[UInt8])throws->_SCCKID?}
package struct _SCCTLoadedRow {
    package let reference: _SCCPRow
    package let value: _SCCTRowValue
    package var ordinal: UInt64? {if case .identity(let n)=value{return n};return nil}
    package var directory: _SCCDirectoryValue? {if case .directory(let v)=value{return v};return nil}
}
package enum _SCCTRowValue {case identity(UInt64),directory(_SCCDirectoryValue)}
package struct _SCCTPosition {package let key:[UInt8];package let ordinal:UInt64}
package final class _SCCTBatch {
    package let rows:[_SCCTLoadedRow]
    package let complete:Bool
    package let next:_SCCTPosition?
    package let hintMatched:Bool?
    private let lease:ContentBudgetLease
    fileprivate init(_ rows:[_SCCTLoadedRow],complete:Bool,next:_SCCTPosition?,lease:ContentBudgetLease,hintMatched:Bool?=nil) {
        self.rows=rows;self.complete=complete;self.next=next;self.lease=lease;self.hintMatched=hintMatched
    }
}
package final class _SCCTAudit {
    package let rows:UInt64
    package let complete=true
    private let lease:ContentBudgetLease
    fileprivate init(_ rows:UInt64,lease:ContentBudgetLease){self.rows=rows;self.lease=lease}
}
/// Gateway-specific closure classifier runs BEFORE the lower byte verifier can
/// latch missing as its primary. Actual backend/quota/cancel failures propagate.
final class _SCCTRowFetch: _SCCKFetch {
    let source:any _SCCKFetch
    let owner:_SCCTOwner
    init(_ source:any _SCCKFetch,owner:_SCCTOwner){self.source=source;self.owner=owner}
    func fetch(_ id:_SCCKID,maximumBytes:UInt64)throws->_SCCKObject? {
        do {
            guard let object=try source.fetch(id,maximumBytes:maximumBytes) else {throw missing()};return object
        } catch {
            let f=(error as? ContentFailure) ?? (error as? ContentBudgetFailure)?.failure
            if f?.code == .artifactClosureIncomplete {throw missing()};throw error
        }
    }
    private func missing()->ContentFailure {
        let first=owner.fail(.artifactIntegrityFailure)
        _ = owner.budget.forward(.init(code:.artifactClosureIncomplete,phase:.reading))
        return first
    }
}
package final class _SCCTReader {
    private let owner:_SCCTOwner
    private let source:any _SCCKFetch
    private let descriptor:_SCCTDescriptor
    private let layout:_SCCTLayout?
    private let hint:(any _SCCTHint)?
    private var observedPayload:_SCCKAnchor?
    private let codec:_SCCPCodec
    private var active=false
    private var fetches:UInt64=0,proofBytes:UInt64=0
    package init(owner:_SCCTOwner,layout:_SCCTLayout,source:any _SCCKFetch,hint:(any _SCCTHint)?=nil) {
        self.owner=owner;self.layout=layout;self.hint=hint;descriptor=layout.descriptor;self.source=source;codec = .init(owner:owner)
    }
    /// Non-issuing production observation reader, restricted to the closed directory
    /// profile. Full correspondence owner decides completion; this cannot mint a layout.
    init(directoryObservation owner:_SCCTOwner,descriptor:_SCCTDescriptor,payload:_SCCKAnchor,source:any _SCCKFetch) {
        self.owner=owner;self.layout=nil;self.hint=nil;self.descriptor=descriptor;self.source=source;codec = .init(owner:owner);observedPayload=payload
    }
    func observeDirectoryPoint(_ key:[UInt8])throws->_SCCTBatch {
        guard descriptor.profile == _SCCDirectoryCodec.profile else {throw owner.fail(.unsupportedRequiredProfile)}
        return try pointImpl(key,test:true)
    }
    func observeDirectoryAudit()throws->_SCCTAudit {
        guard descriptor.profile == _SCCDirectoryCodec.profile else {throw owner.fail(.unsupportedRequiredProfile)}
        return try auditImpl(test:true)
    }
    /// Authenticated identity observations only. No finalized-layout or census
    /// constructor is available here; the identity owner proves correspondence.
    convenience init(identityObservation owner:_SCCTOwner,descriptor:_SCCTDescriptor,payload:_SCCKAnchor,source:any _SCCKFetch) {
        self.init(directoryObservation:owner,descriptor:descriptor,payload:payload,source:source)
    }
    func observeIdentityPoint(_ key:[UInt8])throws->_SCCTBatch {
        guard descriptor.profile == _SCCIdentityCodec.profile else {throw owner.fail(.unsupportedRequiredProfile)}
        return try pointImpl(key,test:true)
    }
    func observeIdentityAudit(_ observe:((_SCCTLoadedRow)throws->Void)?=nil)throws->_SCCTAudit {
        guard descriptor.profile == _SCCIdentityCodec.profile else {throw owner.fail(.unsupportedRequiredProfile)}
        return try auditImpl(test:true,identityObservation:observe)
    }
    #if DEBUG
    /// Explicit unqualified proof/audit seam. It cannot issue a finalized layout,
    /// and normal point/range/audit entry points refuse without that layout.
    package init(_testUnqualified owner:_SCCTOwner,descriptor:_SCCTDescriptor,source:any _SCCKFetch) {
        self.owner=owner;self.layout=nil;self.hint=nil;self.descriptor=descriptor;self.source=source;codec = .init(owner:owner)
    }
    package func _testPoint(_ key:[UInt8])throws->_SCCTBatch {try pointImpl(key,test:true)}
    package func _testRange(lower:[UInt8],upper:[UInt8],rows:UInt64,bytes:UInt64)throws->_SCCTBatch {try rangeImpl(lower:lower,upper:upper,rows:rows,bytes:bytes,test:true)}
    package func _testAudit()throws->_SCCTAudit {try auditImpl(test:true)}
    #endif
    private func admitProfile(test:Bool) throws {
        if descriptor.profile == _SCCIdentityCodec.profile || descriptor.profile == _SCCDirectoryCodec.profile {return}
        #if DEBUG
        if test && descriptor.profile == "scc.test.physical-row.v1" {return}
        #endif
        throw owner.fail(.unsupportedRequiredProfile)
    }
    private func step<T>(test:Bool,_ body:()throws->T)throws->T {
        guard !active else {throw owner.fail(.accountingFailure)};active=true;defer{active=false}
        do {
            try owner.event(.entry);try owner.call()
            guard layout != nil || test else {throw owner.fail(.accountingFailure)}
            try admitProfile(test:test)
            guard (0...64).contains(descriptor.height) else {throw owner.fail()}
            try owner.cap(UInt64(descriptor.height),owner.limits.depth);try owner.cap(descriptor.rows,owner.limits.rows)
            fetches=0;proofBytes=0
            let proof=try owner.budget.reserve(.retainedBytes,amount:(owner.limits.depth+1)*524288)
            defer{proof.release()}
            if let layout {
                let actual=try _SCCKVerifier(owner:owner.physical,source:source).prepare(layout.payload.anchor,offset:0,length:layout.payload.anchor.total,full:true)
                let d=try codec.parseDescriptor(actual.bytes)
                guard d.profile == descriptor.profile,d.height == descriptor.height,d.rows == descriptor.rows,d.root == descriptor.root,actual.bytes == layout.bytes else {throw owner.fail(.artifactIntegrityFailure)}
            }
            if let a=observedPayload {
                let actual=try _SCCKVerifier(owner:owner.physical,source:_SCCTRowFetch(source,owner:owner)).prepare(a,offset:0,length:a.total,full:true)
                let d=try codec.parseDescriptor(actual.bytes)
                guard d.profile == descriptor.profile,d.height == descriptor.height,d.rows == descriptor.rows,d.root == descriptor.root else {throw owner.fail(.artifactIntegrityFailure)}
            }
            let result=try body();try owner.event(.result);return result
        } catch {throw owner.physical.map(error)}
    }
    private func page(_ id:_SCCKID,level:Int,binding:_SCCPChild?=nil)throws->_SCCPPage {
        try owner.call();fetches=try owner.add(fetches,1);try owner.cap(fetches,owner.limits.pages)
        try owner.event(.fetch)
        guard let object=try source.fetch(id,maximumBytes:65536) else {throw owner.fail(.artifactClosureIncomplete)}
        try owner.event(.fetched)
        guard object.bytes.count <= 65536 else {throw owner.fail()}
        proofBytes=try owner.add(proofBytes,UInt64(object.bytes.count));try owner.cap(proofBytes,owner.limits.proofBytes)
        guard try codec.pageID(object.bytes) == id else {throw owner.fail(.artifactIntegrityFailure)}
        let page=try codec.parse(object.bytes)
        guard page.level == level else {throw owner.fail()}
        if let binding {
            guard page.total == binding.rows,page.total > 0,let first=page.first,let last=page.last,
                  try owner.compare(first,binding.first) == 0,try owner.compare(last,binding.last) == 0 else {throw owner.fail()}
        } else {guard page.total == descriptor.rows else {throw owner.fail()}}
        withExtendedLifetime(object){};return page
    }
    private func path(_ key:[UInt8])throws->(page:_SCCPPage,base:UInt64,id:_SCCKID) {
        var id=descriptor.root,level=descriptor.height,binding:_SCCPChild?,base:UInt64=0
        while true {
            let p=try page(id,level:level,binding:binding)
            if level == 0 {return(p,base,id)}
            var selected=p.children.count-1
            for (i,child) in p.children.enumerated() {if try owner.compare(child.last,key) >= 0 {selected=i;break}}
            for i in 0..<selected {base=try owner.add(base,p.children[i].rows,physical:true)}
            binding=p.children[selected];id=binding!.id;level -= 1
        }
    }
    private func load(_ row:_SCCPRow,test:Bool)throws->_SCCTLoadedRow {
        try owner.cap(row.length,owner.limits.rowBytes);try owner.event(.payload)
        let identity=try _SCCIdentityCodec(owner:owner)
        if descriptor.profile == _SCCIdentityCodec.profile {try identity.key(row.key)}
        else if descriptor.profile != _SCCDirectoryCodec.profile {guard test else {throw owner.fail(.unsupportedRequiredProfile)}}
        let byteOwner=try _SCCKOwner(budget:owner.budget,rowPayload:true)
        // Height is derived, never supplied by an unqualified row cache.
        let anchor=_SCCKAnchor(blob:row.blob,total:row.length,root:row.root,height:_SCCKShape(total:row.length).height)
        let input=try _SCCKVerifier(owner:byteOwner,source:_SCCTRowFetch(source,owner:owner)).prepare(anchor,offset:0,length:row.length,full:true)
        let value:_SCCTRowValue
        if descriptor.profile == _SCCDirectoryCodec.profile {value = .directory(try _SCCDirectoryCodec(owner:owner).decode(input.bytes,key:row.key))}
        else {value = .identity(try identity.decode(input.bytes).ordinal)}
        withExtendedLifetime(input){};return .init(reference:row,value:value)
    }
    package func point(_ key:[UInt8])throws->_SCCTBatch {try pointImpl(key,test:false)}
    private func pointImpl(_ key:[UInt8],test:Bool)throws->_SCCTBatch {
        try step(test:test) {
            try owner.cap(UInt64(key.count),owner.limits.queryBytes)
            let lease=try owner.budget.reserve(.retainedBytes,amount:UInt64(key.count)*2+1024)
            var suggestion:_SCCKID?
            if let hint {try owner.call();try owner.event(.hint);suggestion=try hint.locate(key);try owner.budget.checkCancellation()}
            let found=try path(key)
            let matched=suggestion.map{$0 == found.id}
            for row in found.page.rows {
                let order=try owner.compare(row.key,key)
                if order == 0 {let loaded=try load(row,test:test);return _SCCTBatch([loaded],complete:true,next:nil,lease:lease,hintMatched:matched)}
                if order > 0 {break}
            }
            return _SCCTBatch([],complete:true,next:nil,lease:lease,hintMatched:matched)
        }
    }
    package func range(lower:[UInt8],upper:[UInt8],rows:UInt64,bytes:UInt64)throws->_SCCTBatch {
        try rangeImpl(lower:lower,upper:upper,rows:rows,bytes:bytes,test:false)
    }
    private func rangeImpl(lower:[UInt8],upper:[UInt8],rows:UInt64,bytes:UInt64,test:Bool)throws->_SCCTBatch {
        try step(test:test) {
            try owner.cap(UInt64(lower.count),owner.limits.queryBytes);try owner.cap(UInt64(upper.count),owner.limits.queryBytes)
            guard try owner.compare(lower,upper) <= 0 else {throw owner.fail(.invalidProfileConfiguration)}
            try owner.cap(rows,owner.limits.resultRows);try owner.cap(bytes,owner.limits.outputBytes)
            let region=try owner.add(owner.limits.keyBytes*2+512,try owner.add(try owner.add(bytes,bytes),owner.multiply(rows,512)))
            let lease=try owner.budget.reserve(.retainedBytes,amount:region)
            // Complete boundary leaves establish absence, including parent gaps.
            _ = try path(lower);_ = try path(upper)
            var output:[_SCCTLoadedRow]=[],used:UInt64=0,next:_SCCTPosition?
            func visit(_ id:_SCCKID,level:Int,binding:_SCCPChild?=nil,base:UInt64=0)throws {
                guard next == nil else {return}
                let p=try page(id,level:level,binding:binding)
                if level == 0 {
                    for (i,row) in p.rows.enumerated() {
                        if try owner.compare(row.key,lower) < 0 {continue}
                        if try owner.compare(row.key,upper) >= 0 {break}
                        let size=try owner.add(UInt64(row.key.count),row.length)
                        if UInt64(output.count) == rows || size > bytes-used {
                            guard !output.isEmpty else {throw owner.fail(.readLimitExceeded)}
                            next = .init(key:row.key,ordinal:try owner.add(base,UInt64(i),physical:true));return
                        }
                        output.append(try load(row,test:test));used=try owner.add(used,size)
                    }
                } else {
                    var position=base
                    for child in p.children {
                        if try owner.compare(child.last,lower) >= 0 && owner.compare(child.first,upper) < 0 {
                            try visit(child.id,level:level-1,binding:child,base:position)
                            if next != nil {return}
                        }
                        position=try owner.add(position,child.rows,physical:true)
                    }
                }
            }
            try visit(descriptor.root,level:descriptor.height)
            return _SCCTBatch(output,complete:next == nil,next:next,lease:lease)
        }
    }
    package func audit()throws->_SCCTAudit {try auditImpl(test:false)}
    private func auditImpl(test:Bool,identityObservation:((_SCCTLoadedRow)throws->Void)?=nil)throws->_SCCTAudit {
        try step(test:test) {
            let packer=try _SCCPPacker(owner:owner,emit:{_ in try self.owner.event(.audit)})
            defer{packer.close()}
            var count:UInt64=0
            func visit(_ id:_SCCKID,level:Int,binding:_SCCPChild?=nil)throws {
                let p=try page(id,level:level,binding:binding)
                if level == 0 {
                    for row in p.rows {
                        let loaded=try load(row,test:test);try identityObservation?(loaded);try packer.append(row)
                        count=try owner.add(count,1);try owner.cap(count,owner.limits.rows)
                    }
                } else {for child in p.children {try visit(child.id,level:level-1,binding:child)}}
            }
            try visit(descriptor.root,level:descriptor.height)
            let canonical=try packer.finish()
            guard canonical.child.id == descriptor.root,canonical.level == descriptor.height,count == descriptor.rows else {throw owner.fail()}
            let lease=try owner.budget.reserve(.retainedBytes,amount:256)
            return _SCCTAudit(count,lease:lease)
        }
    }
}
