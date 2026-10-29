import ContentCollectionsCore

/// The private completion constructor remains with the physical issuer. These
/// Core fields are resident descriptors, not a public reader/manifest/seal.
package final class _SCCResidentArtifactRecords {
    package let root:ContentArtifactRecord
    package let directory:ContentArtifactRecord
    package let identity:ContentArtifactRecord?
    private let pair:_SCCRootArtifactPair
    private let index:_SCCIdentityIndex?
    fileprivate init(_ root:ContentArtifactRecord,_ directory:ContentArtifactRecord,
                     identity:ContentArtifactRecord?,pair:_SCCRootArtifactPair,index:_SCCIdentityIndex?){
        self.root=root;self.directory=directory;self.identity=identity;self.pair=pair;self.index=index
    }
}
private final class _SCCResidentRecordInputs:Sendable {
    let records:[_SCCArtifactRecordObservation]
    let handles:ContentBudgetLease
    init(_ records:[_SCCArtifactRecordObservation],handles:ContentBudgetLease){self.records=records;self.handles=handles}
}
/// A closed cohort admission, created before any source read/record decoding.
/// The complete conservative result bound is held with immutable observed data;
/// no caller footprint report, detached callback or new operation root exists.
package final class _SCCArtifactResidentAdmission {
    private let budget:_ContentBudgetLedger
    private let pool:ContentBudgetLease
    private let handles:ContentBudgetLease
    private let count:UInt64
    private let nativeRegion:UInt64,dependencies:UInt64,roleBytes:UInt64
    private var open=true,issued=false
    package let retainedBytes:UInt64
    fileprivate init(codec:_SCCArtifactRecordCodec,count:UInt64)throws {
        let owner=codec.owner
        guard count==2 || count==3 else {throw owner.fail(.invalidProfileConfiguration)}
        budget=owner.budget;self.count=count
        nativeRegion=codec.value.regionBytes;dependencies=codec.limits.dependencies;roleBytes=codec.limits.roleBytes
        // Decoded context retains the existing complete SCCV owner. This
        // additional region covers new key fingerprints/text, dependency
        // arrays, simultaneous key-call output overlap and carrier controls.
        let per=try owner.add(4096,owner.add(codec.value.regionBytes,
            owner.multiply(codec.limits.dependencies,owner.add(1024,owner.multiply(codec.limits.roleBytes,8)))))
        retainedBytes=try owner.multiply(count,per)
        pool=try budget.reserve(.retainedBytes,amount:retainedBytes)
        handles=try budget.reserve(.preparedHandles,amount:count)
    }
    package func check(_ receiving:_ContentBudgetLedger)throws {
        try receiving.checkCancellation()
        guard receiving === budget,open,!issued else {throw receiving.observe(.accountingFailure,phase:.verification)}
    }
    package func close(){open=false}
    package func issue(pair:_SCCRootArtifactPair,index:_SCCIdentityIndex?=nil,
                       codec:_SCCArtifactRecordCodec)throws->_SCCResidentArtifactRecords {
        try check(codec.owner.budget)
        guard codec.value.regionBytes<=nativeRegion,codec.limits.dependencies<=dependencies,
              codec.limits.roleBytes<=roleBytes else {throw budget.observe(.accountingFailure,phase:.verification)}
        guard (count==3)==(index != nil) else {throw budget.observe(.accountingFailure,phase:.verification)}
        if let index {
            guard index.pair.root.revision==pair.root.revision,index.pair.directory.revision==pair.directory.revision else {throw budget.observe(.physicalIndexMismatch,phase:.verification)}
        }
        let observations=index.map{[pair.root,pair.directory,$0.artifact]} ?? [pair.root,pair.directory]
        let inputs=_SCCResidentRecordInputs(observations,handles:handles)
        let region=try _ContentResidentRegion(lease:pool,lifetime:.init{withExtendedLifetime(inputs){}},
                                             minimumBytes:retainedBytes,budget:budget)
        let root=try codec.residentRecord(pair.root,admission:self,region:region)
        let directory=try codec.residentRecord(pair.directory,admission:self,region:region)
        let identity=try index.map{try codec.residentRecord($0.artifact,admission:self,region:region)}
        var delivered:UInt64=0
        for record in observations {delivered=try codec.owner.add(delivered,UInt64(record.wire.bytes.count))}
        try budget.charge(.deliveredBytes,amount:delivered)
        try check(codec.owner.budget);issued=true
        return .init(root,directory,identity:identity,pair:pair,index:index)
    }
}

