import Testing
import Foundation
import JSON
@testable import ContentCollectionsCore
@testable import ContentCollectionsStorage

enum CC06 {
    static func fixture()throws->[String:Any]{try CC03.fixture("CC06-value-directory-v1.json")}
    static func emit(_ id:String,_ fields:[String:Any]=[:])throws {var row=fields;row["assertion"]=id;print("CC06 "+String(decoding:try JSONSerialization.data(withJSONObject:row,options:[.sortedKeys]),as:UTF8.self))}
    static func root(_ caps:[ContentBudgetMetric:UInt64]=[:],start:ContinuousClock.Instant = .now)throws->_ContentBudgetLedger {
        var c:[ContentBudgetMetric:UInt64]=[.workUnits:10000000000,.numericWorkUnits:1000000000,.retainedBytes:268435456,.operations:2000000,.persistedJSONKeyBytes:8192,.typedPathEncodedBytes:16384]
        for (k,v) in caps{c[k]=v};return try CC04.root(c,start:start)
    }
    static func engine(_ root:_ContentBudgetLedger,limits:_SCCDirectoryLimits?=nil,tableLimits:_SCCTLimits = .init(),valueLimits:_SCCVLimits = .init())throws->_SCCDirectoryEngine {
        var l=limits ?? .init();if limits == nil {l.pathBytes=16384}
        return try .init(table:.init(budget:root,limits:tableLimits),valueLimits:valueLimits,limits:l)
    }
    static func text(_ value:Any)->String {
        if let s=value as? String{return s};let r=value as! [String:Any]
        return (r["prefixUTF8"] as? String ?? "")+String(repeating:r["repeatUTF8"] as! String,count:r["count"] as! Int)
    }
    static func json(_ ast:[String:Any],engine:_SCCDirectoryEngine)throws->JSON {
        switch ast["tag"] as! Int {
        case 0:return .null
        case 1:return .boolean(false)
        case 2:return .boolean(true)
        case 3:return .number(try engine.value.json(.numberParse){try JSONNumber(parsing:ast["normalized"] as! String,limits:$0)})
        case 4:return .string(text(ast["text"]!))
        case 5:return .array(try (ast["items"] as! [[String:Any]]).map{try json($0,engine:engine)})
        default:
            let members=ast["members"] as! [[String:Any]]
            let values=try members.map{try json($0["value"] as! [String:Any],engine:engine)}
            return .object(try engine.value.json(.objectBuild){options in try JSONObject.build(limits:options){a in for (m,v) in zip(members,values){try a.append(text(m["key"]!),value:v)}}})
        }
    }
    static func make(_ row:[String:Any],engine:_SCCDirectoryEngine,stage:CC04Stage,split:UInt64=1)throws->(_SCCVRoot,_SCCValueDirectory) {
        let fixtureLease=try engine.table.budget.reserve(.retainedBytes,amount:4194304);defer{fixtureLease.release()}
        let ast=(row["source"] as! [String:Any])["AST"] as! [String:Any],input=try json(ast,engine:engine)
        let root=try engine.root(input,stage:stage,chunk:split == 1 ? 1024:65536)
        return(root,try engine.build(root,stage:stage,producerSplit:split))
    }
    static func path(_ query:[String:Any])->[ContentPathSegment] {(query["path"] as! [[String:Any]]).map {q in if let p=q["property"]{return .property(JSONKey(text(p)))};return .index(UInt64(q["index"] as! String)!)} }

}
@Suite(.serialized) struct CC06DirectoryTests {
    @Test func CC06_201_allExactVectorsCoordinatesRowsPagesAndStoredValidation()throws {
        for c in try CC06.fixture()["cases"] as! [[String:Any]] {
            for split:UInt64 in [1,3] {
                let root=try CC06.root(),engine=try CC06.engine(root),stage=CC04Stage(),expected=c["directory"] as! [String:Any]
                var actualRows:[[String:Any]]=[],coordinateRows:[[String:Any]]=[]
                let transcriptLease=try root.reserve(.retainedBytes,amount:4194304);defer{transcriptLease.release()}
                engine._coordinateProbe={index in
                    #expect(index.nodes.count == c["nodeCount"] as! Int);#expect(index.members == UInt64(c["objectMemberCount"] as! Int))
                    for (i,n) in index.nodes.enumerated() {
                        let e=(c["nodes"] as! [[String:Any]])[i]
                        #expect(n.kind == UInt8(e["kind"] as! Int));#expect(n.start == e["offset"] as! Int);#expect(n.end-n.start == e["length"] as! Int);#expect(n.count == UInt64(e["childCount"] as! Int))
                        #expect(n.parent == (e["parentNode"] as? Int))
                        coordinateRows.append(["id":i,"kind":n.kind,"offset":n.start,"length":n.end-n.start,"childCount":n.count,"parentNode":n.parent as Any? ?? NSNull()])
                    }
                }
                engine._rowProbe={key,row,payload in
                    let e=(expected["rows"] as! [[String:Any]])[actualRows.count]
                    try CC05.assertKey(key,e["key"] as! [String:Any],root:root)
                    #expect(payload.layout.anchor.total == UInt64(e["payloadLength"] as! Int));#expect(payload.layout.anchor.blob.description == "sha256:"+(e["payloadRawSHA256"] as! String));#expect(payload.layout.anchor.root.description == e["payloadSCCKRoot"] as! String)
                    if let hex=e["payloadHex"] as? String{#expect(CC03.hex(payload.wire.wire.bytes) == hex)}
                    let decoded=try _SCCDirectoryCodec(owner:engine.table).decode(payload.wire.wire.bytes,key:key);#expect(decoded.row == row)
                    actualRows.append(["key":try CC05.keyRecord(key,root:root),"length":payload.layout.anchor.total,"blob":payload.layout.anchor.blob.description,"root":payload.layout.anchor.root.description])
                }
                let (source,directory)=try CC06.make(c,engine:engine,stage:stage,split:split),s=c["source"] as! [String:Any]
                engine._rowProbe=nil;engine._coordinateProbe=nil
                #expect(source.layout.anchor.blob.description == "sha256:"+(s["rawSHA256"] as! String));#expect(source.layout.anchor.root.description == s["root"] as! String);#expect(source.layout.anchor.total == UInt64(s["length"] as! Int))
                #expect(directory.table.rows == UInt64(expected["rowCount"] as! Int));#expect(directory.table.height == expected["height"] as! Int);#expect(directory.table.root.description == expected["root"] as! String)
                #expect(directory.tablePayload.blob.description == "sha256:"+(expected["descriptorRawSHA256"] as! String));#expect(directory.tablePayload.root.description == expected["descriptorSCCKRoot"] as! String)
                var pages:[[String:Any]]=[]
                for e in (expected["levels"] as! [[[String:Any]]]).flatMap({$0}) {
                    let object=stage.objects[try CC04.id(e["id"] as! String)]!,page=try _SCCPCodec(owner:engine.table).parse(object.bytes),raw=try CC04.raw(object.bytes,root:root)
                    #expect(raw == "sha256:"+(e["rawFrameSHA256"] as! String));#expect(object.bytes.count == e["frameLength"] as! Int);#expect(page.total == UInt64(e["rowCount"] as! Int));#expect(page.children.map{$0.id.description} == e["childIDs"] as! [String])
                    if let hex=e["frameHex"] as? String{#expect(CC03.hex(object.bytes) == hex)}
                    pages.append(["id":object.id.description,"raw":raw,"length":object.bytes.count,"level":page.level,"rows":page.total,"children":page.children.map{$0.id.description}])
                }
                #expect(actualRows.count == expected["rowCount"] as! Int);#expect(stage.finishes == 1 && stage.aborts == 0)
                try CC06.emit("CC06_VECTOR_\(c["id"]!)_\(split)",["sourceBlob":source.layout.anchor.blob.description,"sourceRoot":source.layout.anchor.root.description,"sourceLength":source.layout.anchor.total,"nodes":coordinateRows,"rows":actualRows,"pages":pages,"tableRoot":directory.table.root.description,"tableBlob":directory.tablePayload.blob.description,"tableSCCK":directory.tablePayload.root.description,"height":directory.table.height,"snapshot":CC03.snapshot(root)])
                if split == 3 {
                    let verifier=try CC06.engine(CC06.root());let validated=try verifier.validate(root:directory.root,tablePayload:directory.tablePayload,source:stage)
                    #expect(validated.nodes == directory.nodes && validated.rows == directory.rows && validated.root.blob == directory.root.blob)
                    try CC06.emit("CC06_VALIDATED_\(c["id"]!)",["nodes":validated.nodes,"rows":validated.rows,"snapshot":CC03.snapshot(verifier.table.budget)])
                }
            }
        }
    }
    @Test func CC06_202_allTypedPathsCompleteJSONAndExactSelectedProofs()throws {
        for c in try CC06.fixture()["cases"] as! [[String:Any]] {
            let build=try CC06.engine(CC06.root()),stage=CC04Stage(),(_,directory)=try CC06.make(c,engine:build,stage:stage)
            let sourceIDs=Set(((c["source"] as! [String:Any])["objects"] as! [[String:Any]]).map{$0["id"] as! String})
            for (i,q) in (c["queries"] as! [[String:Any]]).enumerated() {
                let root=try CC06.root(),engine=try CC06.engine(root);stage.fetched=[]
                let outcome=q["outcome"] as! String,path=CC06.path(q)
                let pathWorkspace=try root.reserve(.retainedBytes,amount:1048576);defer{pathWorkspace.release()}
                var lookedUp:[[String:Any]]=[]
                engine._lookupProbe={key,row in
                    let expected=(q["directoryKeys"] as! [[String:Any]])[lookedUp.count]
                    try CC05.assertKey(key,expected["key"] as! [String:Any],root:root)
                    if expected["mustExist"] as! Bool {#expect(row != nil)}
                    lookedUp.append(try CC05.keyRecord(key,root:root))
                }
                defer{#expect(lookedUp.count == (q["directoryKeys"] as! [Any]).count)}
                if outcome != "present" && outcome != "missing" {
                    let f=try CC03.failure(ContentFailureCode(rawValue:outcome)!){_ = try engine.prepare(directory,path:path,source:stage)}
                    #expect(f == root.snapshot().primary);try CC06.emit("CC06_QUERY_\(c["id"]!)_\(i)",["outcome":f.code.rawValue,"directoryKeys":lookedUp,"snapshot":CC03.snapshot(root)]);continue
                }
                let result=try engine.prepare(directory,path:path,source:stage)
                if outcome == "missing"{#expect(result == nil);#expect(Set(stage.fetched).intersection(sourceIDs).isEmpty);try CC06.emit("CC06_QUERY_\(c["id"]!)_\(i)",["outcome":"missing","directoryKeys":lookedUp,"allFetched":stage.fetched]);continue}
                let value=try #require(result),range=q["sourceRange"] as! [String:Any]
                #expect(value.node == UInt64(q["nodeID"] as! Int));#expect(value.visited == (q["visitedNodeIDs"] as! [Int]).map{UInt64($0)})
                #expect(value.offset == UInt64(range["offset"] as! Int) && value.length == UInt64(range["length"] as! Int))
                let fetched=Set(stage.fetched).intersection(sourceIDs);#expect(fetched == Set(q["sourceProofIDs"] as! [String]))
                let wire=try engine.value.encode(value.json)
                #expect(wire.blob.id.description == "sha256:"+(q["preparedWireSHA256"] as! String));#expect(wire.wire.bytes.count == q["preparedWireLength"] as! Int)
                if let hex=q["preparedWireHex"] as? String{#expect(CC03.hex(wire.wire.bytes) == hex)}
                try CC06.emit("CC06_QUERY_\(c["id"]!)_\(i)",["outcome":"present","directoryKeys":lookedUp,"node":value.node,"visited":value.visited,"offset":value.offset,"length":value.length,"sourceProof":fetched.sorted(),"preparedBlob":wire.blob.id.description,"preparedLength":wire.wire.bytes.count,"allFetched":stage.fetched,"snapshot":CC03.snapshot(root)])
            }
        }
    }
}
