import Testing
import Foundation
import JSON
@testable import _ContentDigestSupport
@testable import ContentCollectionsCore
@testable import ContentCollectionsStorage

enum CC07 {
    static func fixture()throws->[String:Any]{try CC03.fixture("CC07-artifact-record-pairs-v1.json")}
    static func faults()throws->[String:Any]{try CC03.fixture("CC07-artifact-record-faults-v1.json")}
    static func root(_ caps:[ContentBudgetMetric:UInt64]=[:])throws->_ContentBudgetLedger {var c:[ContentBudgetMetric:UInt64]=[.workUnits:100000000000,.operations:20000000];for(k,v) in caps{c[k]=v};return try CC06.root(c)}
    static func engine(_ budget:_ContentBudgetLedger,limits:_SCCArtifactPairLimits = .init(),records:_SCCArtifactLimits = .init())throws->_SCCArtifactPairEngine {try .init(directory:CC06.engine(budget),limits:limits,recordLimits:records)}
    static func revision(_ s:String)throws->ContentRevisionID {try .init(verifiedBytes:CC03.bytes(String(s.dropFirst(3))))}
    static func emit(_ id:String,_ fields:[String:Any]=[:])throws {var r=fields;r["assertion"]=id;print("CC07 "+String(decoding:try JSONSerialization.data(withJSONObject:r,options:[.sortedKeys]),as:UTF8.self))}
    static func roots(_ pair:_SCCRootArtifactPair)->[[String:String]] {pair.physicalRoots.map{["revision":$0.revision.description,"format":$0.format,"role":$0.role,"root":$0.root.description]}}
    static func validate(_ fixture:[String:Any],engine:_SCCArtifactPairEngine,stage:CC04Stage)throws->_SCCRootArtifactPair {
        let r=fixture["rootRecord"] as? [String:Any] ?? [:],d=fixture["directoryRecord"] as! [String:Any]
        return try engine.validate(root:CC03.bytes(fixture["rootWireHex"] as? String ?? r["wireHex"] as! String),rootRevision:revision(fixture["rootClaimedRevision"] as? String ?? r["claimedRevision"] as? String ?? r["artifactRevision"] as! String),directory:CC03.bytes(d["wireHex"] as! String),directoryRevision:revision(d["claimedRevision"] as? String ?? d["artifactRevision"] as! String),source:stage)
    }
    static func source(_ id:String)throws->[String:Any] {try #require((CC06.fixture()["cases"] as! [[String:Any]]).first{$0["id"] as? String==id})}
    static func prepared(_ id:String,split:UInt64=1)throws->(_SCCValueDirectory,CC04Stage) {let e=try CC06.engine(root()),s=CC04Stage();let(_,d)=try CC06.make(source(id),engine:e,stage:s,split:split);return(d,s)}
    static func assertRecord(_ actual:_SCCArtifactRecordObservation,_ expected:[String:Any])throws {
        #expect(CC03.hex(actual.wire.bytes)==expected["wireHex"] as! String)
        #expect(actual.wire.bytes.count==expected["wireLength"] as! Int)
        #expect(actual.revision.description==expected["artifactRevision"] as! String)
    }
    static func probe(_ codec:_SCCArtifactRecordCodec,_ id:String) {
        var frames:[UInt64]=[],payload=0;var snapshots:[[String:Any]]=[]
        codec._probe={[weak codec] e in
            guard let codec else{return}
            switch e {
            case .hashAdmission:snapshots.append(["phase":"pre","snapshot":CC03.snapshot(codec.owner.budget)])
            case .hashAdmitted:snapshots.append(["phase":"admitted","snapshot":CC03.snapshot(codec.owner.budget)])
            case .hashBegin:snapshots.append(["phase":"entered","snapshot":CC03.snapshot(codec.owner.budget)])
            case .hashBytes(let n):frames.append(n)
            case .hashUpdated:payload += 1
            case .hashResult:snapshots.append(["phase":"result","snapshot":CC03.snapshot(codec.owner.budget)])
            case .result:
                if !frames.isEmpty {
                    let l=codec._hashLimits!
                    try emit("CC07_HASH_"+id,["framedLength":l.frameBytes,"labelBytes":l.labelBytes,"parts":l.parts,"chunkBytes":l.chunkBytes,"updates":frames,"payloadUpdates":payload,"work":codec._hashWork,"snapshots":snapshots,"returned":CC03.snapshot(codec.owner.budget)])
                    frames=[];payload=0;snapshots=[]
                }
            default:break
            }
        }
    }
}
@Suite(.serialized) struct CC07ArtifactTests {
    @Test func CC07_301_denseSmallKeysFullDirectoryAndUnchangedPacking()throws {
        let b=try CC07.root(),e=try CC06.engine(b),stage=CC04Stage()
        let r=try e.root(.array(Array(repeating:.null,count:256)),stage:stage),d=try e.build(r,stage:stage)
        #expect(r.encoded.wire.bytes.count==271 && d.nodes==257 && d.rows==513)
        #expect(d.table.height==0);#expect(stage.objects[d.table.root]?.bytes.count==47976)
        let checked=try CC06.engine(CC07.root()).validate(root:d.root,tablePayload:d.tablePayload,source:stage)
        #expect(checked.nodes==257 && checked.rows==513)
        try CC07.emit("CC07_H01_DENSE",["wireHex":CC03.hex(r.encoded.wire.bytes),"blob":d.root.blob.description,"sourceRoot":d.root.root.description,"tableRoot":d.table.root.description,"nodes":d.nodes,"rows":d.rows,"pageBytes":stage.objects[d.table.root]!.bytes.count,"snapshot":CC03.snapshot(b)])
    }
    @Test func CC07_302_303_codecOnlyExactTypedRoundTripsAndHistoricalPrimitive()throws {
        for c in try CC07.fixture()["descriptorOnly"] as! [[String:Any]] {
            let e=c["record"] as! [String:Any],b=try CC07.root(),codec=try _SCCArtifactRecordCodec(owner:.init(budget:b))
            CC07.probe(codec,c["id"] as! String)
            let a=try codec.decode(CC03.bytes(e["wireHex"] as! String),claimed:CC07.revision(e["artifactRevision"] as! String));try CC07.assertRecord(a,e)
            let round=try codec.encode(a.descriptor);try CC07.assertRecord(round,e)
            try CC07.emit("CC07_CODEC_\(c["id"]!)",["wireHex":CC03.hex(a.wire.bytes),"revision":a.revision.description,"pairIssued":false,"snapshot":CC03.snapshot(b)])
        }
        let historical=try CC07.fixture()["historicalDomainFixture"] as! [String:Any]
        let f=try #require((historical["frames"] as! [[String:Any]]).first{$0["label"] as? String=="scc.artifact-record.v1"})
        let parts=f["parts_hex"] as! [String],wire=CC03.bytes(parts[0]);var count:UInt64=0
        let digest=try SCCDigest(label:"scc.artifact-record.v1",partCount:1,limits:.init(frameBytes:UInt64(wire.count)+52,parts:1,labelBytes:22,chunkBytes:1024)){if case .bytes(let n)=$0 {count += n}}
        try digest.beginPart(byteCount:UInt64(wire.count));try digest.update(wire[...]);try digest.endPart();let result=try digest.finalize()
        #expect(CC03.hex(result)==f["sha256"] as! String);#expect(count==UInt64(wire.count)+52)
        let codec=try _SCCArtifactRecordCodec(owner:.init(budget:CC07.root()))
        _=try CC03.failure(.artifactEncodingInvalid){_ = try codec.decode(wire)}
        try CC07.emit("CC07_HISTORICAL_PRIMITIVE",["sha256":CC03.hex(result),"framedBytes":count,"typedRecordIssued":false])
    }
    @Test func CC07_304_305_allPairsTwoSplitsProducerAndUnqualifiedStoredValidation()throws {
        for p in try CC07.fixture()["pairs"] as! [[String:Any]] {
            let id=p["id"] as! String
            for split:UInt64 in [1,3] {
                let (binding,stage)=try CC07.prepared(p["sourceFixtureID"] as! String,split:split),budget=try CC07.root(),e=try CC07.engine(budget)
                e._recordProbe={CC07.probe($0,"\(id)_\(split)_producer")}
                let pair=try e.produce(binding,source:stage)
                try CC07.assertRecord(pair.root,p["rootRecord"] as! [String:Any]);try CC07.assertRecord(pair.directory,p["directoryRecord"] as! [String:Any])
                try CC07.emit("CC07_PAIR_\(id)_\(split)",["rootWire":CC03.hex(pair.root.wire.bytes),"directoryWire":CC03.hex(pair.directory.wire.bytes),"rootRevision":pair.root.revision.description,"directoryRevision":pair.directory.revision.description,"physicalRoots":CC07.roots(pair),"proofObjects":e._proofObjects,"proofBytes":e._proofBytes,"snapshot":CC03.snapshot(budget)])
                if split==3 {
                    let b=try CC07.root(),v=try CC07.engine(b);v._recordProbe={CC07.probe($0,"\(id)_stored")}
                    let validated=try CC07.validate(p,engine:v,stage:stage)
                    #expect(validated.binding.nodes==pair.binding.nodes && validated.binding.rows==pair.binding.rows)
                    try CC07.assertRecord(validated.root,p["rootRecord"] as! [String:Any]);try CC07.assertRecord(validated.directory,p["directoryRecord"] as! [String:Any])
                    try CC07.emit("CC07_STORED_"+id,["physicalRoots":CC07.roots(validated),"nodes":validated.binding.nodes,"rows":validated.binding.rows,"proofObjects":v._proofObjects,"proofBytes":v._proofBytes,"snapshot":CC03.snapshot(b)])
                }
            }
        }
    }
    @Test func CC07_306_allRehashedAndLiteralRecordFaults()throws {
        let (_,stage)=try CC07.prepared("null")
        for f in try CC07.faults()["recordFaults"] as! [[String:Any]] {
            let b=try CC07.root(),e=try CC07.engine(b),code=ContentFailureCode(rawValue:f["expectedCode"] as! String)!
            let failure=try CC03.failure(code){_ = try CC07.validate(f,engine:e,stage:stage)}
            #expect(failure==b.snapshot().primary)
            try CC07.emit("CC07_RECORD_FAULT_\(f["id"]!)",["code":failure.code.rawValue,"resource":failure.resource?.metric as Any? ?? NSNull(),"pairIssued":false,"fetched":stage.fetched,"snapshot":CC03.snapshot(b)])
            stage.fetched=[]
        }
    }
    @Test func CC07_307_everyAssignedPhysicalFaultProducerAndStored()throws {
        let pairs=try CC07.fixture()["pairs"] as! [[String:Any]]
        for f in try CC07.faults()["physicalFaults"] as! [[String:Any]] {
            let id=f["basePairID"] as! String,p=try #require(pairs.first{$0["id"] as? String==id})
            for lane in ["producer","stored"] {
                let (binding,stage)=try CC07.prepared(id),b=try CC07.root(),e=try CC07.engine(b)
                let target=try CC04.id(f["removeObjectID"] as? String ?? f["corruptObjectID"] as! String)
                let object=try #require(stage.objects[target])
                if f["removeObjectID"] != nil {stage.objects[target]=nil} else {var bytes=object.bytes;bytes[f["corruptByteOffset"] as! Int] ^= UInt8(f["xorByte"] as! Int);stage.objects[target]=try CC04.object(bytes,owner:e.owner.physical,id:target)}
                let failure=try CC03.failure(ContentFailureCode(rawValue:f["expectedCode"] as! String)!){if lane=="producer"{_ = try e.produce(binding,source:stage)}else{_ = try CC07.validate(p,engine:e,stage:stage)}}
                #expect(stage.fetched.contains(target.description))
                try CC07.emit("CC07_PHYSICAL_\(f["id"]!)_\(lane)",["target":target.description,"reached":true,"code":failure.code.rawValue,"pairIssued":false,"snapshot":CC03.snapshot(b)])
            }
        }
    }
}