package struct _SCCArtifactPairLimits {
    package var proofObjects:UInt64=100000,proofBytes:UInt64=16777216
    package init(){}
}
/// Format observations only, deliberately not the S09 sorted seal root set.
package struct _SCCArtifactPhysicalRoot {
    package let revision:ContentRevisionID
    package let format:String
    package let role:String
    package let root:_SCCKID
    fileprivate init(_ revision:ContentRevisionID,_ format:String,_ role:String,_ root:_SCCKID){self.revision=revision;self.format=format;self.role=role;self.root=root}
}
package final class _SCCRootArtifactPair {
    package let root:_SCCArtifactRecordObservation
    package let directory:_SCCArtifactRecordObservation
    package let binding:_SCCValueDirectory
    package let physicalRoots:[_SCCArtifactPhysicalRoot]
    private let lease:ContentBudgetLease
    fileprivate init(root:_SCCArtifactRecordObservation,directory:_SCCArtifactRecordObservation,binding:_SCCValueDirectory,lease:ContentBudgetLease){
        self.root=root;self.directory=directory;self.binding=binding;self.lease=lease
        physicalRoots=[.init(root.revision,"scck-1","root-payload",binding.root.root),.init(directory.revision,"scck-1","directory-payload",binding.tablePayload.root),.init(directory.revision,"sccp-1","directory-table",binding.table.root)]
    }
}
package enum _SCCArtifactPairEvent {case entry,fetch,fetched,verified,directoryRecord,rootRecord,result}
private final class _SCCArtifactPairWindow:_SCCKFetch {
    let source:any _SCCKFetch
    let engine:_SCCArtifactPairEngine
    var objects:UInt64=0,bytes:UInt64=0
    init(_ source:any _SCCKFetch,engine:_SCCArtifactPairEngine){self.source=source;self.engine=engine}
    func fetch(_ id:_SCCKID,maximumBytes:UInt64)throws->_SCCKObject? {
        try engine.event(.fetch)
        objects=try engine.owner.add(objects,1);try engine.owner.cap(objects,engine.limits.proofObjects)
        try engine.owner.call()
        // Source exceptions propagate to the receiving operation; never absence.
        guard let object=try source.fetch(id,maximumBytes:maximumBytes) else {throw engine.owner.fail(.artifactIntegrityFailure)}
        try engine.event(.fetched)
        guard UInt64(object.bytes.count)<=maximumBytes else {throw engine.owner.fail(.physicalObjectInvalid)}
        bytes=try engine.owner.add(bytes,UInt64(object.bytes.count));try engine.owner.cap(bytes,engine.limits.proofBytes)
        #if DEBUG
        engine._proofObjects=objects;engine._proofBytes=bytes
        #endif
        return object
    }
}
/// The only completed-pair issuer. Both routes revalidate current complete closure.
package final class _SCCArtifactPairEngine {
    package let owner:_SCCTOwner
    package let limits:_SCCArtifactPairLimits
    package let recordLimits:_SCCArtifactLimits
    package let directoryEngine:_SCCDirectoryEngine
    private var active=false,closed=false
    #if DEBUG
    package var _probe:((_SCCArtifactPairEvent)throws->Void)?
    package var _recordProbe:((_SCCArtifactRecordCodec)->Void)?
    package fileprivate(set) var _proofObjects:UInt64=0,_proofBytes:UInt64=0
    #endif
    package init(directory:_SCCDirectoryEngine,limits:_SCCArtifactPairLimits = .init(),recordLimits:_SCCArtifactLimits = .init())throws {
        directoryEngine=directory;owner=directory.table;self.limits=limits;self.recordLimits=recordLimits
        guard limits.proofObjects<=100000,limits.proofBytes<=16777216 else {throw owner.fail(.invalidProfileConfiguration)}
        // Validate record policy before any input operation or copying.
        _ = try _SCCArtifactRecordCodec(owner:owner,limits:recordLimits)
    }
    package func close(){closed=true}
    private func check()throws {try owner.budget.checkCancellation();guard !closed else {throw owner.fail(.preparationClosed)}}
    fileprivate func event(_ e:_SCCArtifactPairEvent)throws {try check()
        #if DEBUG
        try _probe?(e)
        #endif
        try check()
    }
    private func step<T>(_ body:()throws->T)throws->T {
        guard !active else {closed=true;throw owner.fail(.accountingFailure)};active=true;defer{active=false}
        do{try event(.entry);let r=try body();try event(.result);return r}catch{closed=true;throw owner.physical.map(error)}
    }
    private func codec()throws->_SCCArtifactRecordCodec {
        let codec=try _SCCArtifactRecordCodec(owner:owner,limits:recordLimits,check:{try self.check()})
        #if DEBUG
        _recordProbe?(codec)
        #endif
        return codec
    }
    private func anchor(_ d:_SCCArtifactDescriptor,_ t:_SCCArtifactTree)throws->_SCCKAnchor {
        guard d.length==t.length else {throw owner.fail(.physicalIndexMismatch)}
        // SCCK shape is computed with bounded <=7-level U64 arithmetic, no allocation
        // proportional to a caller length. Full validator admits length before fetch.
        return .init(blob:d.blob,total:d.length,root:t.root,height:_SCCKShape(total:d.length).height)
    }
    private func same(_ a:_SCCKAnchor,_ b:_SCCKAnchor)throws {
        try owner.work(100)
        guard a.blob==b.blob,a.total==b.total,a.root==b.root,a.height==b.height else {throw owner.fail(.physicalIndexMismatch)}
    }
    private func verify(root:_SCCArtifactRecordObservation,directory:_SCCArtifactRecordObservation,source:any _SCCKFetch)throws->_SCCValueDirectory {
        let r=root.descriptor,d=directory.descriptor
        guard case .target(let rt)=r.context,case .directory(let dt,let nodes,let s,let table)=d.context,
              r.dependencies.count==1,d.dependencies.isEmpty else {throw owner.fail(.physicalIndexMismatch)}
        let dep=r.dependencies[0]
        guard dep.ordinal==0,dep.revision==directory.revision,try codec().compare(dep.role,"valueIndex")==0 else {throw owner.fail(.physicalIndexMismatch)}
        let ra=try anchor(r,rt),da=try anchor(d,dt)
        let sa=try anchor(.init(blob:s.blob,length:s.length,context:.target(s.tree),dependencies:[]),s.tree)
        try same(ra,sa)
        let completed=try directoryEngine.validate(root:ra,tablePayload:da,source:source)
        try event(.verified)
        guard nodes==completed.nodes,table.rows==completed.rows,table.height==UInt64(completed.table.height),table.root==completed.table.root else {throw owner.fail(.physicalIndexMismatch)}
        return completed
    }
    package func produce(_ binding:_SCCValueDirectory,source:any _SCCKFetch)throws->_SCCRootArtifactPair {
        try step { try produceAdmitted(binding,source:source) }
    }
    private func produceAdmitted(_ binding:_SCCValueDirectory,source:any _SCCKFetch)throws->_SCCRootArtifactPair {
        let window=_SCCArtifactPairWindow(source,engine:self)
        let verified=try directoryEngine.validate(root:binding.root,tablePayload:binding.tablePayload,source:window)
        guard verified.nodes==binding.nodes,verified.rows==binding.rows,verified.table.root==binding.table.root,verified.table.height==binding.table.height else {throw owner.fail(.physicalIndexMismatch)}
        try event(.verified)
        let lease=try owner.budget.reserve(.retainedBytes,amount:4096),codec=try codec(),r=verified.root,d=verified.tablePayload
        let directory=try codec.encode(.init(blob:d.blob,length:d.total,context:.directory(tree:.init(length:d.total,root:d.root),nodes:verified.nodes,source:.init(blob:r.blob,length:r.total,tree:.init(length:r.total,root:r.root)),table:.init(height:UInt64(verified.table.height),root:verified.table.root,rows:verified.rows)),dependencies:[]))
        try event(.directoryRecord)
        let root=try codec.encode(.init(blob:r.blob,length:r.total,context:.target(.init(length:r.total,root:r.root)),dependencies:[.init(ordinal:0,revision:directory.revision,role:"valueIndex")]))
        try owner.cap(try owner.add(UInt64(root.wire.bytes.count),UInt64(directory.wire.bytes.count)),recordLimits.combinedBytes)
        try event(.rootRecord);try check()
        return .init(root:root,directory:directory,binding:verified,lease:lease)
    }
    package func validate(root:[UInt8],rootRevision:ContentRevisionID,directory:[UInt8],directoryRevision:ContentRevisionID,source:any _SCCKFetch)throws->_SCCRootArtifactPair {
        try step { try validateAdmitted(root:root,rootRevision:rootRevision,directory:directory,directoryRevision:directoryRevision,source:source) }
    }
    private func validateAdmitted(root:[UInt8],rootRevision:ContentRevisionID,directory:[UInt8],directoryRevision:ContentRevisionID,source:any _SCCKFetch)throws->_SCCRootArtifactPair {
        // Combined transport count is checked before either descriptor is copied.
        try owner.cap(try owner.add(UInt64(root.count),UInt64(directory.count)),recordLimits.combinedBytes)
        let lease=try owner.budget.reserve(.retainedBytes,amount:4096),codec=try codec()
        let d=try codec.decode(directory,claimed:directoryRevision);try event(.directoryRecord)
        let r=try codec.decode(root,claimed:rootRevision);try event(.rootRecord)
        let window=_SCCArtifactPairWindow(source,engine:self),binding=try verify(root:r,directory:d,source:window)
        try check();return .init(root:r,directory:d,binding:binding,lease:lease)
    }

    package func residentAdmission(records:UInt64)throws->_SCCArtifactResidentAdmission {
        try check();return try .init(codec:codec(),count:records)
    }
    package func prepareResident(_ binding:_SCCValueDirectory,source:any _SCCKFetch)throws->_SCCResidentArtifactRecords {
        try step {
            let admission=try residentAdmission(records:2);defer{admission.close()}
            let pair=try produceAdmitted(binding,source:source)
            return try admission.issue(pair:pair,codec:codec())
        }
    }
    package func prepareResident(root:[UInt8],rootRevision:ContentRevisionID,directory:[UInt8],directoryRevision:ContentRevisionID,source:any _SCCKFetch)throws->_SCCResidentArtifactRecords {
        try step {
            let admission=try residentAdmission(records:2);defer{admission.close()}
            let pair=try validateAdmitted(root:root,rootRevision:rootRevision,directory:directory,directoryRevision:directoryRevision,source:source)
            return try admission.issue(pair:pair,codec:codec())
        }
    }

}
