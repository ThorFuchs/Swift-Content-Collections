import ContentCollectionsCore
import JSON

/// Declared physical projection, never Compiler's public identity policy or a
/// semantic/origin-evidence receipt. Constructing this request grants no authority.
package enum _SCCIdentityPolicy: Sendable {case none,optional([ContentPathSegment]),required([ContentPathSegment]),origin}
package struct _SCCIdentityRequest {
    package let generation:ContentGenerationID
    package let collection:ContentCollectionID
    package let rootMode:ContentRootMode
    package let policy:_SCCIdentityPolicy
}
package struct _SCCIdentityContext: Sendable {
    package let anonymous:UInt64
    package let tree:_SCCArtifactTree
    package let collection:String
    package let generation:ContentGenerationID
    package let identified:UInt64
    package let policy:_SCCIdentityPolicy
    package let records:UInt64
    package let rootArtifact:ContentRevisionID
    package let table:_SCCArtifactTable
}
package struct _SCCIdentityIndexLimits {
    package var records:UInt64=1024,keyBytes:UInt64=1024,collectionBytes:UInt64=1024,pathSegments:UInt64=16,pathBytes:UInt64=4096
    package var proofObjects:UInt64=250000,proofBytes:UInt64=134217728
    package var lookupObjects:UInt64=1024,lookupBytes:UInt64=1048576
    package init(){}
}
private struct _SCCIdentityEntry {let key:[UInt8];let ordinal:UInt64}
/// Owns admitted request/key copies, ordinal entries and both bounded sort arrays.
private final class _SCCIdentityCensus {
    let request:_SCCIdentityRequest
    var entries:[_SCCIdentityEntry]=[]
    var order:[Int]=[]
    var records:UInt64=0,anonymous:UInt64=0
    let lease:ContentBudgetLease
    init(_ request:_SCCIdentityRequest,lease:ContentBudgetLease){self.request=request;self.lease=lease}
}
/// A complete physical correspondence fact. Neither caller anchors nor a parsed
/// table/record observation can construct it. No public locator/pin is issued.
package final class _SCCIdentityIndex {
    package let pair:_SCCRootArtifactPair
    package let artifact:_SCCArtifactRecordObservation
    package let table:_SCCTDescriptor
    package let payload:_SCCKAnchor
    package let request:_SCCIdentityRequest
    package let recordCount:UInt64
    package let identifiedCount:UInt64
    package let anonymousCount:UInt64
    private let census:_SCCIdentityCensus
    private let produced:_SCCTLayout?
    fileprivate init(pair:_SCCRootArtifactPair,artifact:_SCCArtifactRecordObservation,table:_SCCTDescriptor,payload:_SCCKAnchor,census:_SCCIdentityCensus,produced:_SCCTLayout?=nil){
        self.pair=pair;self.artifact=artifact;self.table=table;self.payload=payload;self.census=census;self.produced=produced
        request=census.request;recordCount=census.records;identifiedCount=UInt64(census.entries.count);anonymousCount=census.anonymous
    }
}
package enum _SCCIdentityOutcome {case noIndex,index(_SCCIdentityIndex)}
package final class _SCCIdentityLookup {
    package enum Value {case missing,ordinal(UInt64)}
    package let value:Value
    private let binding:_SCCIdentityIndex
    private let lease:ContentBudgetLease
    fileprivate init(_ ordinal:UInt64?,binding:_SCCIdentityIndex,lease:ContentBudgetLease){value=ordinal.map{.ordinal($0)} ?? .missing;self.binding=binding;self.lease=lease}
}
package enum _SCCIdentityEvent {case entry,admission,pair,record,selected,sort,row,staged,fetch,fetched,audit,correspondence,artifact,result}
private final class _SCCIdentityFetch:_SCCKFetch {
    let engine:_SCCIdentityIndexEngine,source:any _SCCKFetch
    let objectCap:UInt64,byteCap:UInt64
    var objects:UInt64=0,bytes:UInt64=0
    init(_ source:any _SCCKFetch,engine:_SCCIdentityIndexEngine,lookup:Bool=false){self.source=source;self.engine=engine;objectCap=lookup ? engine.limits.lookupObjects:engine.limits.proofObjects;byteCap=lookup ? engine.limits.lookupBytes:engine.limits.proofBytes}
    func fetch(_ id:_SCCKID,maximumBytes:UInt64)throws->_SCCKObject? {
        try engine.event(.fetch);objects=try engine.owner.add(objects,1);try engine.owner.cap(objects,objectCap);try engine.owner.call()
        guard let object=try source.fetch(id,maximumBytes:maximumBytes) else {throw engine.owner.fail(.artifactIntegrityFailure)}
        try engine.event(.fetched)
        guard UInt64(object.bytes.count)<=maximumBytes else {throw engine.owner.fail(.physicalObjectInvalid)}
        bytes=try engine.owner.add(bytes,UInt64(object.bytes.count));try engine.owner.cap(bytes,byteCap)
        #if DEBUG
        engine._proofObjects=objects;engine._proofBytes=bytes
        #endif
        return object
    }
}
private final class _SCCIdentityStage:_SCCKStage {
    let engine:_SCCIdentityIndexEngine,parent:any _SCCKStage
    init(_ parent:any _SCCKStage,engine:_SCCIdentityIndexEngine){self.parent=parent;self.engine=engine}
    func put(_ object:_SCCKObject)throws {try engine.event(.row);try parent.put(object);try engine.event(.staged)}
    func finish()throws {try engine.check();try parent.finish();try engine.check()}
    func abort(){parent.abort()}
}
/// Finite resident-root owner. Every proof, including repeated pair/directory and
/// row reads, passes through the same encompassing window for this operation.
package final class _SCCIdentityIndexEngine {
    package static let profile="scc-identity-index-logical-v1"
    package let owner:_SCCTOwner
    package let pairEngine:_SCCArtifactPairEngine
    package let limits:_SCCIdentityIndexLimits
    package let workspaceBytes:UInt64
    private var active=false,closed=false
    #if DEBUG
    package var _probe:((_SCCIdentityEvent)throws->Void)?
    package var _recordProbe:((_SCCArtifactRecordCodec)->Void)?
    package var _rowProbe:(([UInt8],UInt64,_SCCIdentityPayload)throws->Void)?
    package fileprivate(set) var _proofObjects:UInt64=0,_proofBytes:UInt64=0
    #endif
    package init(pair:_SCCArtifactPairEngine,limits:_SCCIdentityIndexLimits = .init())throws {
        pairEngine=pair;owner=pair.owner;self.limits=limits
        guard limits.records<=1024,limits.keyBytes<=1024,limits.collectionBytes<=1024,limits.pathSegments<=16,limits.pathBytes<=4096,
              limits.proofObjects<=250000,limits.proofBytes<=134217728,limits.lookupObjects<=1024,limits.lookupBytes<=1048576 else {throw owner.fail(.invalidProfileConfiguration)}
        workspaceBytes=try owner.add(65536,owner.add(owner.multiply(limits.records,owner.add(owner.multiply(limits.keyBytes,2),256)),owner.add(owner.multiply(limits.pathBytes,4),owner.multiply(limits.pathSegments,128))))
    }
    private func invalidate(){closed=true;pairEngine.close();pairEngine.directoryEngine.close()}
    package func close(){
        // Explicit revocation during work is observed before any further nested
        // native/owner checkpoint. Closing an idle owner does not destroy facts.
        if active && !closed {_ = owner.fail(.preparationClosed)}
        invalidate()
    }
    fileprivate func check()throws {try owner.budget.checkCancellation();guard !closed else {throw owner.fail(.preparationClosed)}}
    fileprivate func event(_ e:_SCCIdentityEvent)throws {try check()
        #if DEBUG
        try _probe?(e)
        #endif
        try check()
    }
    private func step<T>(_ body:()throws->T)throws->T {
        guard !active else {invalidate();throw owner.fail(.accountingFailure)};active=true;defer{active=false}
        do {try event(.entry);let result=try body();try event(.result);return result}catch{let failure=owner.physical.map(error);invalidate();throw failure}
    }
    private func codec()throws->_SCCArtifactRecordCodec {
        let c=try _SCCArtifactRecordCodec(owner:owner,limits:pairEngine.recordLimits,check:{try self.check()})
        #if DEBUG
        _recordProbe?(c)
        #endif
        return c
    }
    /// Count/cap before copying; charged native key admission preserves exact
    /// scalar spelling. The operation workspace owns the resulting key/bytes.
    private func key(_ s:String,cap:UInt64,nonempty:Bool)throws->[UInt8] {
        var n:UInt64=0
        for _ in s.utf8 {try owner.work(1);n=try owner.add(n,1);try owner.cap(n,cap)}
        if nonempty && n==0 {throw owner.fail(.sourceDataRejected)}
        var bytes:[UInt8]=[];bytes.reserveCapacity(Int(n))
        for b in s.utf8 {try owner.work(1);bytes.append(b)}
        _ = try _SCCDirectoryCodec(owner:owner).property(bytes)
        try check();return bytes
    }
    private func logicalCap(_ local:UInt64)->UInt64 {min(local,min(owner.limits.logicalKeyBytes,min(owner.limits.keyBytes,min(owner.budget.snapshot().caps[.logicalIdentifierUTF8Bytes]!,owner.budget.snapshot().caps[.persistedJSONKeyBytes]!))))}
    private func admit(_ request:_SCCIdentityRequest)throws->_SCCIdentityCensus {
        if case .origin=request.policy {throw owner.fail(.unsupportedRequiredProfile)}
        let lease=try owner.budget.reserve(.retainedBytes,amount:workspaceBytes)
        try event(.admission);try owner.call()
        var generationBytes:[UInt8]=[];generationBytes.reserveCapacity(16)
        for byte in request.generation.bytes {try owner.work(1);generationBytes.append(byte)}
        let generation=try ContentGenerationID(verifiedBytes:generationBytes)
        let collection=try key(request.collection.exact.string,cap:logicalCap(limits.collectionBytes),nonempty:true)
        let collectionKey=try _SCCDirectoryCodec(owner:owner).property(collection)
        let path:[ContentPathSegment],required:Bool
        switch request.policy {
        case .none:return .init(.init(generation:generation,collection:.init(exact:collectionKey),rootMode:request.rootMode,policy:.none),lease:lease)
        case .optional(let p):path=p;required=false
        case .required(let p):path=p;required=true
        case .origin:throw owner.fail(.unsupportedRequiredProfile)
        }
        try owner.cap(UInt64(path.count),limits.pathSegments)
        var copied:[ContentPathSegment]=[];copied.reserveCapacity(path.count);var encoded:UInt64=0
        let pathCap=min(limits.pathBytes,owner.budget.snapshot().caps[.typedPathEncodedBytes]!)
        for step in path {
            try owner.work(1)
            switch step {
            case .index(let n):encoded=try owner.add(encoded,9);try owner.cap(encoded,pathCap);copied.append(.index(n))
            case .property(let k):
                let base=try owner.add(encoded,9);try owner.cap(base,pathCap)
                let b=try key(k.string,cap:min(pathCap-base,min(1024,owner.budget.snapshot().caps[.persistedJSONKeyBytes]!)),nonempty:false)
                encoded=try owner.add(base,UInt64(b.count))
                copied.append(.property(try _SCCDirectoryCodec(owner:owner).property(b)))
            }
        }
        return .init(.init(generation:generation,collection:.init(exact:collectionKey),rootMode:request.rootMode,policy:required ? .required(copied):.optional(copied)),lease:lease)
    }
    private func census(_ c:_SCCIdentityCensus,pair:_SCCRootArtifactPair,source:any _SCCKFetch)throws {
        guard c.request.rootMode == .records else {throw owner.fail(.wrongRootMode)}
        let directory=pairEngine.directoryEngine
        guard let whole=try directory.prepare(pair.binding,path:[],source:source),case .array(let records)=whole.json else {throw owner.fail(.wrongRootMode)}
        c.records=UInt64(records.count);try owner.cap(c.records,limits.records)
        let path:[ContentPathSegment],required:Bool
        switch c.request.policy {case .required(let p):path=p;required=true;case .optional(let p):path=p;required=false;default:throw owner.fail(.unsupportedRequiredProfile)}
        c.entries.reserveCapacity(records.count)
        for i in records.indices {
            try event(.record);try owner.budget.charge(.records,amount:1)
            try owner.work(UInt64(path.count)+1)
            let selected=try directory.prepare(pair.binding,path:[.index(UInt64(i))]+path,source:source)
            try event(.selected)
            guard let selected else {if required {throw owner.fail(.stableIdentityUnavailable)};c.anonymous=try owner.add(c.anonymous,1);continue}
            guard case .string(let text)=selected.json else {throw owner.fail(.wrongValueKind)}
            let bytes=try key(text,cap:logicalCap(limits.keyBytes),nonempty:true)
            c.entries.append(.init(key:bytes,ordinal:UInt64(i)))
            withExtendedLifetime(selected){}
        }
        withExtendedLifetime(whole){}
        guard try owner.add(UInt64(c.entries.count),c.anonymous)==c.records else {throw owner.fail(.accountingFailure)}
        c.order.reserveCapacity(c.entries.count)
        for i in c.entries.indices {try owner.work(1);c.order.append(i)}
        try owner.work(UInt64(c.order.count))
        var temporary=Array(repeating:0,count:c.order.count),width=1
        while width<c.order.count {
            for lo in stride(from:0,to:c.order.count,by:width*2) {
                let middle=min(lo+width,c.order.count),end=min(lo+width*2,c.order.count);var a=lo,b=middle
                for k in lo..<end {
                    try event(.sort);try owner.work(1)
                    if try a<middle && (b==end || owner.compare(c.entries[c.order[a]].key,c.entries[c.order[b]].key)<0){temporary[k]=c.order[a];a += 1}else{temporary[k]=c.order[b];b += 1}
                }
            }
            swap(&c.order,&temporary);width *= 2
        }
        for i in 1..<max(1,c.order.count) {
            try event(.sort)
            guard try owner.compare(c.entries[c.order[i-1]].key,c.entries[c.order[i]].key)<0 else {throw owner.fail(.sourceDataRejected)}
        }
    }
    private func verifyTable(_ payload:_SCCKAnchor,expected:_SCCArtifactTable,census c:_SCCIdentityCensus,source:any _SCCKFetch)throws->_SCCTDescriptor {
        guard payload.total<=184 else {throw owner.fail(.physicalObjectInvalid)}
        let bytes=try _SCCKVerifier(owner:.init(budget:owner.budget,rowPayload:true),source:source).prepare(payload,offset:0,length:payload.total,full:true)
        let d=try _SCCPCodec(owner:owner).parseDescriptor(bytes.bytes)
        guard d.profile == _SCCIdentityCodec.profile else {throw owner.fail(.unsupportedRequiredProfile)}
        guard d.height==Int(exactly:expected.height),d.root==expected.root,d.rows==expected.rows else {throw owner.fail(.physicalIndexMismatch)}
        let reader=_SCCTReader(identityObservation:owner,descriptor:d,payload:payload,source:source)
        let audit=try reader.observeIdentityAudit { row in
            try self.owner.cap(UInt64(row.reference.key.count),self.logicalCap(self.limits.keyBytes))
            guard !row.reference.key.isEmpty,let ordinal=row.ordinal,ordinal<c.records else {throw self.owner.fail(.physicalIndexMismatch)}
        };try event(.audit)
        guard audit.rows==UInt64(c.entries.count) else {throw owner.fail(.physicalIndexMismatch)}
        for n in c.order {
            let e=c.entries[n],row=try reader.observeIdentityPoint(e.key)
            guard let found=row.rows.first else {throw owner.fail(.artifactIntegrityFailure)}
            guard let ordinal=found.ordinal,ordinal<c.records,ordinal==e.ordinal else {throw owner.fail(.physicalIndexMismatch)}
            try event(.correspondence)
        }
        return d
    }
    private func samePolicy(_ a:_SCCIdentityPolicy,_ b:_SCCIdentityPolicy)throws->Bool {
        let x:[ContentPathSegment],y:[ContentPathSegment]
        switch(a,b){case(.optional(let p),.optional(let q)),(.required(let p),.required(let q)):x=p;y=q;default:return false}
        guard x.count==y.count else{return false}
        for (p,q) in zip(x,y) {try owner.work(1);switch(p,q){case(.index(let i),.index(let j)):if i != j{return false};case(.property(let k),.property(let l)):if try codec().compare(k.string,l.string) != 0{return false};default:return false}}
        return true
    }
    package func produce(_ request:_SCCIdentityRequest,pair:_SCCRootArtifactPair,source:any _SCCKFetch,stage:any _SCCKStage,split:UInt64=1)throws->_SCCIdentityOutcome {
        try step {try produceAdmitted(request,pair:pair,source:source,stage:stage,split:split)}
    }
    private func produceAdmitted(_ request:_SCCIdentityRequest,pair:_SCCRootArtifactPair,source:any _SCCKFetch,stage:any _SCCKStage,split:UInt64=1)throws->_SCCIdentityOutcome {
        let c=try admit(request)
        if case .none=c.request.policy {return .noIndex}
        guard c.request.rootMode == .records else {throw owner.fail(.wrongRootMode)}
        guard split>0 else {throw owner.fail(.invalidProfileConfiguration)}
        let window=_SCCIdentityFetch(source,engine:self)
        let verified=try pairEngine.validate(root:pair.root.wire.bytes,rootRevision:pair.root.revision,directory:pair.directory.wire.bytes,directoryRevision:pair.directory.revision,source:window)
        try event(.pair);try census(c,pair:verified,source:window)
        let output=_SCCTStageWindow(_SCCIdentityStage(stage,engine:self),owner:owner)
        let writer=try _SCCTBuilder(owner:owner,total:UInt64(c.entries.count),stage:output),rowCodec=try _SCCIdentityCodec(owner:owner)
        for (i,n) in c.order.enumerated() {
            if UInt64(i)%split==0 {try writer.checkpoint()}
            let e=c.entries[n],payload=try rowCodec.stage(e.ordinal,into:output)
            #if DEBUG
            try _rowProbe?(e.key,e.ordinal,payload)
            #endif
            try check();try writer.append(key:e.key,payload:payload)
        }
        let layout=try writer.finish(),d=layout.descriptor,a=layout.payload.anchor
        let table=try verifyTable(a,expected:.init(height:UInt64(d.height),root:d.root,rows:d.rows),census:c,source:window)
        let context=_SCCIdentityContext(anonymous:c.anonymous,tree:.init(length:a.total,root:a.root),collection:c.request.collection.exact.string,generation:c.request.generation,identified:UInt64(c.entries.count),policy:c.request.policy,records:c.records,rootArtifact:verified.root.revision,table:.init(height:UInt64(d.height),root:d.root,rows:d.rows))
        let artifact=try codec().encode(.init(blob:a.blob,length:a.total,context:.identity(context),dependencies:[.init(ordinal:0,revision:verified.root.revision,role:"root")]))
        try event(.artifact)
        return .index(.init(pair:verified,artifact:artifact,table:table,payload:a,census:c,produced:layout))
    }
    package func validate(_ request:_SCCIdentityRequest,index:[UInt8],revision:ContentRevisionID,root:[UInt8],rootRevision:ContentRevisionID,directory:[UInt8],directoryRevision:ContentRevisionID,source:any _SCCKFetch)throws->_SCCIdentityIndex {
        try step {try validateAdmitted(request,index:index,revision:revision,root:root,rootRevision:rootRevision,directory:directory,directoryRevision:directoryRevision,source:source)}
    }
    private func validateAdmitted(_ request:_SCCIdentityRequest,index:[UInt8],revision:ContentRevisionID,root:[UInt8],rootRevision:ContentRevisionID,directory:[UInt8],directoryRevision:ContentRevisionID,source:any _SCCKFetch)throws->_SCCIdentityIndex {
        let c=try admit(request)
        if case .none=c.request.policy {throw owner.fail(.unsupportedRequiredProfile)}
        guard c.request.rootMode == .records else {throw owner.fail(.wrongRootMode)}
        let recordCodec=try codec(),record=try recordCodec.decode(index,claimed:revision)
        guard case .identity(let i)=record.descriptor.context else {throw owner.fail(.unsupportedRequiredProfile)}
        guard i.generation==c.request.generation else {throw owner.fail(.generationMismatch)}
        guard try recordCodec.compare(i.collection,c.request.collection.exact.string)==0,try samePolicy(i.policy,c.request.policy) else {throw owner.fail(.physicalIndexMismatch)}
        let window=_SCCIdentityFetch(source,engine:self)
        let pair=try pairEngine.validate(root:root,rootRevision:rootRevision,directory:directory,directoryRevision:directoryRevision,source:window)
        try event(.pair)
        guard i.rootArtifact==pair.root.revision,record.descriptor.dependencies.count==1 else {throw owner.fail(.physicalIndexMismatch)}
        let dep=record.descriptor.dependencies[0]
        guard dep.ordinal==0,dep.revision==pair.root.revision,try recordCodec.compare(dep.role,"root")==0,i.tree.length==record.descriptor.length else {throw owner.fail(.physicalIndexMismatch)}
        try census(c,pair:pair,source:window)
        guard i.records==c.records,i.identified==UInt64(c.entries.count),i.anonymous==c.anonymous,i.table.rows==i.identified else {throw owner.fail(.physicalIndexMismatch)}
        let payload=_SCCKAnchor(blob:record.descriptor.blob,total:record.descriptor.length,root:i.tree.root,height:_SCCKShape(total:record.descriptor.length).height)
        let table=try verifyTable(payload,expected:i.table,census:c,source:window)
        try event(.artifact);return .init(pair:pair,artifact:record,table:table,payload:payload,census:c)
    }
    package func lookup(_ index:_SCCIdentityIndex,id:String,source:any _SCCKFetch)throws->_SCCIdentityLookup {
        try step {
            let lease=try owner.budget.reserve(.retainedBytes,amount:try owner.add(owner.multiply(limits.keyBytes,2),4096))
            let bytes=try key(id,cap:logicalCap(limits.keyBytes),nonempty:true),window=_SCCIdentityFetch(source,engine:self,lookup:true)
            let reader=_SCCTReader(identityObservation:owner,descriptor:index.table,payload:index.payload,source:window)
            let result=try reader.observeIdentityPoint(bytes)
            let ordinal=result.rows.first?.ordinal
            if let ordinal {guard ordinal<index.recordCount else {throw owner.fail(.physicalIndexMismatch)}}
            return .init(ordinal,binding:index,lease:lease)
        }
    }
    package func prepareResident(_ request:_SCCIdentityRequest,pair:_SCCRootArtifactPair,source:any _SCCKFetch,stage:any _SCCKStage,split:UInt64=1)throws->_SCCResidentArtifactRecords? {
        try step {
            if case .none=request.policy {
                _=try produceAdmitted(request,pair:pair,source:source,stage:stage,split:split)
                return nil
            }
            if case .origin=request.policy {throw owner.fail(.unsupportedRequiredProfile)}
            guard request.rootMode == .records else {throw owner.fail(.wrongRootMode)}
            let admission=try pairEngine.residentAdmission(records:3);defer{admission.close()}
            guard case .index(let index)=try produceAdmitted(request,pair:pair,source:source,stage:stage,split:split) else {throw owner.fail(.accountingFailure)}
            return try admission.issue(pair:index.pair,index:index,codec:codec())
        }
    }
    package func prepareResident(_ request:_SCCIdentityRequest,index:[UInt8],revision:ContentRevisionID,root:[UInt8],rootRevision:ContentRevisionID,directory:[UInt8],directoryRevision:ContentRevisionID,source:any _SCCKFetch)throws->_SCCResidentArtifactRecords {
        try step {
            if case .none=request.policy {throw owner.fail(.unsupportedRequiredProfile)}
            if case .origin=request.policy {throw owner.fail(.unsupportedRequiredProfile)}
            guard request.rootMode == .records else {throw owner.fail(.wrongRootMode)}
            let admission=try pairEngine.residentAdmission(records:3);defer{admission.close()}
            let verified=try validateAdmitted(request,index:index,revision:revision,root:root,rootRevision:rootRevision,directory:directory,directoryRevision:directoryRevision,source:source)
            return try admission.issue(pair:verified.pair,index:verified,codec:codec())
        }
    }

}
