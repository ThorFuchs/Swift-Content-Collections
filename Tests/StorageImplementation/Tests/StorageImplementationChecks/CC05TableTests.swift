import Testing
import Foundation
import JSON
@testable import ContentCollectionsCore
@testable import ContentCollectionsStorage

enum CC05 {
    static func fixture(_ name:String)throws->[String:Any] {try CC03.fixture("CC05-"+name)}
    static func emit(_ id:String,_ fields:[String:Any]=[:])throws {
        var row=fields;row["assertion"]=id
        print("CC05 "+String(decoding:try JSONSerialization.data(withJSONObject:row,options:[.sortedKeys]),as:UTF8.self))
    }
    static func input(_ row:[String:Any])->[([UInt8],UInt64)] {
        let input=row["input"] as! [String:Any]
        if let rows=input["rows"] as? [[String:Any]] {return rows.map{(Array(($0["keyUTF8"] as! String).utf8),UInt64($0["ordinal"] as! String)!)} }
        if let keys=input["keyHex"] as? [String] {return keys.map{(CC03.bytes($0),UInt64(input["ordinal"] as! String)!)} }
        return (input["keyLengths"] as! [Int]).enumerated().map { i,n in
            let key=(0..<8).reversed().map{UInt8(truncatingIfNeeded:UInt64(i)>>($0*8))}+Array(repeating:UInt8(120),count:n-8)
            return(key,UInt64(input["ordinal"] as! String)!)
        }
    }
    static func make(_ row:[String:Any],owner:_SCCTOwner,stage:CC04Stage,split:Int=1)throws->_SCCTLayout {
        // Bounded fixture workspace is admitted before generating its small key
        // corpus. Production writer receives one row and never collects it.
        let keyLease=try owner.budget.reserve(.retainedBytes,amount:2097152)
        defer{keyLease.release()}
        let rows=input(row)
        #expect(rows.count <= 64 && rows.reduce(0){$0+$1.0.count} <= 524288)
        let builder:_SCCTBuilder
        if row["profile"] as! String == _SCCIdentityCodec.profile {builder=try .init(owner:owner,total:UInt64(rows.count),stage:stage)}
        else {builder=try .init(_testPhysical:owner,total:UInt64(rows.count),stage:stage)}
        let codec=try _SCCIdentityCodec(owner:owner)
        for (i,input) in rows.enumerated() {
            if i%split == 0 {try builder.checkpoint()}
            let payload=try codec.stage(input.1,into:stage)
            try builder.append(key:input.0,payload:payload)
        }
        let layout=try builder.finish()
        #expect(builder._peakGroups <= 2*(Int(owner.limits.depth)+1))
        try emit("CC05_FRONTIER_\(row["id"]!)_\(split)",["peakGroups":builder._peakGroups,"rebalances":Dictionary(uniqueKeysWithValues:builder._rebalances.map{(String($0.key),$0.value)}),"rows":rows.count])
        return layout
    }
    static func pageIDs(_ stage:CC04Stage)->Set<String> {
        Set(stage.objects.values.filter{Array($0.bytes.prefix(4)) == [83,67,67,80]}.map{$0.id.description})
    }
    static func keyRecord(_ key:[UInt8],root:_ContentBudgetLedger)throws->[String:Any] {
        var row:[String:Any]=["length":key.count,"sha256":String(try CC04.raw(key,root:root).dropFirst(7))]
        if key.count <= 128 {row["hex"]=CC03.hex(key)};return row
    }
    static func assertKey(_ actual:[UInt8],_ expected:[String:Any],root:_ContentBudgetLedger)throws {
        #expect(actual.count == expected["length"] as! Int)
        #expect(try CC04.raw(actual,root:root) == "sha256:"+(expected["sha256"] as! String))
        if let hex=expected["hex"] as? String {#expect(CC03.hex(actual) == hex)}
    }
}
@Suite(.serialized) struct CC05TableTests {
    @Test func CC05_101_identityExactWireActualUInt64AndTypedNegatives()throws {
        for row in try CC05.fixture("identity-row-v1.json")["positive"] as! [[String:Any]] {
            let root=try CC04.root(),owner=try _SCCTOwner(budget:root),codec=try _SCCIdentityCodec(owner:owner),stage=CC04Stage()
            var native:[String:UInt64]=[:],numericAdmission:[String:Any]=[:],spentBefore:UInt64=0
            codec.valueCodec._probe={[weak codec] event in if event == .jsonAdmitted(.ordinalInteger){
                guard let codec else{return}
                native=Dictionary(uniqueKeysWithValues:JSONResourceMetric.allCases.map{($0.rawValue,codec.valueCodec._lastNativeLimits![$0])})
                numericAdmission=CC03.snapshot(root);spentBefore=root.snapshot().spent[.workUnits,default:0]
            }}
            let n=UInt64(row["ordinal"] as! String)!, encoded=try codec.encode(n),decoded=try codec.decode(encoded.wire.bytes)
            #expect(native.count == 49 && native["workUnits"] == 65536 && native["numericWorkUnits"] == 4096)
            #expect(root.snapshot().spent[.workUnits,default:0] == spentBefore+65536)
            #expect(root.snapshot().pending[.workUnits,default:0] == 0)
            try CC05.emit("CC05_INTEGER_OPTIONS_\(n)",["nativeLimits":native,"admitted":numericAdmission,"after":CC03.snapshot(root)])
            #expect(decoded.ordinal == n);#expect(CC03.hex(encoded.wire.bytes) == row["wireHex"] as! String)
            #expect(encoded.blob.id.description == "sha256:"+(row["rawSHA256"] as! String))
            let payload=try codec.stage(n,into:stage)
            #expect(payload.layout.anchor.root.description == row["SCCKRoot"] as! String)
            try CC05.emit("CC05_IDENTITY_\(n)",["wireHex":CC03.hex(encoded.wire.bytes),"blob":encoded.blob.id.description,"root":payload.layout.anchor.root.description,"decoded":String(decoded.ordinal),"snapshot":CC03.snapshot(root)])
        }
        for row in try CC05.fixture("identity-row-v1.json")["negative"] as! [[String:Any]] {
            let source=try CC04.root(), value=try _SCCVCodec(budget:source).encode(CC03.parsed(row["inputJSON"] as! String))
            let root=try CC04.root(),owner=try _SCCTOwner(budget:root),codec=try _SCCIdentityCodec(owner:owner)
            let f=try CC03.failure(.artifactEncodingInvalid){_ = try codec.decode(value.wire.bytes)}
            #expect(f == root.snapshot().primary);#expect(root.snapshot().pending[.workUnits,default:0] == 0)
            try CC05.emit("CC05_IDENTITY_NEG_\(row["id"]!)",["code":f.code.rawValue,"snapshot":CC03.snapshot(root)])
        }
    }
    @Test func CC05_102_historicalStrictFramesDescriptorsAndHostilePrefixes()throws {
        var prefixes=0
        for name in ["T-empty","T-one","T-descriptor","T-row"] {
            let path=URL(fileURLWithPath:#filePath).deletingLastPathComponent().appendingPathComponent("Fixtures/CC05-"+name+".bin")
            let bytes=Array(try Data(contentsOf:path)),root=try CC04.root(),owner=try _SCCTOwner(budget:root),codec=_SCCPCodec(owner:owner)
            if name == "T-descriptor" {
                let d=try codec.parseDescriptor(bytes);#expect(d.profile == "scc.identity.v1");#expect(d.rows == 1)
            } else if name == "T-row" {
                let node=try owner.physical.parse(bytes)
                let decoded=try _SCCIdentityCodec(owner:owner).decode(Array(bytes[node.payload]));#expect(decoded.ordinal == 1)
            } else {_ = try codec.parse(bytes)}
            try CC05.emit("CC05_HISTORICAL_"+name,["frameHex":CC03.hex(bytes),"raw":try CC04.raw(bytes,root:root)])
            if name != "T-row" {
                for n in 0..<bytes.count {
                    let r=try CC04.root(),o=try _SCCTOwner(budget:r),c=_SCCPCodec(owner:o)
                    _ = try CC03.failure(.physicalObjectInvalid){if name == "T-descriptor"{_ = try c.parseDescriptor(Array(bytes.prefix(n)))}else{_ = try c.parse(Array(bytes.prefix(n)))}}
                    prefixes += 1
                }
                try CC05.emit("CC05_PREFIX_"+name,["prefixes":bytes.count,"code":"physicalObjectInvalid"])
            }
        }
        #expect(prefixes == 182)
        for row in try CC05.fixture("table-faults-v1.json")["literalFrames"] as! [[String:Any]] {
            let root=try CC04.root(),owner=try _SCCTOwner(budget:root),codec=_SCCPCodec(owner:owner)
            _ = try CC03.failure(.physicalObjectInvalid){_ = try codec.parse(CC03.bytes(row["frameHex"] as! String))}
            try CC05.emit("CC05_LITERAL_\(row["id"]!)",["code":"physicalObjectInvalid","rehashedExpectedID":row["rehashedPageID"]!,"snapshot":CC03.snapshot(root)])
        }
    }
    @Test func CC05_103_allTenCanonicalTablesTwoProducerSplitsAndProofs()throws {
        for row in try CC05.fixture("table-vectors-v1.json")["cases"] as! [[String:Any]] {
            for split in [1,3] {
                let root=try CC04.root(),owner=try _SCCTOwner(budget:root),codec=_SCCPCodec(owner:owner),stage=CC04Stage()
                let sourceWorkspace=try root.reserve(.retainedBytes,amount:2097152)
                defer{sourceWorkspace.release()}
                var layout:_SCCTLayout?=try CC05.make(row,owner:owner,stage:stage,split:split)
                let input=CC05.input(row),d=layout!.descriptor
                #expect(d.height == row["height"] as! Int);#expect(d.rows == UInt64(row["totalRows"] as! Int))
                #expect(CC03.hex(layout!.bytes) == row["descriptorHex"] as! String)
                #expect(layout!.payload.anchor.blob.description == "sha256:"+(row["descriptorRawSHA256"] as! String))
                #expect(layout!.payload.anchor.root.description == row["descriptorSCCKRoot"] as! String)
                let levels=row["levels"] as! [[[String:Any]]],ids=CC05.pageIDs(stage)
                #expect(ids.count == levels.reduce(0){$0+$1.count})
                var transcript:[[String:Any]]=[]
                for expected in levels.flatMap({$0}) {
                    let id=try CC04.id(expected["id"] as! String),object=stage.objects[id]!,page=try codec.parse(object.bytes)
                    #expect(page.level == expected["level"] as! Int);#expect(page.total == UInt64(expected["rowCount"] as! Int))
                    #expect(object.bytes.count == expected["frameLength"] as! Int);#expect(try codec.pageID(object.bytes) == id)
                    let raw=try CC04.raw(object.bytes,root:root);#expect(raw == "sha256:"+(expected["rawFrameSHA256"] as! String))
                    #expect(page.children.map{$0.id.description} == expected["childIDs"] as! [String])
                    if let hex=expected["frameHex"] as? String{#expect(CC03.hex(object.bytes) == hex)}
                    var facts:[String:Any]=["id":id.description,"raw":raw,"frameBytes":object.bytes.count,"level":page.level,"rows":page.total,"children":page.children.map{$0.id.description}]
                    if let first=page.first,let last=page.last {
                        try CC05.assertKey(first,expected["firstKey"] as! [String:Any],root:root);try CC05.assertKey(last,expected["lastKey"] as! [String:Any],root:root)
                        facts["first"]=try CC05.keyRecord(first,root:root);facts["last"]=try CC05.keyRecord(last,root:root)
                    }
                    transcript.append(facts)
                }
                try CC05.emit("CC05_TABLE_\(row["id"]!)_\(split)",["root":d.root.description,"height":d.height,"rows":d.rows,"descriptorHex":CC03.hex(layout!.bytes),"descriptorBlob":layout!.payload.anchor.blob.description,"descriptorSCCK":layout!.payload.anchor.root.description,"pages":transcript,"snapshot":CC03.snapshot(root)])
                let reader=_SCCTReader(owner:owner,layout:layout!,source:stage),test=d.profile != _SCCIdentityCodec.profile
                var queries:[[UInt8]]=[[],[255]]
                if !input.isEmpty {queries += [input[0].0,input[input.count/2].0,input.last!.0,input[0].0+[0]]}
                var unique:[[UInt8]]=[];for q in queries where !unique.contains(q){unique.append(q)}
                let expectedQueries=row["pointQueries"] as! [[String:Any]];#expect(unique.count == expectedQueries.count)
                for (i,query) in unique.enumerated() {
                    stage.fetched=[]
                    let result=try test ? reader._testPoint(query) : reader.point(query),expected=expectedQueries[i]
                    try CC05.assertKey(query,expected["query"] as! [String:Any],root:root)
                    #expect(!result.rows.isEmpty == expected["found"] as! Bool)
                    if let ordinal=expected["ordinal"] as? String{#expect(String(result.rows[0].ordinal!) == ordinal)}
                    let path=stage.fetched.filter{ids.contains($0)};#expect(path == expected["pagePath"] as! [String])
                    try CC05.emit("CC05_POINT_\(row["id"]!)_\(split)_\(i)",["found":!result.rows.isEmpty,"pagePath":path,"allFetched":stage.fetched,"ordinal":result.rows.first.map{String($0.ordinal!)} as Any? ?? NSNull()])
                }
                let range=row["range"] as! [String:Any]
                let lower=input.isEmpty ? [] : input[input.count/3].0,upper=input.isEmpty ? [255] : input[2*input.count/3].0
                try CC05.assertKey(lower,range["lowerInclusive"] as! [String:Any],root:root);try CC05.assertKey(upper,range["upperExclusive"] as! [String:Any],root:root)
                stage.fetched=[]
                let result=try test ? reader._testRange(lower:lower,upper:upper,rows:1024,bytes:4194304) : reader.range(lower:lower,upper:upper,rows:1024,bytes:4194304)
                #expect(result.complete && result.next == nil)
                let keys=range["expectedKeyRecords"] as! [[String:Any]];#expect(result.rows.count == keys.count)
                for (actual,expected) in zip(result.rows,keys){try CC05.assertKey(actual.reference.key,expected,root:root)}
                let proof=Set(stage.fetched.filter{ids.contains($0)});#expect(proof == Set(range["boundaryAndRowPathUnion"] as! [String]))
                try CC05.emit("CC05_RANGE_\(row["id"]!)_\(split)",["rows":result.rows.count,"complete":result.complete,"pageProof":proof.sorted(),"allFetched":stage.fetched])
                if split == 3 {
                    stage.fetched=[];let audit=try test ? reader._testAudit() : reader.audit()
                    #expect(audit.complete && audit.rows == d.rows)
                    #expect(Set(stage.fetched.filter{ids.contains($0)}) == Set(row["completeAuditPageIDs"] as! [String]))
                    try CC05.emit("CC05_AUDIT_\(row["id"]!)",["rows":audit.rows,"complete":audit.complete,"pageProof":Set(stage.fetched.filter{ids.contains($0)}).sorted(),"allFetched":stage.fetched,"snapshot":CC03.snapshot(root)])
                }
                #expect(stage.finishes == 1 && stage.aborts == 0)
                withExtendedLifetime(result){};layout=nil;stage.objects=[:]
            }
        }
    }
}
