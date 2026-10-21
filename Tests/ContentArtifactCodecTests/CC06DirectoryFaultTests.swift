import Testing
import Foundation
import Synchronization
import Dispatch
import JSON
@testable import ContentCollectionsCore
@testable import ContentCollectionsStorage

extension CC06 {
    static func named(_ id:String)throws->[String:Any]{try fixture()["cases"].flatMap{$0 as? [[String:Any]]}!.first{$0["id"] as? String == id}!}
    /// Hostile unqualified transport, not a production layout/directory factory.
    static func table(_ rows:[([UInt8],[UInt8])],stage:CC04Stage,owner:_SCCTOwner,noncanonical:Bool=false,profile:String=_SCCDirectoryCodec.profile)throws->_SCCKAnchor {
        let lease=try owner.budget.reserve(.retainedBytes,amount:4194304);defer{lease.release()}
        var refs:[_SCCPRow]=[]
        for (key,bytes) in rows.sorted(by:{$0.0.lexicographicallyPrecedes($1.0)}) {
            let b=try _SCCKBuilder(owner:owner.physical,total:UInt64(bytes.count),stage:_SCCTStageWindow(stage,owner:owner));try b.append(bytes[...]);let a=try b.finish().anchor
            refs.append(.init(key:key,blob:a.blob,root:a.root,length:a.total))
        }
        let codec=_SCCPCodec(owner:owner)
        func page(_ rows:[_SCCPRow])throws->_SCCPChild {
            let bytes=try codec.frame(0,rows:rows),id=try codec.pageID(bytes)
            try stage.put(CC04.object(bytes,owner:owner.physical,id:id))
            return .init(first:rows.first!.key,last:rows.last!.key,rows:UInt64(rows.count),id:id)
        }
        var height=0,id:_SCCKID
        if noncanonical {
            let children=[try page(Array(refs.prefix(1))),try page(Array(refs.dropFirst()))]
            let bytes=try codec.frame(1,children:children);id=try codec.pageID(bytes);try stage.put(CC04.object(bytes,owner:owner.physical,id:id));height=1
        } else {id=try page(refs).id}
        let bytes=try codec.descriptor(.init(profile:profile,height:height,rows:UInt64(refs.count),root:id))
        let b=try _SCCKBuilder(owner:owner.physical,total:UInt64(bytes.count),stage:_SCCTStageWindow(stage,owner:owner));try b.append(bytes[...]);return try b.finish().anchor
    }
    static func row(_ json:String,owner:_SCCTOwner)throws->[UInt8]{try _SCCVCodec(budget:owner.budget).encode(CC03.parsed(json)).wire.bytes}
    static func corpus(_ root:_ContentBudgetLedger,stage:CC04Stage)throws->(_SCCValueDirectory,[([UInt8],[UInt8])]) {
        let engine=try self.engine(root);var rows:[([UInt8],[UInt8])]=[]
        engine._rowProbe={k,_,p in rows.append((k,p.wire.wire.bytes))}
        let (_,binding)=try make(named("object-original-order"),engine:engine,stage:stage);return(binding,rows)
    }
}
@Suite(.serialized) struct CC06DirectoryFaultTests {
    @Test func CC06_203_closedMalformedRowsAndNumericKeyRoutes()throws {
        let base="{\"childCount\":0,\"kind\":0,\"length\":1,\"offset\":6,\"parentNode\":null}"
        let bad:[(String,String,[UInt8])]=[
            ("unknown-kind",base.replacingOccurrences(of:"\"kind\":0",with:"\"kind\":7"),[0]+Array(repeating:0,count:8)),
            ("missing-field",base.replacingOccurrences(of:"\"childCount\":0,",with:""),[0]+Array(repeating:0,count:8)),
            ("extra-field",base.replacingOccurrences(of:"{",with:"{\"a\":0,"),[0]+Array(repeating:0,count:8)),
            ("reordered-fields","{\"kind\":0,\"childCount\":0,\"length\":1,\"offset\":6,\"parentNode\":null}",[0]+Array(repeating:0,count:8)),
            ("fractional-u64",base.replacingOccurrences(of:"\"offset\":6",with:"\"offset\":1.5"),[0]+Array(repeating:0,count:8)),
            ("negative-u64",base.replacingOccurrences(of:"\"offset\":6",with:"\"offset\":-1"),[0]+Array(repeating:0,count:8)),
            ("overflow-u64",base.replacingOccurrences(of:"\"offset\":6",with:"\"offset\":18446744073709551616"),[0]+Array(repeating:0,count:8)),
            ("array-member-ordinal","{\"childNode\":1,\"memberOrdinal\":0}",[1]+Array(repeating:0,count:8)+[1]+Array(repeating:0,count:8)),
            ("object-null-ordinal","{\"childNode\":1,\"memberOrdinal\":null}",[1]+Array(repeating:0,count:9)),
            ("wrong-key-width",base,[0]+Array(repeating:0,count:7)),
            ("header-long-width",base,[0]+Array(repeating:0,count:9)),
            ("array-short-width","{\"childNode\":1,\"memberOrdinal\":null}",[1]+Array(repeating:0,count:8)+[1]+Array(repeating:0,count:7)),
            ("array-long-width","{\"childNode\":1,\"memberOrdinal\":null}",[1]+Array(repeating:0,count:8)+[1]+Array(repeating:0,count:9)),
            ("member-short-width","{\"childNode\":1,\"key\":\"x\"}",[2]+Array(repeating:0,count:15)),
            ("member-long-width","{\"childNode\":1,\"key\":\"x\"}",[2]+Array(repeating:0,count:17)),
            ("unknown-key-tag",base,[3]+Array(repeating:0,count:8))]
        for (id,json,key) in bad {
            let source=try CC06.root(),wire=try CC06.row(json,owner:.init(budget:source)),root=try CC06.root(),owner=try _SCCTOwner(budget:root),codec=try _SCCDirectoryCodec(owner:owner)
            let f=try CC03.failure(.artifactEncodingInvalid){_ = try codec.decode(wire,key:key)}
            #expect(f == root.snapshot().primary);#expect(root.snapshot().pending[.workUnits,default:0] == 0)
            try CC06.emit("CC06_ROW_FAULT_"+id,["code":f.code.rawValue,"snapshot":CC03.snapshot(root)])
        }
        // Directory property admission deliberately exceeds the logical-ID cap.
        let root=try CC06.root([.logicalIdentifierUTF8Bytes:0]),codec=try _SCCDirectoryCodec(owner:.init(budget:root))
        #expect(try codec.property("e\u{301}") != codec.property("é"));#expect(try codec.property("").string.isEmpty);#expect(try codec.property("x\0y").string.utf8.count == 3)
        try CC06.emit("CC06_ACTUAL_KEY_PROFILE",["logicalIDCap":0,"exactKeys":4,"snapshot":CC03.snapshot(root)])
    }
    @Test func CC06_204_rehashedContradictionsMissingExtraForeignRootsAndCanonicalAudit()throws {
        let source=try CC06.root(),stage=CC04Stage(),(binding,original)=try CC06.corpus(source,stage:stage)
        let header=original[0].1
        func changed(_ bytes:[UInt8],field:String,value:JSON,owner:_SCCTOwner)throws->[UInt8] {
            let codec=try _SCCVCodec(budget:owner.budget),decoded=try codec.decode(bytes)
            guard case .object(let o)=decoded.value else {throw owner.fail(.artifactEncodingInvalid)}
            let obj=try codec.json(.objectBuild){limits in try JSONObject.build(limits:limits){a in for m in o{try a.append(m.key.string,value:m.key == JSONKey(field) ? value:m.value)}}}
            return try codec.encode(.object(obj)).wire.bytes
        }
        let variants:[(String,String,UInt64,ContentFailureCode)]=[("root-offset","offset",7,.physicalIndexMismatch),("extent-overflow","offset",.max,.physicalIndexMismatch),("parent-cycle","parentNode",0,.physicalIndexMismatch),("wrong-kind-tag","kind",5,.physicalIndexMismatch),("wrong-child-count","childCount",999,.physicalIndexMismatch)]
        for (name,field,n,code) in variants {
            let construction=try _SCCTOwner(budget:CC06.root()),bytes=try changed(header,field:field,value:.number(JSONNumber(integer:n)),owner:construction)
            var rows=original;rows[0].1=bytes;let table=try CC06.table(rows,stage:stage,owner:construction)
            let root=try CC06.root(),engine=try CC06.engine(root)
            let f=try CC03.failure(code){_ = try engine.validate(root:binding.root,tablePayload:table,source:stage)}
            try CC06.emit("CC06_CORRESPONDENCE_"+name,["code":f.code.rawValue,"rehashed":true,"snapshot":CC03.snapshot(root)])
        }
        // Swap original member association with another valid child ordinal.
        let owner=try _SCCTOwner(budget:CC06.root()),memberIndex=original.firstIndex{$0.0[0]==2}!
        var wrong=original;wrong[memberIndex].1=try changed(wrong[memberIndex].1,field:"childNode",value:.number(JSONNumber(integer:UInt64(2))),owner:owner)
        for (name,rows,code,noncanonical) in [("wrong-member-order",wrong,ContentFailureCode.physicalIndexMismatch,false),("missing-required-row",Array(original.dropFirst()),.artifactIntegrityFailure,false),("extra-row",original+[(try _SCCDirectoryKey.header(999).bytes(owner),header)],.physicalIndexMismatch,false),("noncanonical-table",original,.physicalObjectInvalid,true)] {
            let table=try CC06.table(rows,stage:stage,owner:owner,noncanonical:noncanonical),root=try CC06.root(),engine=try CC06.engine(root)
            let f=try CC03.failure(code){_ = try engine.validate(root:binding.root,tablePayload:table,source:stage)}
            try CC06.emit("CC06_CORRESPONDENCE_"+name,["code":f.code.rawValue,"rehashed":true,"snapshot":CC03.snapshot(root)])
        }
        let foreignStage=stage,foreignEngine=try CC06.engine(CC06.root()),foreign=try foreignEngine.root(.boolean(false),stage:foreignStage)
        let scalarEngine=try CC06.engine(CC06.root()),scalarStage=CC04Stage(),scalar=try scalarEngine.root(.null,stage:scalarStage),scalarDirectory=try scalarEngine.build(scalar,stage:scalarStage)
        for object in scalarStage.objects.values {try stage.put(object)}
        let r=try CC06.root(),v=try CC06.engine(r)
        _ = try CC03.failure(.physicalIndexMismatch){_ = try v.validate(root:foreign.layout.anchor,tablePayload:scalarDirectory.tablePayload,source:stage)}
        let profileTable=try CC06.table(original,stage:stage,owner:owner,profile:"scc.value-directory.v2"),u=try CC06.engine(CC06.root())
        _ = try CC03.failure(.unsupportedRequiredProfile){_ = try u.validate(root:binding.root,tablePayload:profileTable,source:stage)}
        try CC06.emit("CC06_FOREIGN_ROOT_AND_UNKNOWN_PROFILE",["foreignRoot":"physicalIndexMismatch","unknownProfile":"unsupportedRequiredProfile"])
    }
    @Test func CC06_205_selectedProofOffPathCorruptionAndRequiredClosure()throws {
        let build=try CC06.engine(CC06.root()),stage=CC04Stage(),(_,binding)=try CC06.make(CC06.named("cross-source-leaf"),engine:build,stage:stage)
        let path:[ContentPathSegment]=[.property(JSONKey("target")),.property(JSONKey("small"))]
        let first=stage.objects.values.first{Array($0.bytes.prefix(7)) == [83,67,67,75,0,1,0] && Array($0.bytes[7..<15]) == Array(repeating:0,count:8) && $0.bytes.count>65000}!
        var bad=first.bytes;bad[23] ^= 1
        stage.objects[first.id]=try CC04.object(bad,owner:build.table.physical,id:first.id)
        let r=try CC06.root(),read=try CC06.engine(r);stage.fetched=[]
        let selectedResult=try read.prepare(binding,path:path,source:stage),selected=try #require(selectedResult);#expect(!stage.fetched.contains(first.id.description));#expect(selected.node == 4)
        let full=try CC06.engine(CC06.root());_ = try CC03.failure(.artifactIntegrityFailure){_ = try full.validate(root:binding.root,tablePayload:binding.tablePayload,source:stage)}
        stage.objects[first.id]=first
        let original=try CC06.engine(CC06.root());stage.fetched=[];_ = try original.prepare(binding,path:path,source:stage)
        let selectedIDs=stage.fetched,rootID=binding.root.root
        let sourceIDs=Set(((try CC06.named("cross-source-leaf")["source"] as! [String:Any])["objects"] as! [[String:Any]]).map{$0["id"] as! String})
        let rowID=try CC04.id(selectedIDs.first{!sourceIDs.contains($0) && $0 != binding.tablePayload.root.description && $0 != binding.table.root.description}!)
        let saved=stage.objects.removeValue(forKey:rowID)!
        let missing=try CC06.engine(CC06.root());_ = try CC03.failure(.artifactIntegrityFailure){_ = try missing.prepare(binding,path:path,source:stage)}
        stage.objects[rowID]=saved;let savedRoot=stage.objects.removeValue(forKey:rootID)!
        let absentSource=try CC06.engine(CC06.root());_ = try CC03.failure(.artifactIntegrityFailure){_ = try absentSource.prepare(binding,path:path,source:stage)}
        stage.objects[rootID]=savedRoot
        try CC06.emit("CC06_OFF_PATH_AND_REQUIRED_CLOSURE",["selectedProof":selectedIDs,"unrelatedCorruptLeaf":first.id.description,"selectedNode":selected.node,"fullFailure":"artifactIntegrityFailure","requiredRowFailure":"artifactIntegrityFailure","requiredSourceFailure":"artifactIntegrityFailure"])
    }
    @Test func CC06_206_profileStageAndKeyMismatchesNeverIssueLayout()throws {
        for mode in 0..<4 {
            let r=try CC06.root(),o=try _SCCTOwner(budget:r),a=CC04Stage(),b=CC04Stage(),key=try _SCCDirectoryKey.header(0).bytes(o)
            let d=try _SCCDirectoryCodec(owner:o).stage(.header(children:0,kind:0,length:1,offset:6,parent:nil),key:key,into:a)
            let i=try _SCCIdentityCodec(owner:o).stage(0,into:a)
            let writer=try mode==0 ? _SCCTBuilder(owner:o,total:1,stage:a):_SCCTBuilder(directory:o,total:1,stage:mode==2 ? b:a)
            let f=try CC03.failure(.artifactIntegrityFailure){
                if mode==1 {try writer.append(key:key,payload:i)}else{try writer.append(key:mode==3 ? key+[0]:key,payload:d)}
                _ = try writer.finish()
            }
            #expect(f == r.snapshot().primary);#expect(a.finishes==0 && b.finishes==0)
            try CC06.emit("CC06_PROFILE_STAGE_\(mode)",["code":f.code.rawValue,"snapshot":CC03.snapshot(r)])
        }
    }
}

