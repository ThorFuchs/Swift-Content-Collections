import Testing
import Foundation
import JSON
@testable import ContentCollectionsCore
@testable import ContentCollectionsStorage
@testable import _ContentDigestSupport

enum CC08 {
    static func fixture()throws->[String:Any]{try CC03.fixture("CC08-identity-index-v1.json")}
    static func faults()throws->[String:Any]{try CC03.fixture("CC08-identity-index-faults-v1.json")}
    static func cases()throws->[[String:Any]]{try fixture()["cases"] as! [[String:Any]]}
    static func caseNamed(_ name:String)throws->[String:Any]{try #require(cases().first{$0["id"] as? String==name})}
    static func root(_ caps:[ContentBudgetMetric:UInt64]=[:],start:ContinuousClock.Instant = .now)throws->_ContentBudgetLedger {
        var c:[ContentBudgetMetric:UInt64]=[.logicalIdentifierUTF8Bytes:1024,.persistedJSONKeyBytes:1024,.typedPathEncodedBytes:4096,.records:1024]
        for(k,v) in caps{c[k]=v};var all=ContentOperationalPolicy.defaults(for:.build).caps
        let finite:[ContentBudgetMetric:UInt64]=[.workUnits:100000000000,.numericWorkUnits:1000000000,.retainedBytes:268435456,.operations:20000000]
        for(k,v) in finite{all[k]=v}
        for(k,v) in c{all[k]=v}
        return _ContentBudgetLedger(policy:try .init(caps:all,deadlineMilliseconds:300000),phase:.materialization,start:start)
    }
    static func engine(_ b:_ContentBudgetLedger,limits:_SCCIdentityIndexLimits = .init())throws->_SCCIdentityIndexEngine {try .init(pair:CC07.engine(b),limits:limits)}
    static func emit(_ id:String,_ data:[String:Any]=[:])throws {var d=data;d["assertion"]=id;print("CC08 "+String(decoding:try JSONSerialization.data(withJSONObject:d,options:[.sortedKeys]),as:UTF8.self))}
    static func policy(_ p:[String:Any])->_SCCIdentityPolicy {
        let steps=(p["path"] as? [[String:Any]] ?? []).map{v->ContentPathSegment in if let s=v["property"] as? String{return .property(JSONKey(s))};return .index(UInt64(String(describing:v["index"]!))!)}
        switch p["mode"] as! String {case "required":return .required(steps);case "optional":return .optional(steps);case "none":return .none;default:return .origin}
    }
    static func request(_ c:[String:Any])throws->_SCCIdentityRequest {
        try .init(generation:.init(verifiedBytes:CC03.bytes(String((c["generationID"] as? String ?? "g1-"+String(repeating:"01",count:16)).dropFirst(3)))),collection:.init(exact:JSONKey(c["collectionID"] as? String ?? "records")),rootMode:ContentRootMode(rawValue:c["rootMode"] as? String ?? "records")!,policy:policy(c["policy"] as! [String:Any]))
    }
    static func prepared(_ c:[String:Any],split:UInt64=1)throws->(_SCCRootArtifactPair,CC04Stage) {
        let p=c["basePair"] as! [String:Any],b=try root(),directory=try CC06.engine(b),stage=CC04Stage()
        let(_,binding)=try CC06.make(p,engine:directory,stage:stage,split:split)
        let pair=try CC07.engine(root()).produce(binding,source:stage)
        try CC07.assertRecord(pair.root,p["rootRecord"] as! [String:Any]);try CC07.assertRecord(pair.directory,p["directoryRecord"] as! [String:Any])
        stage.fetched=[];return(pair,stage)
    }
    static func preparedAST(_ ast:[String:Any])throws->(_SCCRootArtifactPair,CC04Stage) {
        let d=try CC06.engine(root()),stage=CC04Stage(),input=try CC06.json(ast,engine:d),r=try d.root(input,stage:stage),binding=try d.build(r,stage:stage)
        let pair=try CC07.engine(root()).produce(binding,source:stage);stage.fetched=[];return(pair,stage)
    }
    static func produce(_ c:[String:Any],_ e:_SCCIdentityIndexEngine,_ pair:_SCCRootArtifactPair,_ stage:CC04Stage,split:UInt64=1)throws->_SCCIdentityIndex {
        guard case .index(let i)=try e.produce(request(c),pair:pair,source:stage,stage:stage,split:split) else {throw ContentFailure(code:.accountingFailure,phase:.verification)};return i
    }
    static func validate(_ c:[String:Any],_ e:_SCCIdentityIndexEngine,_ stage:CC04Stage,record:[String:Any]?=nil)throws->_SCCIdentityIndex {
        let p=c["basePair"] as! [String:Any],r=p["rootRecord"] as! [String:Any],d=p["directoryRecord"] as! [String:Any],i=record ?? c["indexArtifact"] as! [String:Any]
        return try e.validate(request(c),index:CC03.bytes(i["wireHex"] as! String),revision:CC07.revision(i["artifactRevision"] as! String),root:CC03.bytes(r["wireHex"] as! String),rootRevision:CC07.revision(r["artifactRevision"] as! String),directory:CC03.bytes(d["wireHex"] as! String),directoryRevision:CC07.revision(d["artifactRevision"] as! String),source:stage)
    }
    static func revalidate(_ i:_SCCIdentityIndex,_ e:_SCCIdentityIndexEngine,_ stage:CC04Stage,record:_SCCArtifactRecordObservation?=nil)throws->_SCCIdentityIndex {
        let r=record ?? i.artifact
        return try e.validate(i.request,index:r.wire.bytes,revision:r.revision,root:i.pair.root.wire.bytes,rootRevision:i.pair.root.revision,directory:i.pair.directory.wire.bytes,directoryRevision:i.pair.directory.revision,source:stage)
    }
    static func assertIndex(_ i:_SCCIdentityIndex,_ c:[String:Any])throws {
        #expect(i.recordCount==UInt64(c["recordCount"] as! Int));#expect(i.identifiedCount==UInt64(c["identifiedCount"] as! Int));#expect(i.anonymousCount==UInt64(c["anonymousCount"] as! Int))
        let t=c["indexTable"] as! [String:Any]
        #expect(i.table.root.description==t["root"] as! String);#expect(i.table.height==t["height"] as! Int);#expect(i.table.rows==UInt64(t["rowCount"] as! Int))
        #expect(i.payload.blob.description=="sha256:"+(t["descriptorRawSHA256"] as! String));#expect(i.payload.root.description==t["descriptorSCCKRoot"] as! String);#expect(i.payload.total==UInt64(t["descriptorLength"] as! Int))
        try CC07.assertRecord(i.artifact,c["indexArtifact"] as! [String:Any])
        #expect(i.artifact.descriptor.dependencies.count==1 && i.artifact.descriptor.dependencies[0].role=="root" && i.artifact.descriptor.dependencies[0].ordinal==0 && i.artifact.descriptor.dependencies[0].revision==i.pair.root.revision)
        #expect(i.pair.root.descriptor.dependencies.count==1 && i.pair.root.descriptor.dependencies[0].role=="valueIndex")
    }
    static func hashProbe(_ c:_SCCArtifactRecordCodec,_ id:String) {
        var updates:[UInt64]=[],options:[String:UInt64]=[:],admitted:[String:Any]=[:],pending:UInt64=0
        c.value._probe={[weak c] e in guard let c else{return};if case .jsonAdmitted=e,options.isEmpty {options=Dictionary(uniqueKeysWithValues:JSONResourceMetric.allCases.map{($0.rawValue,c.value._lastNativeLimits![$0])});#expect(options.count==49 && options["workUnits"]==65536 && options["numericWorkUnits"]==4096)}}
        c._probe={[weak c] e in guard let c else{return};switch e {
        case .hashAdmitted:admitted=CC03.snapshot(c.owner.budget);pending=c.owner.budget.snapshot().pending[.workUnits,default:0];#expect(pending>=c._hashWork)
        case .hashBytes(let n):updates.append(n);#expect(n<=1024)
        case .result:
            guard !updates.isEmpty else{return};let l=c._hashLimits!
            #expect(updates.reduce(0,+)==l.frameBytes);#expect(l.parts==1 && l.labelBytes==22 && l.chunkBytes==1024)
            #expect(c.owner.budget.snapshot().pending[.workUnits,default:0]==0)
            try emit("CC08_HASH_"+id,["framedBytes":l.frameBytes,"updates":updates,"escrow":c._hashWork,"scratch":5152,"admitted":admitted,"returned":CC03.snapshot(c.owner.budget),"options":options]);updates=[]
        default:break}}
    }
}

@Suite(.serialized) struct CC08IdentityTests {
    @Test func CC08_402_403_404_406_allExactProducersStoredValidatorsAndPointProofs()throws {
        for c in try CC08.cases() {
            let id=c["id"] as! String
            for split:UInt64 in [1,3] {
                let(pair,stage)=try CC08.prepared(c,split:split),b=try CC08.root(),e=try CC08.engine(b)
                let fixtureRegion=try b.reserve(.retainedBytes,amount:8388608);defer{fixtureRegion.release()}
                var rows:[[String:Any]]=[]
                e._recordProbe={CC08.hashProbe($0,"\(id)_\(split)_producer")}
                e._rowProbe={key,ordinal,payload in
                    let expected=(c["rows"] as! [[String:Any]])[rows.count]
                    #expect(CC03.hex(key)==expected["keyHex"] as! String);#expect(ordinal==UInt64(expected["ordinal"] as! Int))
                    #expect(payload.layout.anchor.blob.description=="sha256:"+(expected["payloadRawSHA256"] as! String));#expect(payload.layout.anchor.root.description==expected["payloadSCCKRoot"] as! String)
                    let object=try #require(stage.objects[payload.layout.anchor.root]),node=try e.owner.physical.parse(object.bytes)
                    let bytes=Array(object.bytes[node.payload]);#expect(CC03.hex(bytes)==expected["payloadHex"] as! String)
                    rows.append(["keyHex":CC03.hex(key),"ordinal":ordinal,"wireHex":CC03.hex(bytes),"blob":payload.layout.anchor.blob.description,"root":payload.layout.anchor.root.description])
                }
                let index=try CC08.produce(c,e,pair,stage,split:split);e._rowProbe=nil
                try CC08.assertIndex(index,c);#expect(rows.count==c["identifiedCount"] as! Int)
                let table=c["indexTable"] as! [String:Any];var pages:[[String:Any]]=[]
                for expected in (table["levels"] as! [[[String:Any]]]).flatMap({$0}) {
                    let object=try #require(stage.objects[CC04.id(expected["id"] as! String)])
                    #expect(object.bytes.count==expected["frameLength"] as! Int)
                    #expect(try CC04.raw(object.bytes,root:b)=="sha256:"+(expected["rawFrameSHA256"] as! String))
                    if let hex=expected["frameHex"] as? String {#expect(CC03.hex(object.bytes)==hex)}
                    let page=try _SCCPCodec(owner:e.owner).parse(object.bytes);#expect(page.level==expected["level"] as! Int)
                    #expect(page.total==UInt64(expected["rowCount"] as! Int));#expect(page.children.map{$0.id.description}==expected["childIDs"] as! [String])
                    pages.append(["id":object.id.description,"bytes":object.bytes.count,"rows":page.total,"children":page.children.map{$0.id.description}])
                }
                #expect(CC03.hex(stage.objects[index.payload.root]!.bytes.dropFirst(23).map{$0})==table["descriptorHex"] as! String)
                try CC08.emit("CC08_PRODUCER_\(id)_\(split)",["rows":rows,"pages":pages,"artifactWireHex":CC03.hex(index.artifact.wire.bytes),"revision":index.artifact.revision.description,"rootRevision":index.pair.root.revision.description,"directoryRevision":index.pair.directory.revision.description,"recordCount":index.recordCount,"identified":index.identifiedCount,"anonymous":index.anonymousCount,"proofObjects":e._proofObjects,"proofBytes":e._proofBytes,"snapshot":CC03.snapshot(b)])
                if split==3 {
                    let vb=try CC08.root(),v=try CC08.engine(vb);v._recordProbe={CC08.hashProbe($0,id+"_stored")}
                    let stored=try CC08.validate(c,v,stage);try CC08.assertIndex(stored,c)
                    try CC08.emit("CC08_STORED_"+id,["revision":stored.artifact.revision.description,"proofObjects":v._proofObjects,"proofBytes":v._proofBytes,"snapshot":CC03.snapshot(vb)])
                    let pageIDs=Set((table["levels"] as! [[[String:Any]]]).flatMap({$0}).map{$0["id"] as! String})
                    for (n,q) in (c["pointQueries"] as! [[String:Any]]).enumerated() {
                        stage.fetched=[];let qb=try CC08.root(),qe=try CC08.engine(qb),found=try qe.lookup(stored,id:q["idText"] as! String,source:stage)
                        switch found.value {case .missing:#expect(!(q["found"] as! Bool));case .ordinal(let ordinal):#expect(q["found"] as! Bool);#expect(ordinal==UInt64(q["ordinal"] as! Int))}
                        #expect(stage.fetched.filter{pageIDs.contains($0)}==q["pagePath"] as! [String])
                        try CC08.emit("CC08_QUERY_\(id)_\(n)",["queryHex":CC03.hex(Array((q["idText"] as! String).utf8)),"outcome":q["found"] as! Bool ? "ordinal":"missing","ordinal":q["ordinal"] ?? NSNull(),"fetched":stage.fetched,"proofObjects":qe._proofObjects,"proofBytes":qe._proofBytes,"snapshot":CC03.snapshot(qb)])
                    }
                }
            }
        }
    }
    @Test func CC08_401_noneOriginDocumentsAndSeparateExpectedTuple()throws {
        let c=try CC08.caseNamed("required-exact-order"),(pair,stage)=try CC08.prepared(c),r=try CC08.request(c)
        stage.objects=[:];let b=try CC08.root(),e=try CC08.engine(b)
        let none=_SCCIdentityRequest(generation:r.generation,collection:r.collection,rootMode:.document,policy:.none)
        guard case .noIndex=try e.produce(none,pair:pair,source:stage,stage:stage) else {Issue.record("none minted an index");return}
        #expect(stage.fetched.isEmpty && b.snapshot().spent[.records,default:0]==0 && b.snapshot().live[.retainedBytes,default:0]==0)
        let ob=try CC08.root(),origin=try CC08.engine(ob)
        _ = try CC03.failure(.unsupportedRequiredProfile){_ = try origin.produce(.init(generation:r.generation,collection:r.collection,rootMode:.records,policy:.origin),pair:pair,source:stage,stage:stage)}
        #expect(stage.fetched.isEmpty && ob.snapshot().spent[.workUnits,default:0]==0)
        let doc=try CC08.engine(CC08.root())
        _ = try CC03.failure(.wrongRootMode){_ = try doc.produce(.init(generation:r.generation,collection:r.collection,rootMode:.document,policy:r.policy),pair:pair,source:stage,stage:stage)}
        #expect(stage.fetched.isEmpty)
        try CC08.emit("CC08_ADMISSION_NONE_ORIGIN_DOCUMENT",["noneIssuedIndex":false,"fetched":stage.fetched,"originSnapshot":CC03.snapshot(ob),"noneSnapshot":CC03.snapshot(b)])
    }
    @Test func CC08_407_allElevenSourceFaultsBeforeAnyIndexRowEmission()throws {
        for f in try CC08.faults()["sourceFaults"] as! [[String:Any]] {
            let ast=f["AST"] as! [String:Any],(pair,stage)=try CC08.preparedAST(ast),b=try CC08.root(),e=try CC08.engine(b),before=stage.puts
            #expect(CC03.hex(try _SCCVCodec(budget:CC08.root(),callPolicy:.residentRoot).encode(CC06.json(ast,engine:CC06.engine(CC08.root()))).wire.bytes)==f["sourceWireHex"] as! String)
            let failure=try CC03.failure(ContentFailureCode(rawValue:f["expectedCode"] as! String)!){_ = try e.produce(CC08.request(f),pair:pair,source:stage,stage:stage)}
            #expect(stage.puts==before);#expect(failure==b.snapshot().primary)
            let spent=b.snapshot().spent,fetched=stage.fetched
            _ = try CC03.failure(failure.code){_ = try e.produce(CC08.request(f),pair:pair,source:stage,stage:stage)}
            #expect(b.snapshot().spent==spent && stage.fetched==fetched)
            try CC08.emit("CC08_SOURCE_FAULT_\(f["id"]!)",["code":failure.code.rawValue,"newPuts":stage.puts-before,"completedIndexIssued":false,"snapshot":CC03.snapshot(b)])
        }
    }
    @Test func CC08_404_allFifteenRehashedStoredFaults()throws {
        for f in try CC08.faults()["storedRecordFaults"] as! [[String:Any]] {
            let c=try CC08.caseNamed(f["baseCaseID"] as! String),(pair,stage)=try CC08.prepared(c)
            _ = try CC08.produce(c,CC08.engine(CC08.root()),pair,stage)
            let b=try CC08.root(),e=try CC08.engine(b),record=f["record"] as! [String:Any]
            let failure=try CC03.failure(ContentFailureCode(rawValue:f["expectedCode"] as! String)!){_ = try CC08.validate(c,e,stage,record:record)}
            #expect(failure==b.snapshot().primary)
            try CC08.emit("CC08_STORED_FAULT_\(f["id"]!)",["wireHex":record["wireHex"]!,"claimed":record["artifactRevision"]!,"code":failure.code.rawValue,"completedIndexIssued":false,"snapshot":CC03.snapshot(b)])
        }
    }
}
