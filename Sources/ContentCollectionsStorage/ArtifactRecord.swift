import ContentCollectionsCore
import JSON
import _ContentDigestSupport

/// Closed typed observations. Neither a descriptor nor a digest grants completion.
package struct _SCCArtifactTree { package let length:UInt64; package let root:_SCCKID }
package struct _SCCArtifactSource { package let blob:ContentBlobID; package let length:UInt64; package let tree:_SCCArtifactTree }
package struct _SCCArtifactTable { package let height:UInt64; package let root:_SCCKID; package let rows:UInt64 }
package enum _SCCArtifactContext {
    case target(_SCCArtifactTree)
    case directory(tree:_SCCArtifactTree,nodes:UInt64,source:_SCCArtifactSource,table:_SCCArtifactTable)
}
package struct _SCCArtifactDependency { package let ordinal:UInt64; package let revision:ContentRevisionID; package let role:String }
package struct _SCCArtifactDescriptor {
    package let blob:ContentBlobID
    package let length:UInt64
    package let context:_SCCArtifactContext
    package let dependencies:[_SCCArtifactDependency]
}
package struct _SCCArtifactLimits {
    package var wireBytes:UInt64=65536, combinedBytes:UInt64=131072, dependencies:UInt64=64, roleBytes:UInt64=1024
    package var codec:_SCCVLimits
    package init(){var c=_SCCVLimits();c.wireBytes=65536;c.nodes=512;c.items=128;c.depth=16;c.keyBytes=128;c.stringBytes=1024;c.textBytes=32768;c.numberTokenBytes=32;c.numberDigits=20;c.absoluteExponent=19;codec=c}
}
package enum _SCCArtifactEvent:Equatable {
    case entry,result,hashAdmission,hashAdmitted,hashBegin,hashBytes(UInt64),hashUpdated(Int),hashFinalize,hashResult
}
package final class _SCCArtifactRecordObservation {
    package let descriptor:_SCCArtifactDescriptor
    package let wire:_SCCVBytes
    package let revision:ContentRevisionID
    // These owners travel with every observation alias, including after close.
    private let decoded:_SCCVDecoded
    private let auxiliary:ContentBudgetLease
    fileprivate init(_ descriptor:_SCCArtifactDescriptor,wire:_SCCVBytes,revision:ContentRevisionID,decoded:_SCCVDecoded,auxiliary:ContentBudgetLease){self.descriptor=descriptor;self.wire=wire;self.revision=revision;self.decoded=decoded;self.auxiliary=auxiliary}
}
private final class _SCCArtifactRecordState {
    let owner:_SCCTOwner
    let health:()throws->Void
    var active=false,closed=false
    init(_ owner:_SCCTOwner,_ health:@escaping ()throws->Void){self.owner=owner;self.health=health}
    func check()throws {try owner.budget.checkCancellation();try health();guard !closed else {throw owner.fail(.preparationClosed)}}
}
/// scc-artifact-record-logical-v1. Actual public JSON/SCCV and selected Crypto.
package final class _SCCArtifactRecordCodec {
    package let owner:_SCCTOwner
    package let value:_SCCVCodec
    package let limits:_SCCArtifactLimits
    package let auxiliaryBytes:UInt64
    private let state:_SCCArtifactRecordState
    #if DEBUG
    package var _probe:((_SCCArtifactEvent)throws->Void)?
    package private(set) var _hashLimits:SCCDigestLimits?
    package private(set) var _hashWork:UInt64=0
    #endif
    package init(owner:_SCCTOwner,limits:_SCCArtifactLimits = .init(),check:@escaping ()throws->Void = {})throws {
        self.owner=owner;self.limits=limits;let state=_SCCArtifactRecordState(owner,check);self.state=state
        guard limits.wireBytes<=65536,limits.combinedBytes<=131072,limits.dependencies<=64,limits.roleBytes<=1024,
              limits.codec.wireBytes<=limits.wireBytes,limits.codec.nodes<=512,limits.codec.items<=128,limits.codec.depth<=16,
              limits.codec.keyBytes<=128,limits.codec.stringBytes<=1024,limits.codec.textBytes<=32768,
              limits.codec.numberTokenBytes<=32,limits.codec.numberDigits<=20,limits.codec.absoluteExponent<=19 else {throw owner.fail(.invalidProfileConfiguration)}
        auxiliaryBytes=try owner.add(4096,owner.add(owner.multiply(limits.wireBytes,8),owner.add(owner.multiply(limits.dependencies,512),owner.multiply(limits.roleBytes,8))))
        value=try .init(budget:owner.budget,limits:limits.codec,checkOwner:{try state.check()})
    }
    package func close(){state.closed=true}
    private func check()throws {try state.check()}
    private func event(_ e:_SCCArtifactEvent)throws {try check();
        #if DEBUG
        try _probe?(e)
        #endif
        try check()
    }
    private func step<T>(_ body:()throws->T)throws->T {
        guard !state.active else {state.closed=true;throw owner.fail(.accountingFailure)};state.active=true;defer{state.active=false}
        do {try event(.entry);let r=try body();try event(.result);return r}catch{state.closed=true;throw value.map(error)}
    }
    private func names(_ j:JSON,_ expected:[String])throws->JSONObject {
        guard case .object(let o)=j,o.count==expected.count else {throw owner.fail(.artifactEncodingInvalid)}
        for (i,n) in expected.enumerated(){guard try compare(o[i].key.string,n)==0 else {throw owner.fail(.artifactEncodingInvalid)}}
        return o
    }
    /// Exact UTF-8 comparison, charged before each byte, without temporary arrays.
    func compare(_ a:String,_ b:String)throws->Int {
        var x=a.utf8.makeIterator(),y=b.utf8.makeIterator()
        while true {try owner.work(1);let l=x.next(),r=y.next();if l==nil{return r==nil ? 0:-1};if r==nil{return 1};if l != r{return l!<r! ? -1:1}}
    }
    private func text(_ j:JSON)throws->String {guard case .string(let s)=j else {throw owner.fail(.artifactEncodingInvalid)};return s}
    private func required(_ j:JSON,_ expected:String)throws {guard try compare(text(j),expected)==0 else {throw owner.fail(.unsupportedRequiredProfile)}}
    private func integer(_ j:JSON)throws->UInt64 {
        guard case .number(let n)=j else {throw owner.fail(.artifactEncodingInvalid)}
        return try value.json(.ordinalInteger){try n.integer(as:UInt64.self,limits:$0)}
    }
    private func number(_ n:UInt64)throws->JSON {
        let l=try owner.budget.reserve(.retainedBytes,amount:4096);defer{l.release()}
        try owner.work(20);let r=JSON.number(JSONNumber(integer:n));try check();return r
    }
    private func object(_ fields:[(String,JSON)])throws->JSON {
        .object(try value.json(.objectBuild){options in try JSONObject.build(limits:options){a in for (k,v) in fields{try owner.work(1);try a.append(k,value:v)}}})
    }
    private func digest(_ j:JSON,prefix:String)throws->[UInt8] {
        let s=try text(j)
        var iterator=s.utf8.makeIterator()
        for b in prefix.utf8 {try owner.work(1);guard iterator.next()==b else {throw owner.fail(.artifactEncodingInvalid)}}
        var out:[UInt8]=[];out.reserveCapacity(32);var high:UInt8?
        for _ in 0..<64 {
            try owner.work(1)
            guard let b=iterator.next() else {throw owner.fail(.artifactEncodingInvalid)}
            let n:UInt8
            switch b{case 48...57:n=b-48;case 97...102:n=b-87;default:throw owner.fail(.artifactEncodingInvalid)}
            if let h=high{out.append(h*16+n);high=nil}else{high=n}
        }
        try owner.work(1);guard iterator.next()==nil else {throw owner.fail(.artifactEncodingInvalid)}
        return out
    }
    private func tree(_ j:JSON)throws->_SCCArtifactTree {
        let o=try names(j,["format","length","root"]);try required(o[0].value,"scck-1")
        return try .init(length:integer(o[1].value),root:_SCCKID(digest(o[2].value,prefix:"o1-")))
    }
    private func role(_ s:String)throws {
        var n:UInt64=0;let cap=min(limits.roleBytes,owner.budget.snapshot().caps[.persistedJSONKeyBytes]!)
        for _ in s.utf8 {try owner.work(1);n=try owner.add(n,1);try owner.cap(n,cap)}
        guard n>0 else {throw owner.fail(.artifactEncodingInvalid)}
    }
    private func dependencies(_ a:[_SCCArtifactDependency])throws {
        try owner.cap(UInt64(a.count),limits.dependencies)
        var previous:_SCCArtifactDependency?
        for d in a {try role(d.role);if let p=previous {let c=try compare(p.role,d.role);guard c<0 || (c==0 && p.ordinal<d.ordinal) else {throw owner.fail(.artifactEncodingInvalid)}};previous=d}
    }
    private func parse(_ j:JSON)throws->_SCCArtifactDescriptor {
        let o=try names(j,["blobID","byteLength","context","dependencies","format","kind"])
        let blob=try ContentBlobID(verifiedBytes:digest(o[0].value,prefix:"sha256:")),length=try integer(o[1].value)
        let context:_SCCArtifactContext
        let kind=try text(o[5].value)
        if try compare(kind,"exactRoot")==0 {
            try required(o[4].value,"sccv-1");let c=try names(o[2].value,["byteTree","profile","purpose"])
            try required(c[1].value,"scc.target-root-context.v1");try required(c[2].value,"target");context = .target(try tree(c[0].value))
        } else if try compare(kind,"semanticMetadata")==0 {
            try required(o[4].value,"scct-1");let c=try names(o[2].value,["byteTree","nodeCount","profile","rowProfile","source","table"])
            try required(c[2].value,"scc.value-directory-context.v1");try required(c[3].value,"scc.value-directory.v1")
            let s=try names(c[4].value,["blobID","byteLength","byteTree","format"]);try required(s[3].value,"sccv-1")
            let source=try _SCCArtifactSource(blob:ContentBlobID(verifiedBytes:digest(s[0].value,prefix:"sha256:")),length:integer(s[1].value),tree:tree(s[2].value))
            let t=try names(c[5].value,["height","root","rowCount"])
            context = try .directory(tree:tree(c[0].value),nodes:integer(c[1].value),source:source,table:.init(height:integer(t[0].value),root:_SCCKID(digest(t[1].value,prefix:"o1-")),rows:integer(t[2].value)))
        } else {throw owner.fail(.unsupportedRequiredProfile)}
        guard case .array(let array)=o[3].value else {throw owner.fail(.artifactEncodingInvalid)}
        try owner.cap(UInt64(array.count),limits.dependencies)
        var deps:[_SCCArtifactDependency]=[];deps.reserveCapacity(array.count)
        for d in array {let v=try names(d,["ordinal","revisionID","role"]),s=try text(v[2].value);try role(s)
            deps.append(try .init(ordinal:integer(v[0].value),revision:ContentRevisionID(verifiedBytes:digest(v[1].value,prefix:"r1-")),role:s))}
        try dependencies(deps);return .init(blob:blob,length:length,context:context,dependencies:deps)
    }
    private func treeJSON(_ t:_SCCArtifactTree)throws->JSON {try object([("format",.string("scck-1")),("length",number(t.length)),("root",.string(t.root.description))])}
    private func project(_ d:_SCCArtifactDescriptor)throws->JSON {
        try dependencies(d.dependencies)
        let context:JSON,format:String,kind:String
        switch d.context {
        case .target(let t):context=try object([("byteTree",treeJSON(t)),("profile",.string("scc.target-root-context.v1")),("purpose",.string("target"))]);format="sccv-1";kind="exactRoot"
        case .directory(let t,let n,let s,let table):
            let source=try object([("blobID",.string(s.blob.description)),("byteLength",number(s.length)),("byteTree",treeJSON(s.tree)),("format",.string("sccv-1"))])
            let tab=try object([("height",number(table.height)),("root",.string(table.root.description)),("rowCount",number(table.rows))])
            context=try object([("byteTree",treeJSON(t)),("nodeCount",number(n)),("profile",.string("scc.value-directory-context.v1")),("rowProfile",.string("scc.value-directory.v1")),("source",source),("table",tab)]);format="scct-1";kind="semanticMetadata"
        }
        var deps:[JSON]=[];deps.reserveCapacity(d.dependencies.count)
        for d in d.dependencies {deps.append(try object([("ordinal",number(d.ordinal)),("revisionID",.string(d.revision.description)),("role",.string(d.role))]))}
        return try object([("blobID",.string(d.blob.description)),("byteLength",number(d.length)),("context",context),("dependencies",.array(deps)),("format",.string(format)),("kind",.string(kind))])
    }
    /// Actual streamed SCCD. Input belongs to an admitted record region.
    private func hash(_ wire:_SCCVBytes)throws->ContentRevisionID {
        let count=UInt64(wire.bytes.count),frame=try owner.add(count,52),updates=count/1024+(count%1024==0 ? 0:1)
        let cost=try owner.add(256,owner.multiply(try owner.add(5,updates),128))
        let used=try SCCDigestLimits(frameBytes:frame,parts:1,labelBytes:22,chunkBytes:1024)
        #if DEBUG
        _hashLimits=used;_hashWork=cost
        #endif
        try event(.hashAdmission)
        try owner.call();let call=try owner.budget.admitUnreportedCall(work:cost,numeric:nil,live:5152,minimumWork:cost,minimumLive:5152)
        var context:SCCDigest?
        defer{context=nil;call.allowance.consumeRemaining();call.retention.release()}
        try event(.hashAdmitted)
        context=try SCCDigest(label:"scc.artifact-record.v1",partCount:1,limits:used){[self,wire] b in
            withExtendedLifetime(wire){}
            switch b {
            case .begin:try event(.hashBegin)
            case .bytes(let n):try owner.work(n);try event(.hashBytes(n))
            case .finalize:try event(.hashFinalize)
            case .result:try event(.hashResult)
            }
        }
        try check();try context!.beginPart(byteCount:count)
        var i=0
        for start in stride(from:0,to:wire.bytes.count,by:1024){try check();try context!.update(wire.bytes[start..<min(start+1024,wire.bytes.count)]);i += 1;try event(.hashUpdated(i))}
        try context!.endPart();let bytes=try context!.finalize();try check()
        return try ContentRevisionID(verifiedBytes:bytes)
    }
    package func encode(_ descriptor:_SCCArtifactDescriptor)throws->_SCCArtifactRecordObservation {
        try step {
            // Count guards precede any projection/copy; the region owns typed IDs,
            // dependencies and wire aliases, in addition to the SCCV graph owner.
            try owner.cap(UInt64(descriptor.dependencies.count),limits.dependencies)
            let aux=try owner.budget.reserve(.retainedBytes,amount:auxiliaryBytes)
            let projection=try owner.budget.reserve(.retainedBytes,amount:value.regionBytes);defer{projection.release()}
            let json=try project(descriptor),encoded=try value.encode(json),decoded=try value.decode(encoded.wire.bytes)
            let parsed=try parse(decoded.value),revision=try hash(encoded.wire)
            return .init(parsed,wire:encoded.wire,revision:revision,decoded:decoded,auxiliary:aux)
        }
    }
    package func decode(_ input:[UInt8],claimed:ContentRevisionID?=nil)throws->_SCCArtifactRecordObservation {
        try step {
            try owner.cap(UInt64(input.count),limits.wireBytes)
            let aux=try owner.budget.reserve(.retainedBytes,amount:auxiliaryBytes)
            // Explicit owner copy, rather than retroactively leasing caller storage.
            var bytes:[UInt8]=[];bytes.reserveCapacity(input.count);try owner.append(input[...],to:&bytes)
            let decoded=try value.decode(bytes),descriptor=try parse(decoded.value)
            let wire=_SCCVBytes(bytes,region:aux),revision=try hash(wire)
            if let claimed,revision != claimed{throw owner.fail(.artifactIntegrityFailure)}
            return .init(descriptor,wire:wire,revision:revision,decoded:decoded,auxiliary:aux)
        }
    }
}
