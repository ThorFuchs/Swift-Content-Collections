import ContentCollectionsCore
import JSON

package struct _SCCDirectoryLimits {
    package var pathSegments:UInt64=64
    package var pathBytes:UInt64=4096
    package var readBytes:UInt64=262144
    package var proofBytes:UInt64=67108864
    package var proofObjects:UInt64=4096
    package init(){}
}
package enum _SCCDirectoryEvent {case entry,coordinate,emit,validate,path,source,result}
/// Only actual same-input admission/encode/SCCK finalization constructs this fact.
private final class _SCCDirectoryIssuer {}
package final class _SCCVRoot {
    package let encoded:_SCCVEncoded
    package let layout:_SCCKLayout
    fileprivate var consumed=false
    fileprivate let issuer:_SCCDirectoryIssuer
    fileprivate let stage:any _SCCKStage
    fileprivate init(_ encoded:_SCCVEncoded,layout:_SCCKLayout,stage:any _SCCKStage,issuer:_SCCDirectoryIssuer){self.encoded=encoded;self.layout=layout;self.stage=stage;self.issuer=issuer}
}
package final class _SCCValueDirectory {
    package let root:_SCCKAnchor
    package let table:_SCCTDescriptor
    package let tablePayload:_SCCKAnchor
    package let nodes:UInt64
    package let rows:UInt64
    package let codec="sccv-1"
    private enum Retention {case produced(_SCCVRoot,_SCCTLayout),verified(_SCCKPrepared,_SCCVDecoded,any _SCCKFetch)}
    private let retention:Retention
    private let lease:ContentBudgetLease
    fileprivate init(root:_SCCVRoot,table:_SCCTLayout,nodes:UInt64,lease:ContentBudgetLease){self.root=root.layout.anchor;self.table=table.descriptor;tablePayload=table.payload.anchor;self.nodes=nodes;rows=table.descriptor.rows;retention = .produced(root,table);self.lease=lease}
    fileprivate init(root:_SCCKAnchor,table:_SCCTDescriptor,payload:_SCCKAnchor,nodes:UInt64,source:any _SCCKFetch,input:_SCCKPrepared,decoded:_SCCVDecoded,lease:ContentBudgetLease){self.root=root;self.table=table;tablePayload=payload;self.nodes=nodes;rows=table.rows;retention = .verified(input,decoded,source);self.lease=lease}
}
package final class _SCCDirectoryPrepared {
    package var json:JSON {decoded.value}
    package let node:UInt64
    package let header:_SCCDirectoryRow
    package let visited:[UInt64]
    package let offset:UInt64
    package let length:UInt64
    private let decoded:_SCCVDecoded
    private let lease:ContentBudgetLease
    private let binding:_SCCValueDirectory
    fileprivate init(_ decoded:_SCCVDecoded,node:UInt64,header:_SCCDirectoryRow,visited:[UInt64],offset:UInt64,length:UInt64,lease:ContentBudgetLease,binding:_SCCValueDirectory){self.decoded=decoded;self.node=node;self.header=header;self.visited=visited;self.offset=offset;self.length=length;self.lease=lease;self.binding=binding}
}
/// Revocation is checked around each actual callback, including callbacks inside
/// a physical finalizer, so close cannot permit subsequent stage/fetch issuance.
private final class _SCCDirectoryStage:_SCCKStage {
    let parent:any _SCCKStage
    let check:()throws->Void
    init(_ parent:any _SCCKStage,check:@escaping ()throws->Void){self.parent=parent;self.check=check}
    func put(_ object:_SCCKObject)throws {try check();try parent.put(object);try check()}
    func finish()throws {try check();try parent.finish();try check()}
    func abort(){parent.abort()}
}
private final class _SCCDirectoryFetch:_SCCKFetch {
    let source:any _SCCKFetch;let owner:_SCCTOwner;let limits:_SCCDirectoryLimits
    var count:UInt64=0,bytes:UInt64=0
    let check:()throws->Void
    init(_ source:any _SCCKFetch,owner:_SCCTOwner,limits:_SCCDirectoryLimits,check:@escaping ()throws->Void){self.source=source;self.owner=owner;self.limits=limits;self.check=check}
    func fetch(_ id:_SCCKID,maximumBytes:UInt64)throws->_SCCKObject? {
        try check();count=try owner.add(count,1);try owner.cap(count,limits.proofObjects);try owner.call()
        guard let object=try _SCCTRowFetch(source,owner:owner).fetch(id,maximumBytes:maximumBytes) else {throw owner.fail(.artifactIntegrityFailure)}
        try check();bytes=try owner.add(bytes,UInt64(object.bytes.count));try owner.cap(bytes,limits.proofBytes)
        try owner.budget.checkCancellation();return object
    }
}
/// Finite resident-root owner. One explicit operation at a time, no fresh-root
/// retry. Physical facts only; no ContentValue/artifact/seal/store constructors.
package final class _SCCDirectoryEngine {
    package let table:_SCCTOwner
    package let value:_SCCVCodec
    package let limits:_SCCDirectoryLimits
    private let issuer=_SCCDirectoryIssuer()
    private var active=false,closed=false
    #if DEBUG
    package var _probe:((_SCCDirectoryEvent)throws->Void)?
    package var _rowProbe:(([UInt8],_SCCDirectoryRow,_SCCDirectoryPayload)throws->Void)?
    package var _lookupProbe:(([UInt8],_SCCDirectoryRow?)throws->Void)?
    package var _coordinateProbe:((_SCCVCoordinates)throws->Void)?
    #endif
    package init(table:_SCCTOwner,valueLimits:_SCCVLimits = .init(),limits:_SCCDirectoryLimits = .init())throws {
        self.table=table;self.limits=limits;value=try .init(budget:table.budget,limits:valueLimits,callPolicy:.residentRoot)
        guard [limits.pathSegments,limits.pathBytes,limits.readBytes,limits.proofBytes,limits.proofObjects].allSatisfy({$0 < UInt64(Int.max)}),limits.pathSegments <= 128,limits.readBytes < UInt64(Int.max)/4,limits.pathBytes < UInt64(Int.max)/4 else {throw table.fail(.invalidProfileConfiguration)}
    }
    package func close(){closed=true}
    private func check()throws {
        try table.budget.checkCancellation();guard !closed else {throw table.fail(.preparationClosed)}
    }
    private func event(_ e:_SCCDirectoryEvent)throws {
        try check()
        #if DEBUG
        try _probe?(e)
        #endif
        try check()
    }
    private func step<T>(_ body:()throws->T)throws->T {
        guard !active else {closed=true;throw table.fail(.accountingFailure)};active=true;defer{active=false}
        do {try check();try table.call();try event(.entry);let result=try body();try event(.result);return result}
        catch {closed=true;throw table.physical.map(error)}
    }
    package func root(_ json:JSON,stage:any _SCCKStage,chunk:Int=65536)throws->_SCCVRoot {
        try step {
            guard (1...65536).contains(chunk) else {throw table.fail(.invalidProfileConfiguration)}
            let encoded=try value.encode(json),builder=try _SCCKBuilder(owner:table.physical,total:UInt64(encoded.wire.bytes.count),stage:_SCCTStageWindow(_SCCDirectoryStage(stage,check:{try self.check()}),owner:table))
            for start in stride(from:0,to:encoded.wire.bytes.count,by:chunk){try check();try builder.append(encoded.wire.bytes[start..<min(start+chunk,encoded.wire.bytes.count)])}
            let layout=try builder.finish();guard layout.anchor.blob == encoded.blob.id else {throw table.fail(.artifactIntegrityFailure)}
            return .init(encoded,layout:layout,stage:stage,issuer:issuer)
        }
    }
    private func index(_ wire:_SCCVBytes)throws->_SCCVCoordinates {
        try event(.coordinate);let index=try value.coordinates(wire,table:table)
        #if DEBUG
        try _coordinateProbe?(index)
        #endif
        try check();return index
    }
    /// Sorted families, one closed row at a time. No encoded row corpus.
    private func project(_ index:_SCCVCoordinates,_ emit:([UInt8],_SCCDirectoryRow)throws->Void)throws {
        let scratch=try table.budget.reserve(.retainedBytes,amount:try table.add(try table.multiply(UInt64(index.nodes.count),32),131072));defer{scratch.release()}
        let nodes=index.nodes,wire=index.wire.bytes
        func key(_ n:Int)throws->[UInt8] {guard let r=nodes[n].key else {throw table.fail(.physicalIndexMismatch)};try table.work(UInt64(r.count));return Array(wire[r])}
        func send(_ k:_SCCDirectoryKey,_ row:_SCCDirectoryRow)throws {try event(.emit);try emit(k.bytes(table),row);try check()}
        for (i,n) in nodes.enumerated(){try send(.header(UInt64(i)),.header(children:n.count,kind:UInt64(n.kind),length:UInt64(n.end-n.start),offset:UInt64(n.start),parent:n.parent.map{UInt64($0)}))}
        for (i,n) in nodes.enumerated() where n.kind == 5 || n.kind == 6 {
            try table.work(1);var child=i+1
            if n.kind == 5 {
                for ordinal in 0..<n.count {try send(.array(UInt64(i),ordinal),.child(node:UInt64(child),ordinal:nil));child=nodes[child].after}
            } else {
                var order:[Int]=[];order.reserveCapacity(Int(n.count))
                for _ in 0..<n.count {try table.work(1);order.append(child);child=nodes[child].after}
                try table.work(UInt64(order.count));var temp=Array(repeating:0,count:order.count);var width=1
                func less(_ a:Int,_ b:Int)throws->Bool {
                    let x=nodes[a].key!,y=nodes[b].key!;let count=min(x.count,y.count);var p=0
                    while p<count {let end=min(p+Int(table.quantum),count);try table.work(UInt64(end-p));while p<end {let l=wire[x.lowerBound+p],r=wire[y.lowerBound+p];if l != r{return l<r};p += 1}}
                    try table.work(1);return x.count<y.count
                }
                while width<order.count {
                    for lo in stride(from:0,to:order.count,by:width*2) {
                        let middle=min(lo+width,order.count),end=min(lo+width*2,order.count);var a=lo,b=middle
                        for k in lo..<end {try table.work(1);if try a<middle && (b==end || less(order[a],order[b])){temp[k]=order[a];a += 1}else{temp[k]=order[b];b += 1}}
                    }
                    swap(&order,&temp);width *= 2
                }
                for c in order {try send(.object(UInt64(i),key(c)),.child(node:UInt64(c),ordinal:nodes[c].ordinal))}
            }
        }
        for (i,n) in nodes.enumerated() where n.kind == 6 {
            try table.work(1);var child=i+1
            for ordinal in 0..<n.count {let text=try _SCCDirectoryCodec(owner:table).property(key(child));try send(.member(UInt64(i),ordinal),.member(node:UInt64(child),key:text));child=nodes[child].after}
        }
    }
    package func build(_ root:_SCCVRoot,stage:any _SCCKStage,producerSplit:UInt64=1)throws->_SCCValueDirectory {
        try step {
            guard root.issuer === issuer,ObjectIdentifier(root.stage)==ObjectIdentifier(stage) else {throw table.fail(.artifactIntegrityFailure)}
            guard !root.consumed else {throw table.fail(.preparationClosed)};root.consumed=true
            guard producerSplit > 0 else {throw table.fail(.invalidProfileConfiguration)}
            let index=try index(root.encoded.wire),guarded=_SCCDirectoryStage(stage,check:{try self.check()}),writer=try _SCCTBuilder(directory:table,total:index.rowCount,stage:guarded),codec=try _SCCDirectoryCodec(owner:table)
            var emitted:UInt64=0
            try project(index){key,row in
                if emitted%producerSplit == 0 {try writer.checkpoint()}
                let payload=try codec.stage(row,key:key,into:guarded)
                #if DEBUG
                try self._rowProbe?(key,row,payload)
                #endif
                try self.check();try writer.append(key:key,payload:payload);emitted=try self.table.add(emitted,1)
            }
            guard emitted==index.rowCount else {throw table.fail(.physicalIndexMismatch)}
            let layout=try writer.finish(),lease=try table.budget.reserve(.retainedBytes,amount:512)
            try check();return .init(root:root,table:layout,nodes:UInt64(index.nodes.count),lease:lease)
        }
    }
    /// Complete unqualified stored observations, never a caller-hash shortcut.
    package func validate(root:_SCCKAnchor,tablePayload:_SCCKAnchor,source:any _SCCKFetch)throws->_SCCValueDirectory {
        try step {
            try table.cap(root.total,value.limits.wireBytes)
            guard tablePayload.total<=184 else {throw table.fail(.physicalObjectInvalid)}
            let fetch=_SCCDirectoryFetch(source,owner:table,limits:limits,check:{try self.check()}),byteOwner=try _SCCKOwner(budget:table.budget,rowPayload:true)
            let input=try _SCCKVerifier(owner:byteOwner,source:fetch).prepare(root,offset:0,length:root.total,full:true)
            let decoded=try value.decode(input.bytes)
            let wireLease=try table.budget.reserve(.retainedBytes,amount:try table.add(256,table.multiply(root.total,2)))
            let wire=_SCCVBytes(input.bytes,region:wireLease),index=try index(wire)
            let descriptorInput=try _SCCKVerifier(owner:byteOwner,source:fetch).prepare(tablePayload,offset:0,length:tablePayload.total,full:true)
            let descriptor=try _SCCPCodec(owner:table).parseDescriptor(descriptorInput.bytes)
            guard descriptor.profile == _SCCDirectoryCodec.profile else {throw table.fail(.unsupportedRequiredProfile)}
            if descriptor.rows > index.rowCount {throw table.fail(.physicalIndexMismatch)}
            let reader=_SCCTReader(directoryObservation:table,descriptor:descriptor,payload:tablePayload,source:fetch)
            _ = try reader.observeDirectoryAudit();try event(.validate)
            try project(index){key,expected in
                let found=try reader.observeDirectoryPoint(key)
                guard let actual=found.rows.first?.directory else {throw self.table.fail(.artifactIntegrityFailure)}
                guard try _SCCDirectoryCodec(owner:self.table).matches(actual.row,expected) else {throw self.table.fail(.physicalIndexMismatch)}
                try self.event(.validate)
            }
            guard descriptor.rows==index.rowCount else {throw table.fail(.artifactIntegrityFailure)}
            let lease=try table.budget.reserve(.retainedBytes,amount:512);try check()
            return .init(root:root,table:descriptor,payload:tablePayload,nodes:UInt64(index.nodes.count),source:source,input:input,decoded:decoded,lease:lease)
        }
    }
    package func prepare(_ binding:_SCCValueDirectory,path:[ContentPathSegment],source:any _SCCKFetch)throws->_SCCDirectoryPrepared? {
        try step {
            guard binding.root.total>=7 else {throw table.fail(.physicalIndexMismatch)}
            try table.cap(UInt64(path.count),limits.pathSegments)
            let pathCap=min(limits.pathBytes,table.budget.snapshot().caps[.typedPathEncodedBytes]!)
            let region=try table.budget.reserve(.retainedBytes,amount:try table.add(try table.multiply(limits.readBytes,2),try table.add(try table.multiply(pathCap,4),try table.add(try table.multiply(limits.pathSegments+1,256),131072))))
            let fetch=_SCCDirectoryFetch(source,owner:table,limits:limits,check:{try self.check()})
            let reader=_SCCTReader(directoryObservation:table,descriptor:binding.table,payload:binding.tablePayload,source:fetch),codec=try _SCCDirectoryCodec(owner:table)
            func lookup(_ key:_SCCDirectoryKey,required:Bool=true)throws->_SCCDirectoryRow? {
                let bytes=try key.bytes(table),batch=try reader.observeDirectoryPoint(bytes)
                #if DEBUG
                try self._lookupProbe?(bytes,batch.rows.first?.directory?.row)
                #endif
                try self.check()
                guard let row=batch.rows.first?.directory else {if required{throw table.fail(.artifactIntegrityFailure)};return nil};return row.row
            }
            func header(_ id:UInt64)throws->_SCCDirectoryRow {
                guard id<binding.nodes,let h=try lookup(.header(id)),case .header(let count,let kind,let length,let offset,let parent)=h else {throw table.fail(.physicalIndexMismatch)}
                let (end,overflow)=offset.addingReportingOverflow(length)
                guard !overflow,end<=binding.root.total,offset>=6,kind<=6,(kind>=5 || count==0),count<binding.nodes,(id==0 ? parent==nil && offset==6 && length==binding.root.total-6 : parent != nil && parent!<id) else {throw table.fail(.physicalIndexMismatch)}
                return h
            }
            var node:UInt64=0,h=try header(0),visited:[UInt64]=[0],pathBytes:UInt64=0
            visited.reserveCapacity(path.count+1)
            for segment in path {
                try event(.path)
                guard case .header(let count,let kind,let length,let offset,_)=h else {throw table.fail(.physicalIndexMismatch)}
                let child:UInt64
                switch segment {
                case .property(let property):
                    guard kind==6 else {throw table.fail(.wrongValueKind)}
                    var countBytes:UInt64=0
                    for _ in property.string.utf8 {try table.work(1);countBytes=try table.add(countBytes,1);try table.cap(countBytes,min(8182,pathCap))}
                    pathBytes=try table.add(pathBytes,try table.add(countBytes,9));try table.cap(pathBytes,pathCap)
                    let key=Array(property.string.utf8);_ = try codec.property(key)
                    guard let row=try lookup(.object(node,key),required:false) else {return nil}
                    guard case .child(let c,let ordinal?)=row,ordinal<count,let member=try lookup(.member(node,ordinal)),case .member(let memberChild,let memberKey)=member,memberChild==c,try codec.equalKeys(memberKey,property) else {throw table.fail(.physicalIndexMismatch)};child=c
                case .index(let index):
                    guard kind==5 else {throw table.fail(.wrongValueKind)}
                    guard Int(exactly:index) != nil else {throw table.fail(.readLimitExceeded)}
                    pathBytes=try table.add(pathBytes,9);try table.cap(pathBytes,pathCap)
                    if index>=count{return nil}
                    guard let row=try lookup(.array(node,index)),case .child(let c,nil)=row else {throw table.fail(.physicalIndexMismatch)};child=c
                }
                let next=try header(child)
                guard case .header(_,_,let childLength,let childOffset,let parent)=next,parent==node,child>node,childOffset>offset,childLength<=length,childOffset-offset<=length-childLength else {throw table.fail(.physicalIndexMismatch)}
                node=child;h=next;visited.append(node)
            }
            guard case .header(let selectedCount,let kind,let selectedLength,let selectedOffset,_)=h else {throw table.fail(.physicalIndexMismatch)}
            let offset=path.isEmpty ? 0:selectedOffset,length=path.isEmpty ? binding.root.total:selectedLength
            let wireLength=try table.add(length,path.isEmpty ? 0:6)
            guard wireLength<=limits.readBytes else {throw table.fail(.readLimitExceeded)}
            try event(.source)
            let byteOwner=try _SCCKOwner(budget:table.budget,rowPayload:true)
            let input=try _SCCKVerifier(owner:byteOwner,source:fetch).prepare(binding.root,offset:offset,length:length,full:path.isEmpty)
            var bytes:[UInt8]=[];bytes.reserveCapacity(Int(wireLength))
            if !path.isEmpty {try table.append([83,67,67,86,0,1][...],to:&bytes)}
            try table.append(input.bytes[...],to:&bytes)
            guard bytes.count>=7,UInt64(bytes[6])==kind else {throw table.fail(.artifactIntegrityFailure)}
            let decoded=try value.decode(bytes);try check()
            let actualCount:UInt64
            switch decoded.value {case .array(let a):actualCount=UInt64(a.count);case .object(let o):actualCount=UInt64(o.count);default:actualCount=0}
            guard actualCount==selectedCount else {throw table.fail(.physicalIndexMismatch)}
            return .init(decoded,node:node,header:h,visited:visited,offset:offset,length:length,lease:region,binding:binding)
        }
    }
}