@Suite(.serialized) struct CC06DirectoryOwnerTests {
    @Test func CC06_207_residentScheduleDefaultUnchangedClampsAndFullDebit()throws {
        let fixture=try CC06.named("cross-source-leaf"),inputOwner=try CC06.engine(CC06.root()),workspace=try inputOwner.table.budget.reserve(.retainedBytes,amount:4194304)
        defer{workspace.release()}
        let input=try CC06.json((fixture["source"] as! [String:Any])["AST"] as! [String:Any],engine:inputOwner)
        for resident in [false,true] {
            let root=try CC06.root(),codec=try _SCCVCodec(budget:root,callPolicy:resident ? .residentRoot:.standard)
            var options:[String:UInt64]=[:],admitted:[String:Any]=[:]
            codec._probe={[weak codec] e in if e == .jsonAdmitted(.admission) {options=Dictionary(uniqueKeysWithValues:JSONResourceMetric.allCases.map{($0.rawValue,codec!._lastNativeLimits![$0])});admitted=CC03.snapshot(root)}}
            if resident {_ = try codec.encode(input)}else{_ = try CC03.failure(.limitExceeded){_ = try codec.encode(input)}}
            #expect(options.count==49 && options["numericWorkUnits"]==4096 && options["workUnits"] == (resident ? 1048576:65536))
            #expect(root.snapshot().pending[.workUnits,default:0]==0)
            try CC06.emit(resident ? "CC06_D06_RESIDENT":"CC06_D06_DEFAULT",["options":options,"admitted":admitted,"after":CC03.snapshot(root)])
        }
        for (limit,success) in [(UInt64(500000),true),(65536,false)] {
            let root=try CC06.root([.workUnits:limit]),codec=try _SCCVCodec(budget:root,callPolicy:.residentRoot)
            var observed:UInt64=0
            codec._probe={[weak codec] e in if e == .jsonAdmitted(.admission){observed=codec!._lastNativeLimits![.workUnits]}}
            if success {_ = try codec.admit(.null)}else{let f=try CC03.failure(.limitExceeded){_ = try codec.admit(input)};#expect(f.resource?.domain == .json(.core))}
            #expect(observed==limit);#expect(root.snapshot().spent[.workUnits]==limit && root.snapshot().pending[.workUnits,default:0]==0)
            try CC06.emit("CC06_D06_CLAMP_\(limit)",["accepted":success,"effectiveWork":observed,"snapshot":CC03.snapshot(root)])
        }
        // Object-build route is separately selected; numeric routes retain65,536.
        let r=try CC06.root(),c=try _SCCVCodec(budget:r,callPolicy:.residentRoot);var calls:[String:UInt64]=[:],nativeOptions:[String:[String:UInt64]]=[:],admissions:[[String:Any]]=[]
        c._probe={[weak c] e in if case .jsonAdmitted(let call)=e {calls[call.rawValue]=c!._lastNativeLimits![.workUnits];nativeOptions[call.rawValue]=Dictionary(uniqueKeysWithValues:JSONResourceMetric.allCases.map{($0.rawValue,c!._lastNativeLimits![$0])});admissions.append(["call":call.rawValue,"snapshot":CC03.snapshot(r)])}}
        let wire=try inputOwner.value.encode(input);_ = try c.decode(wire.wire.bytes)
        #expect(calls["objectBuild"]==1048576 && calls["admission"]==1048576 && calls["numberParse"]==65536 && calls["numberRender"]==65536)
        try CC06.emit("CC06_D06_CALL_ROUTES",["policy":c.callPolicy.rawValue,"workCeilings":calls,"nativeOptions":nativeOptions,"admissions":admissions,"snapshot":CC03.snapshot(r)])
    }
    @Test func CC06_208_actualTaskCancellationInsideResidentCallFullDebit()async throws {
        let result=await Task{()throws->Bool in
            let root=try CC06.root(),c=try _SCCVCodec(budget:root,callPolicy:.residentRoot);var reached=false
            c._probe={if $0 == .jsonEntered(.admission){reached=true;withUnsafeCurrentTask{$0?.cancel()}}}
            let f=try CC03.failure(.cancelled){_ = try c.encode(.null)}
            #expect(reached && root.snapshot().spent[.workUnits]==1048576 && root.snapshot().pending[.workUnits,default:0]==0)
            try CC06.emit("CC06_D06_TASK_FULL_DEBIT",["reached":reached,"code":f.code.rawValue,"snapshot":CC03.snapshot(root)]);return reached
        }.result
        #expect(try result.get())
    }
    @Test func CC06_209_exactCoordinateRowsKeysDepthAndSelectedReadLimits()throws {
        let source=try CC06.engine(CC06.root()),stage=CC04Stage(),wire=try source.root(.null,stage:stage).encoded.wire
        let l=source.value.limits,size=l.nodes*256+l.depth*128+65536
        for (cap,success) in [(size,true),(size-1,false)] {
            let root=try CC06.root([.retainedBytes:cap]),engine=try CC06.engine(root)
            if success {let index=try engine.value.coordinates(wire,table:engine.table);#expect(index.nodes.count==1 && root.snapshot().live[.retainedBytes]==size);withExtendedLifetime(index){}}
            else {let f=try CC03.failure(.limitExceeded){_ = try engine.value.coordinates(wire,table:engine.table)};#expect(f.resource?.metric==ContentBudgetMetric.retainedBytes.rawValue)}
            #expect(root.snapshot().live[.retainedBytes,default:0]==0)
            try CC06.emit("CC06_COORDINATE_LIVE_\(cap)",["accepted":success,"snapshot":CC03.snapshot(root)])
        }
        for (cap,success) in [(UInt64(4),true),(3,false),(0,false)] {
            let root=try CC06.root();var limits=_SCCTLimits();limits.rows=cap
            let engine=try CC06.engine(root,tableLimits:limits),stage=CC04Stage()
            let json=try CC06.json(["tag":6,"members":[["key":"x","value":["tag":0]]]],engine:engine),payload=try engine.root(json,stage:stage)
            if success{#expect(try engine.build(payload,stage:stage).rows==4)}else{let f=try CC03.failure(.limitExceeded){_ = try engine.build(payload,stage:stage)};#expect(f.resource==nil && stage.finishes==0)}
            try CC06.emit("CC06_DERIVED_ROWS_\(cap)",["accepted":success,"snapshot":CC03.snapshot(root)])
        }
        let fixture=try CC06.fixture()["negativeAdmission"] as! [[String:Any]],root=try CC06.root(),engine=try CC06.engine(root),largeStage=CC04Stage(),input=try CC06.json(fixture[0]["sourceAST"] as! [String:Any],engine:engine)
        let payload=try engine.root(input,stage:largeStage),f=try CC03.failure(.limitExceeded){_ = try engine.build(payload,stage:largeStage)}
        #expect(f.resource==nil && largeStage.finishes==0)
        try CC06.emit("CC06_COMPOSITE_ONE_OVER",["code":f.code.rawValue,"resource":NSNull(),"sourceStaged":payload.layout.anchor.blob.description,"directoryIssued":false])
        let b=try CC06.engine(CC06.root()),s=CC04Stage(),(_,binding)=try CC06.make(CC06.named("object-original-order"),engine:b,stage:s)
        for (cap,success) in [(UInt64(7),true),(6,false),(0,false)] {
            var options=_SCCDirectoryLimits();options.readBytes=cap
            let r=try CC06.root(),e=try CC06.engine(r,limits:options)
            if success{let prepared=try e.prepare(binding,path:[.property(JSONKey("z"))],source:s),value=try #require(prepared);#expect(value.json == .null)}
            else{_ = try CC03.failure(.readLimitExceeded){_ = try e.prepare(binding,path:[.property(JSONKey("z"))],source:s)}}
            try CC06.emit("CC06_SELECTED_READ_\(cap)",["accepted":success,"snapshot":CC03.snapshot(r)])
        }
        let depthRoot=try CC06.root();var vl=_SCCVLimits();vl.depth=1
        let depth=try CC06.engine(depthRoot,valueLimits:vl)
        _ = try CC03.failure(.limitExceeded){_ = try depth.root(.array([.array([])]),stage:CC04Stage())}
        var pl=_SCCDirectoryLimits();pl.pathSegments=0
        let short=try CC06.engine(CC06.root(),limits:pl);_ = try CC03.failure(.limitExceeded){_ = try short.prepare(binding,path:[.property(JSONKey("z"))],source:s)}
        try CC06.emit("CC06_DEPTH_AND_PATH_LIMITS",["refused":true,"snapshot":CC03.snapshot(depthRoot)])
    }
    @Test func CC06_210_cancellationReentryCloseCallbacksAndRetainedResult()throws {
        let build=try CC06.engine(CC06.root()),stage=CC04Stage(),(root,binding)=try CC06.make(CC06.named("object-original-order"),engine:build,stage:stage)
        for target in [_SCCDirectoryEvent.path,.source,.result] {
            let r=try CC06.root(),e=try CC06.engine(r);var reached=0
            e._probe={if $0==target {reached += 1;_ = r.observe(.cancelled,phase:.reading)}}
            _ = try CC03.failure(.cancelled){_ = try e.prepare(binding,path:[.property(JSONKey("z"))],source:stage)}
            #expect(reached==1 && r.snapshot().live[.retainedBytes,default:0]==0)
            try CC06.emit("CC06_CANCEL_PREPARE_\(target)",["reached":reached,"snapshot":CC03.snapshot(r)])
        }
        for target in [_SCCDirectoryEvent.coordinate,.emit,.result] {
            let r=try CC06.root(),e=try CC06.engine(r),s=CC04Stage(),input=try e.root(.null,stage:s);var reached=0
            e._probe={if $0==target {reached += 1;_ = r.observe(.cancelled)}}
            _ = try CC03.failure(.cancelled){_ = try e.build(input,stage:s)};#expect(reached==1)
            try CC06.emit("CC06_CANCEL_BUILD_\(target)",["reached":reached,"snapshot":CC03.snapshot(r)])
        }
        let vr=try CC06.root(),v=try CC06.engine(vr);var reached=0
        v._probe={if $0 == .validate{reached += 1;_ = vr.observe(.cancelled)}}
        _ = try CC03.failure(.cancelled){_ = try v.validate(root:binding.root,tablePayload:binding.tablePayload,source:stage)};#expect(reached==1)
        try CC06.emit("CC06_CANCEL_VALIDATOR",["reached":reached,"snapshot":CC03.snapshot(vr)])
        for reenter in [false,true] {
            let r=try CC06.root(),e=try CC06.engine(r);var callbacks=0;stage.onFetch={_ in callbacks += 1;if reenter{_ = try e.prepare(binding,path:[],source:stage)}else{e.close()}}
            _ = try CC03.failure(reenter ? .accountingFailure:.preparationClosed){_ = try e.prepare(binding,path:[],source:stage)};stage.onFetch=nil;#expect(callbacks==1)
            try CC06.emit("CC06_REENTRY_CLOSE_\(reenter)",["snapshot":CC03.snapshot(r)])
        }
        for building in [false,true] {
            let r=try CC06.root(),e=try CC06.engine(r),s=CC04Stage()
            let staged:_SCCVRoot? = building ? try e.root(.null,stage:s):nil
            var callbacks=0;s.onPut={_ in callbacks += 1;e.close()}
            _ = try CC03.failure(.preparationClosed){if let staged{_ = try e.build(staged,stage:s)}else{_ = try e.root(.null,stage:s)}}
            #expect(callbacks==1 && s.finishes==0)
            try CC06.emit("CC06_CLOSE_STAGE_\(building)",["callbacks":callbacks,"snapshot":CC03.snapshot(r)])
        }
        let retained=try CC06.root(),read=try CC06.engine(retained)
        var result:_SCCDirectoryPrepared?=try read.prepare(binding,path:[.property(JSONKey("z"))],source:stage),alias=result
        let live=retained.snapshot().live[.retainedBytes]!
        read.close();retained.close();result=nil
        #expect(alias!.json == .null && live>0 && retained.snapshot().live[.retainedBytes]==live)
        alias=nil;#expect(retained.snapshot().live[.retainedBytes,default:0]==0)
        try CC06.emit("CC06_RETAINED_RESIDENT_RESULT",["liveAfterClose":live,"final":CC03.snapshot(retained),"rootStillBound":root.layout.anchor.blob.description])
    }
    @Test func CC06_211_foreignFailureSignalRetryDeadlineAndRealNativeDetail()throws {
        let b=try CC06.engine(CC06.root()),stage=CC04Stage(),(_,binding)=try CC06.make(CC06.named("null"),engine:b,stage:stage)
        for wrapped in [false,true] {
            let foreign=try CC06.root([.retainedBytes:0]),quota=try CC03.failure(.limitExceeded){_ = try foreign.reserve(.retainedBytes,amount:1)}
            let root=try CC06.root(),e=try CC06.engine(root);stage.onFetch={_ in if wrapped{throw ContentBudgetFailure(quota)};throw quota}
            let f=try CC03.failure(.limitExceeded){_ = try e.prepare(binding,path:[],source:stage)};stage.onFetch=nil
            #expect(f==root.snapshot().primary && f.resource==quota.resource)
            let before=root.snapshot(),fetches=stage.fetched.count
            _ = try CC03.failure(.limitExceeded){_ = try e.prepare(binding,path:[],source:stage)}
            #expect(root.snapshot().spent==before.spent && root.snapshot().secondary==before.secondary && stage.fetched.count==fetches)
            try CC06.emit("CC06_FOREIGN_QUOTA_\(wrapped)",["snapshot":CC03.snapshot(root),"latched":true])
        }
        let foreign=try CC06.root(),signal=foreign.observe(.cancelled,phase:.reading,signal:.sigterm),root=try CC06.root(),e=try CC06.engine(root),s=CC04Stage()
        s.onPut={_ in throw ContentBudgetFailure(signal)}
        let f=try CC03.failure(.cancelled){_ = try e.root(.null,stage:s)}
        #expect(f.signal == .sigterm && ContentOperationDisposition().exitCode(primary:f,complete:false)==143)
        let expired=try CC06.root(start:ContinuousClock.now.advanced(by:.seconds(-301))),deadline=try CC06.engine(expired)
        let timeout=try CC03.failure(.deadlineExceeded){_ = try deadline.prepare(binding,path:[],source:stage)}
        #expect(timeout.resource?.domain == .operationTimer)
        try CC06.emit("CC06_SIGNAL_DEADLINE",["signal":f.signal!.rawValue,"exit":143,"timer":CC03.snapshot(expired)])
        let normal=try CC06.root(),codec=try _SCCDirectoryCodec(owner:.init(budget:normal)),key=try _SCCDirectoryKey.header(0).bytes(codec.owner),encoded=try codec.encode(.header(children:0,kind:0,length:1,offset:6,parent:nil),key:key)
        let narrow=try CC06.root([.numericWorkUnits:1]),native=try _SCCDirectoryCodec(owner:.init(budget:narrow))
        let nf=try CC03.failure(.limitExceeded){_ = try native.decode(encoded.wire.bytes,key:key)}
        #expect(nf.resource?.domain != nil && narrow.snapshot().pending[.workUnits,default:0]==0)
        try CC06.emit("CC06_REAL_NUMERIC_ANCESTOR",["snapshot":CC03.snapshot(narrow)])
    }
    @Test func CC06_212_concurrentCoordinateAdmissionSharedAncestor()throws {
        let source=try CC06.engine(CC06.root()),wire=try source.root(.null,stage:CC04Stage()).encoded.wire,l=source.value.limits,size=l.nodes*256+l.depth*128+65536
        let root=try CC06.root([.retainedBytes:size]),entered=DispatchSemaphore(value:0),start=DispatchSemaphore(value:0),arrived=DispatchSemaphore(value:0),release=DispatchSemaphore(value:0),group=DispatchGroup(),counts=Mutex<[String:Int]>([:])
        for _ in 0..<2 {group.enter();DispatchQueue.global().async {
            defer{group.leave()}
            do {
                let codec=try _SCCVCodec(budget:root),table=try _SCCTOwner(budget:root)
                codec._probe={if $0 == .entry {entered.signal();#expect(start.wait(timeout:.now()+10) == .success)}}
                let index=try codec.coordinates(wire,table:table)
                counts.withLock{$0["issued",default:0] += 1};arrived.signal();#expect(release.wait(timeout:.now()+10) == .success);withExtendedLifetime(index){}
            } catch {counts.withLock{$0["failed",default:0] += 1};#expect(((error as? ContentFailure) ?? (error as? ContentBudgetFailure)?.failure)?.code == .limitExceeded);arrived.signal()}
        }}
        #expect(entered.wait(timeout:.now()+10) == .success);#expect(entered.wait(timeout:.now()+10) == .success);start.signal();start.signal()
        #expect(arrived.wait(timeout:.now()+10) == .success);#expect(arrived.wait(timeout:.now()+10) == .success)
        let actual=counts.withLock{$0},snapshot=CC03.snapshot(root)
        #expect(actual["issued",default:0]<=1 && actual["failed",default:0]>=1 && actual.values.reduce(0,+)==2);#expect(root.snapshot().peaks[.retainedBytes,default:0]<=size)
        release.signal();release.signal();#expect(group.wait(timeout:.now()+10) == .success);#expect(root.snapshot().live[.retainedBytes,default:0]==0)
        try CC06.emit("CC06_CONCURRENT_COORDINATE",["outcomes":actual,"admission":snapshot,"final":CC03.snapshot(root)])
    }
}

@Suite(.serialized) struct CC06DirectoryBoundaryTests {
    @Test func CC06_213_exactTotalProofCapsSiblingOverlapAndForeignIssuer()throws {
        let b=try CC06.engine(CC06.root()),s=CC04Stage(),(payload,binding)=try CC06.make(CC06.named("null"),engine:b,stage:s)
        let baselineRoot=try CC06.root(),baseline=try CC06.engine(baselineRoot);s.fetched=[]
        var result=try baseline.prepare(binding,path:[],source:s)
        let count=UInt64(s.fetched.count),bytes=try s.fetched.reduce(UInt64(0)){partial,id in partial+UInt64(s.objects[try CC04.id(id)]!.bytes.count)},peak=baselineRoot.snapshot().peaks[.retainedBytes]!
        #expect(result?.json == .null);result=nil
        for (dimension,amount,success) in [("bytes",bytes,true),("bytes",bytes-1,false),("objects",count,true),("objects",count-1,false)] {
            var options=_SCCDirectoryLimits();if dimension=="bytes"{options.proofBytes=amount}else{options.proofObjects=amount}
            let root=try CC06.root(),e=try CC06.engine(root,limits:options)
            if success{#expect(try e.prepare(binding,path:[],source:s)?.json == .null)}else{let f=try CC03.failure(.limitExceeded){_ = try e.prepare(binding,path:[],source:s)};#expect(f.resource==nil)}
            try CC06.emit("CC06_TOTAL_PROOF_\(dimension)_\(amount)",["accepted":success,"snapshot":CC03.snapshot(root)])
        }
        let root=try CC06.root([.retainedBytes:peak]),a=try CC06.engine(root),c=try CC06.engine(root)
        var held=try a.prepare(binding,path:[],source:s);let retained=root.snapshot().live[.retainedBytes]!
        let f=try CC03.failure(.limitExceeded){_ = try c.prepare(binding,path:[],source:s)}
        #expect(f.resource?.metric == "retainedBytes" && held?.json == .null)
        held=nil;#expect(root.snapshot().live[.retainedBytes,default:0]==0)
        try CC06.emit("CC06_SIBLING_RESULT_OVERLAP",["firstPeak":peak,"firstRetained":retained,"snapshot":CC03.snapshot(root)])
        let foreign=try CC06.engine(CC06.root());_ = try CC03.failure(.artifactIntegrityFailure){_ = try foreign.build(payload,stage:s)}
        let puts=s.puts
        _ = try CC03.failure(.preparationClosed){_ = try b.build(payload,stage:s)}
        #expect(s.puts==puts)
        let observed=_SCCTReader(directoryObservation:baseline.table,descriptor:binding.table,payload:binding.tablePayload,source:s)
        #expect(try observed.observeDirectoryPoint(_SCCDirectoryKey.header(0).bytes(baseline.table)).rows.count==1)
        _ = try CC03.failure(.accountingFailure){_ = try observed.point([0])}
        try CC06.emit("CC06_OBSERVATION_NO_LAYOUT_OR_DIRECTORY_ISSUANCE",["ordinaryReaderRefused":true,"foreignIssuerRefused":true,"completeValidatorRequired":true])
    }
}
