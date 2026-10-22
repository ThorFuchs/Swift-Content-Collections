import Testing
import Foundation
import JSON
@testable import ContentCollectionsCore
@testable import ContentCollectionsStorage

extension CC08 {
    /// Finite hostile transport construction. These facts are ordinary row/tree
    /// primitives, never a completed identity constructor or semantic receipt.
    static func forged(_ original:_SCCIdentityIndex,stage:CC04Stage,rows:[([UInt8],UInt64)]?=nil,raw:String?=nil)throws->_SCCArtifactRecordObservation {
        let budget=try root(),owner=try _SCCTOwner(budget:budget),scratch=try budget.reserve(.retainedBytes,amount:8388608);defer{scratch.release()}
        let descriptor:_SCCTDescriptor,anchor:_SCCKAnchor
        if let rows {
            let builder=try _SCCTBuilder(owner:owner,total:UInt64(rows.count),stage:stage),codec=try _SCCIdentityCodec(owner:owner)
            for (key,n) in rows {try builder.append(key:key,payload:codec.stage(n,into:stage))}
            let layout=try builder.finish();descriptor=layout.descriptor;anchor=layout.payload.anchor
        } else {
            let old=try _SCCPCodec(owner:owner).parse(stage.objects[original.table.root]!.bytes)
            var references=old.rows
            if raw=="invalidUTF8" {let first=references.removeFirst();references.append(.init(key:[255],blob:first.blob,root:first.root,length:first.length))}
            if raw=="duplicate" {references[1]=references[0]}
            if raw=="outOfOrder" {references.swapAt(0,1)}
            func page(_ level:Int,_ rows:[_SCCPRow],_ children:[_SCCPChild]=[])throws->_SCCKObject {
                let codec=_SCCPCodec(owner:owner),bytes=try codec.frame(level,rows:rows,children:children),id=try codec.pageID(bytes)
                let object=try CC04.object(bytes,owner:owner.physical,id:id);try stage.put(object);return object
            }
            let root:_SCCKID,height:Int
            if raw=="alternatePacking" {
                let left=Array(references.prefix(4)),right=Array(references.dropFirst(4)),a=try page(0,left),b=try page(0,right)
                let children=[_SCCPChild(first:left.first!.key,last:left.last!.key,rows:UInt64(left.count),id:a.id),.init(first:right.first!.key,last:right.last!.key,rows:UInt64(right.count),id:b.id)]
                root=try page(1,[],children).id;height=1
            } else {root=try page(0,references).id;height=0}
            descriptor = .init(profile:raw=="unknownProfile" ? "scc.identity.v99":_SCCIdentityCodec.profile,height:height,rows:UInt64(references.count),root:root)
            let bytes=try _SCCPCodec(owner:owner).descriptor(descriptor),builder=try _SCCKBuilder(owner:owner.physical,total:UInt64(bytes.count),stage:stage)
            try builder.append(bytes[...]);anchor=try builder.finish().anchor
        }
        guard case .identity(let c)=original.artifact.descriptor.context else {throw ContentFailure(code:.accountingFailure,phase:.verification)}
        let context=_SCCIdentityContext(anonymous:c.anonymous,tree:.init(length:anchor.total,root:anchor.root),collection:c.collection,generation:c.generation,identified:c.identified,policy:c.policy,records:c.records,rootArtifact:c.rootArtifact,table:.init(height:UInt64(descriptor.height),root:descriptor.root,rows:descriptor.rows))
        return try _SCCArtifactRecordCodec(owner:owner).encode(.init(blob:anchor.blob,length:anchor.total,context:.identity(context),dependencies:original.artifact.descriptor.dependencies))
    }
}
@Suite(.serialized) struct CC08IdentityFaultTests {
    @Test func CC08_403_strictGenerationPolicyContextAndFieldTypes()throws {
        let c=try CC08.caseNamed("required-exact-order"),original=(c["indexArtifact"] as! [String:Any])["descriptor"] as! [String:Any]
        for mode in ["uppercaseGeneration","zeroGeneration","shortGeneration","emptyCollection","wrongCollectionKind","unknownStep","extraStepField","wrongPropertyKind","unknownPolicy","unknownRootMode","unknownRowProfile","missingField"] {
            var descriptor=original,ctx=descriptor["context"] as! [String:Any],policy=ctx["policy"] as! [String:Any]
            let expected:ContentFailureCode
            switch mode {
            case "uppercaseGeneration":ctx["generationID"]="g1-"+String(repeating:"AB",count:16);expected = .artifactEncodingInvalid
            case "zeroGeneration":ctx["generationID"]="g1-"+String(repeating:"00",count:16);expected = .artifactEncodingInvalid
            case "shortGeneration":ctx["generationID"]="g1-01";expected = .artifactEncodingInvalid
            case "emptyCollection":ctx["collectionID"]="";expected = .artifactEncodingInvalid
            case "wrongCollectionKind":ctx["collectionID"]=NSNull();expected = .artifactEncodingInvalid
            case "unknownStep":policy["path"]=[["pointer":"/id"]];expected = .artifactEncodingInvalid
            case "extraStepField":policy["path"]=[["property":"id","index":0]];expected = .artifactEncodingInvalid
            case "wrongPropertyKind":policy["path"]=[["property":3]];expected = .artifactEncodingInvalid
            case "unknownPolicy":policy["profile"]="scc.identity-path-policy.v99";expected = .unsupportedRequiredProfile
            case "unknownRootMode":ctx["rootMode"]="other";expected = .unsupportedRequiredProfile
            case "unknownRowProfile":ctx["rowProfile"]="scc.identity.v99";expected = .unsupportedRequiredProfile
            default:ctx.removeValue(forKey:"recordCount");expected = .artifactEncodingInvalid
            }
            ctx["policy"]=policy;descriptor["context"]=ctx
            // Bounded unqualified literal transport; actual public JSON and the
            // actual SCCV gateway encode it. No typed record completion is forged.
            let text=try JSONSerialization.data(withJSONObject:descriptor,options:[.sortedKeys]);#expect(text.count<8192)
            let b=try CC08.root(),j=try CC03.parsed(String(decoding:text,as:UTF8.self)),wire=try _SCCVCodec(budget:b).encode(j),codec=try _SCCArtifactRecordCodec(owner:.init(budget:b))
            let f=try CC03.failure(expected){_ = try codec.decode(wire.wire.bytes)}
            try CC08.emit("CC08_TYPED_LITERAL_"+mode,["wireHex":CC03.hex(wire.wire.bytes),"rawBlob":wire.blob.id.description,"code":f.code.rawValue,"completedIndexIssued":false,"snapshot":CC03.snapshot(b)])
        }
    }
    @Test func CC08_405_freshlyRehashedRowsProfilesPackingAndNonissuingObservations()throws {
        let c=try CC08.caseNamed("required-exact-order"),(pair,stage)=try CC08.prepared(c),base=try CC08.produce(c,CC08.engine(CC08.root()),pair,stage)
        let rows=(c["rows"] as! [[String:Any]]).map{(CC03.bytes($0["keyHex"] as! String),UInt64($0["ordinal"] as! Int))}
        for name in ["wrongOrdinal","outOfRange","missingRow","extraRow","missingExpectedKey","emptyKey","invalidUTF8","duplicate","outOfOrder","unknownProfile","alternatePacking"] {
            var changed=rows;let raw:String?,expected:ContentFailureCode
            switch name {
            case "wrongOrdinal":changed[0].1=0;raw=nil;expected = .physicalIndexMismatch
            case "outOfRange":changed[0].1=base.recordCount;raw=nil;expected = .physicalIndexMismatch
            case "missingRow":changed.removeLast();raw=nil;expected = .physicalIndexMismatch
            case "extraRow":changed.insert((Array("!extra".utf8),0),at:1);raw=nil;expected = .physicalIndexMismatch
            case "missingExpectedKey":changed[0].0=Array("!different".utf8);raw=nil;expected = .artifactIntegrityFailure
            case "emptyKey":changed[0].0=[];raw=nil;expected = .physicalIndexMismatch
            case "invalidUTF8":raw=name;expected = .artifactEncodingInvalid
            case "unknownProfile":raw=name;expected = .unsupportedRequiredProfile
            default:raw=name;expected = .physicalObjectInvalid
            }
            let record=try CC08.forged(base,stage:stage,rows:raw==nil ? changed:nil,raw:raw),b=try CC08.root(),e=try CC08.engine(b)
            let f=try CC03.failure(expected){_ = try CC08.revalidate(base,e,stage,record:record)}
            #expect(f==b.snapshot().primary)
            try CC08.emit("CC08_REHASHED_TABLE_"+name,["wireHex":CC03.hex(record.wire.bytes),"claimed":record.revision.description,"code":f.code.rawValue,"completedIndexIssued":false,"snapshot":CC03.snapshot(b)])
        }
        // An authenticated row observation is deliberately weaker than complete
        // root correspondence. Ordinary issuing reader methods still refuse.
        let record=try CC08.forged(base,stage:stage,rows:[(Array("x".utf8),999)])
        guard case .identity(let ctx)=record.descriptor.context else {Issue.record("wrong context");return}
        let b=try CC08.root(),owner=try _SCCTOwner(budget:b),payload=_SCCKAnchor(blob:record.descriptor.blob,total:record.descriptor.length,root:ctx.tree.root,height:0)
        let d=_SCCTDescriptor(profile:_SCCIdentityCodec.profile,height:Int(ctx.table.height),rows:ctx.table.rows,root:ctx.table.root)
        let reader=_SCCTReader(identityObservation:owner,descriptor:d,payload:payload,source:stage)
        let observation=try reader.observeIdentityPoint(Array("x".utf8));#expect(observation.rows.first?.ordinal==999)
        _ = try CC03.failure(.accountingFailure){_ = try reader.point(Array("x".utf8))}
        try CC08.emit("CC08_NONISSUING_IDENTITY_OBSERVATION",["observedOrdinal":999,"layoutIssued":false,"completedIndexIssued":false,"snapshot":CC03.snapshot(b)])
    }
    @Test func CC08_405_currentPairAndIndexPhysicalClosureOnBothRoutes()throws {
        let c=try CC08.caseNamed("required-exact-order"),(pair,stage)=try CC08.prepared(c),index=try CC08.produce(c,CC08.engine(CC08.root()),pair,stage)
        let directory=c["basePair"] as! [String:Any],dir=directory["directory"] as! [String:Any],row=(dir["rows"] as! [[String:Any]])[0]
        let targets:[(String,_SCCKID,Bool)]=[("source",pair.binding.root.root,true),("directoryPayload",pair.binding.tablePayload.root,true),("directoryTable",pair.binding.table.root,true),("directoryRow",try CC04.id(row["payloadSCCKRoot"] as! String),true),("indexPayload",index.payload.root,false),("indexTable",index.table.root,false)]
        for (name,id,pairTarget) in targets {
            let original=stage.objects[id]!
            for lane in pairTarget ? ["producer","stored"]:["stored","lookup"] {
                for corruption in [false,true] {
                    let b=try CC08.root(),e=try CC08.engine(b);stage.fetched=[]
                    if corruption {var bytes=original.bytes;bytes[0] ^= 1;stage.objects[id]=try CC04.object(bytes,owner:e.owner.physical,id:id)}else{stage.objects[id]=nil}
                    let f=try CC03.failure(.artifactIntegrityFailure){switch lane{case "producer":_ = try CC08.produce(c,e,pair,stage);case "stored":_ = try CC08.revalidate(index,e,stage);default:_ = try e.lookup(index,id:"A",source:stage)}}
                    #expect(stage.fetched.contains(id.description));#expect(f==b.snapshot().primary)
                    try CC08.emit("CC08_PHYSICAL_\(name)_\(lane)_\(corruption)",["target":id.description,"corrupted":corruption,"code":f.code.rawValue,"reached":true,"completedIndexIssued":false,"snapshot":CC03.snapshot(b)])
                    stage.objects[id]=original
                }
            }
        }
        let qb=try CC08.root(),qe=try CC08.engine(qb),ref=(try _SCCPCodec(owner:qe.owner).parse(stage.objects[index.table.root]!.bytes)).rows.first{$0.key==Array("A".utf8)}!
        let missing=stage.objects.removeValue(forKey:ref.root)!
        _ = try CC03.failure(.artifactIntegrityFailure){_ = try qe.lookup(index,id:"A",source:stage)}
        #expect(stage.fetched.contains(ref.root.description));stage.objects[ref.root]=missing
        // A producer must read back emitted objects; a stage which silently loses
        // a provisional object cannot turn a complete old pair into an index.
        let fresh=try CC08.prepared(c),b=try CC08.root(),e=try CC08.engine(b);var lost:_SCCKID?
        fresh.1.onPut={o in if lost==nil{lost=o.id;fresh.1.objects[o.id]=nil}}
        _ = try CC03.failure(.artifactIntegrityFailure){_ = try CC08.produce(c,e,fresh.0,fresh.1)}
        #expect(lost != nil && fresh.1.fetched.contains(lost!.description));fresh.1.onPut=nil
        try CC08.emit("CC08_STAGE_LOST_ROW_READBACK",["lost":lost!.description,"completedIndexIssued":false,"snapshot":CC03.snapshot(b)])
    }
    @Test func CC08_406_selectedProofAvoidsUnrelatedLeafButFullAuditReachesIt()throws {
        let c=try CC08.caseNamed("cross-page-long-keys"),(pair,stage)=try CC08.prepared(c),index=try CC08.produce(c,CC08.engine(CC08.root()),pair,stage)
        let table=c["indexTable"] as! [String:Any],levels=table["levels"] as! [[[String:Any]]],leaf=try CC04.id(levels[0].last!["id"] as! String),original=stage.objects[leaf]!
        var bytes=original.bytes;bytes[0] ^= 1;stage.objects[leaf]=try CC04.object(bytes,owner:_SCCKOwner(budget:CC08.root()),id:leaf)
        let q=(c["pointQueries"] as! [[String:Any]]).first{!($0["pagePath"] as! [String]).contains(leaf.description)}!
        stage.fetched=[];let lookup=try CC08.engine(CC08.root()).lookup(index,id:q["idText"] as! String,source:stage)
        #expect(!stage.fetched.contains(leaf.description));if case .ordinal(let n)=lookup.value{#expect(n==UInt64(q["ordinal"] as! Int))}else{#expect(!(q["found"] as! Bool))}
        let selected=stage.fetched;stage.fetched=[]
        _ = try CC03.failure(.artifactIntegrityFailure){_ = try CC08.revalidate(index,CC08.engine(CC08.root()),stage)}
        #expect(stage.fetched.contains(leaf.description))
        try CC08.emit("CC08_SELECTED_VERSUS_FULL",["unrelatedLeaf":leaf.description,"selectedFetched":selected,"fullReached":stage.fetched.contains(leaf.description),"completedIndexIssued":false])
        stage.objects[leaf]=original
    }
}
