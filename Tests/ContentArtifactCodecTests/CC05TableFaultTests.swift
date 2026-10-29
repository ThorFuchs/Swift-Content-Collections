import Testing
import Foundation
import Dispatch
import Synchronization
import JSON
@testable import ContentCollectionsCore
@testable import ContentCollectionsStorage

extension CC05 {
    static func table(_ name:String)throws->[String:Any] {let rows=try fixture("table-vectors-v1.json")["cases"] as! [[String:Any]];return rows.first{$0["id"] as! String == name}!}
    static func object(_ bytes:[UInt8],owner:_SCCTOwner,id:_SCCKID?=nil)throws->_SCCKObject {
        let lease=try owner.budget.reserve(.retainedBytes,amount:UInt64(bytes.count)*2+256)
        return try .init(id:id ?? _SCCPCodec(owner:owner).pageID(bytes),bytes:bytes,lease:lease)
    }
    static func descriptor(_ object:_SCCKObject,owner:_SCCTOwner,profile:String="scc.identity.v1")throws->_SCCTDescriptor {
        let page=try _SCCPCodec(owner:owner).parse(object.bytes)
        return .init(profile:profile,height:page.level,rows:page.total,root:object.id)
    }
    static func testRefuse(_ id:String,_ code:ContentFailureCode,descriptor:_SCCTDescriptor,source:CC04Stage,key:[UInt8]=[97],audit:Bool=false)throws {
        let root=try CC04.root(),owner=try _SCCTOwner(budget:root),reader=_SCCTReader(_testUnqualified:owner,descriptor:descriptor,source:source)
        source.fetched=[]
        let f=try CC03.failure(code){if audit{_ = try reader._testAudit()}else{_ = try reader._testPoint(key)}}
        #expect(f == root.snapshot().primary);#expect(root.snapshot().pending[.workUnits,default:0] == 0);#expect(root.snapshot().live[.retainedBytes,default:0] == 0)
        let before=root.snapshot(),calls=source.fetched.count
        _ = try CC03.failure(code){_ = try reader._testPoint(key)}
        #expect(root.snapshot().spent == before.spent && root.snapshot().secondary == before.secondary);#expect(source.fetched.count == calls)
        try emit("CC05_FAULT_"+id,["code":f.code.rawValue,"fetched":source.fetched,"secondary":root.snapshot().secondary.map{$0.code.rawValue},"resourceIsNull":f.resource == nil,"snapshot":CC03.snapshot(root)])
    }
}
final class CC05FalseHint: _SCCTHint {
    let root:_ContentBudgetLedger;let suggestion:_SCCKID?;var calls=0
    init(root:_ContentBudgetLedger,suggestion:_SCCKID?){self.root=root;self.suggestion=suggestion}
    func locate(_ key:[UInt8])throws->_SCCKID? {
        calls += 1;let lease=try root.reserve(.retainedBytes,amount:1);lease.release();return suggestion
    }
}
@Suite(.serialized) struct CC05TableFaultTests {
    @Test func CC05_104_authenticatedCrossPageRowAndDomainFailures()throws {
        let root=try CC04.root(),owner=try _SCCTOwner(budget:root),codec=_SCCPCodec(owner:owner),stage=CC04Stage()
        let layout=try CC05.make(CC05.table("identity-exact-utf8"),owner:owner,stage:stage)
        let original=stage.objects[layout.descriptor.root]!,p=try codec.parse(original.bytes)
        // Required page absent, actual row closure missing, raw blob/length mismatch.
        let missingPage=CC04Stage();missingPage.objects=stage.objects;missingPage.objects[layout.descriptor.root]=nil
        try CC05.testRefuse("page-missing",.artifactClosureIncomplete,descriptor:layout.descriptor,source:missingPage)
        for mode in ["row-missing","row-wrong-digest","row-wrong-length","row-malformed"] {
            let source=CC04Stage();source.objects=stage.objects
            var rows=p.rows
            if mode == "row-missing" {source.objects[rows[0].root]=nil}
            if mode == "row-wrong-digest" {rows[0] = .init(key:rows[0].key,blob:try .init(verifiedBytes:Array(repeating:0,count:32)),root:rows[0].root,length:rows[0].length)}
            if mode == "row-wrong-length" {rows[0] = .init(key:rows[0].key,blob:rows[0].blob,root:rows[0].root,length:rows[0].length+1)}
            if mode == "row-malformed" {
                let wire=try _SCCVCodec(budget:root).encode(CC03.parsed("{\"ordinal\":-1}"))
                let b=try _SCCKBuilder(owner:owner.physical,total:UInt64(wire.wire.bytes.count),stage:source)
                try b.append(wire.wire.bytes[...]);let physical=try b.finish().anchor
                rows[0] = .init(key:rows[0].key,blob:physical.blob,root:physical.root,length:physical.total)
            }
            let page=try CC05.object(codec.frame(0,rows:rows),owner:owner);source.objects[page.id]=page
            try CC05.testRefuse(mode,mode == "row-malformed" ? .artifactEncodingInvalid : .artifactIntegrityFailure,descriptor:CC05.descriptor(page,owner:owner),source:source)
        }
        for mode in ["page-corrupt","raw-domain","byte-node-domain"] {
            var id=original.id,bytes=original.bytes
            if mode == "page-corrupt"{bytes[bytes.count-1] ^= 1}
            if mode == "raw-domain"{id=try .init(CC03.bytes(String(try CC04.raw(bytes,root:root).dropFirst(7))))}
            if mode == "byte-node-domain"{id=try owner.physical.nodeID(bytes)}
            let object=try CC05.object(bytes,owner:owner,id:id),source=CC04Stage();source.objects=stage.objects;source.objects[id]=object
            let d=_SCCTDescriptor(profile:"scc.identity.v1",height:0,rows:5,root:id)
            try CC05.testRefuse(mode,.artifactIntegrityFailure,descriptor:d,source:source)
        }
        // Rehash altered parents, then exercise disagreement with actual children.
        let childA=try CC05.object(codec.frame(0,rows:Array(p.rows.prefix(2))),owner:owner)
        let childB=try CC05.object(codec.frame(0,rows:Array(p.rows.suffix(3))),owner:owner)
        for mode in ["child-fence","child-count","child-level","nonroot-empty"] {
            let source=CC04Stage();source.objects=stage.objects;source.objects[childA.id]=childA;source.objects[childB.id]=childB
            var a=_SCCPChild(first:p.rows[0].key,last:p.rows[1].key,rows:2,id:childA.id)
            let b=_SCCPChild(first:p.rows[2].key,last:p.rows[4].key,rows:3,id:childB.id)
            if mode == "child-fence" {a = .init(first:[],last:p.rows[1].key,rows:2,id:childA.id)}
            if mode == "child-count" {a = .init(first:p.rows[0].key,last:p.rows[1].key,rows:3,id:childA.id)}
            if mode == "child-level" {
                let nested=try CC05.object(codec.frame(1,children:[a,b]),owner:owner);source.objects[nested.id]=nested
                a = .init(first:p.rows[0].key,last:p.rows[1].key,rows:2,id:nested.id)
            }
            if mode == "nonroot-empty" {let empty=try CC05.object(codec.frame(0),owner:owner);source.objects[empty.id]=empty;a = .init(first:p.rows[0].key,last:p.rows[1].key,rows:2,id:empty.id)}
            let parent=try CC05.object(codec.frame(1,children:[a,b]),owner:owner);source.objects[parent.id]=parent
            let d=try CC05.descriptor(parent,owner:owner)
            try CC05.testRefuse(mode,.physicalObjectInvalid,descriptor:d,source:source)
        }
        // One-child/invalid-version/UTF8/trailing descriptor refusals use actual parser.
        let descriptorBytes=layout.bytes
        for mode in ["version","utf8","trailing"] {
            var bytes=descriptorBytes
            if mode == "version"{bytes[5]=2};if mode == "utf8"{bytes[14]=255};if mode == "trailing"{bytes.append(0)}
            let o=try _SCCTOwner(budget:CC04.root())
            _ = try CC03.failure(.physicalObjectInvalid){_ = try _SCCPCodec(owner:o).parseDescriptor(bytes)}
            try CC05.emit("CC05_DESCRIPTOR_"+mode,["code":"physicalObjectInvalid"])
        }
    }
    @Test func CC05_105_fullAuditRejectsAlternatePackingAndOffPathScope()throws {
        let root=try CC04.root(),owner=try _SCCTOwner(budget:root),codec=_SCCPCodec(owner:owner),stage=CC04Stage()
        let layout=try CC05.make(CC05.table("singleton-tail"),owner:owner,stage:stage)
        let pages=try stage.objects.values.filter{Array($0.bytes.prefix(4)) == [83,67,67,80]}.map{try codec.parse($0.bytes)}
        let leaves=pages.filter{$0.level == 0}.sorted{($0.first ?? []).lexicographicallyPrecedes($1.first ?? [])}
        let rows=leaves.flatMap(\.rows);#expect(rows.count == 22)
        // Legal frames/fences but non-greedy6/7/7/2 leaf packing.
        let source=CC04Stage();source.objects=stage.objects
        var children:[_SCCPChild]=[],at=0
        for count in [6,7,7,2] {
            let group=Array(rows[at..<at+count]),object=try CC05.object(codec.frame(0,rows:group),owner:owner);source.objects[object.id]=object
            children.append(.init(first:group.first!.key,last:group.last!.key,rows:UInt64(count),id:object.id));at += count
        }
        var parents:[_SCCPChild]=[]
        for start in [0,2] {
            let group=Array(children[start..<start+2]),object=try CC05.object(codec.frame(1,children:group),owner:owner);source.objects[object.id]=object
            parents.append(.init(first:group[0].first,last:group[1].last,rows:group[0].rows+group[1].rows,id:object.id))
        }
        let altered=try CC05.object(codec.frame(2,children:parents),owner:owner);source.objects[altered.id]=altered
        let descriptor=try CC05.descriptor(altered,owner:owner,profile:"scc.test.physical-row.v1")
        let proofOwner=try _SCCTOwner(budget:CC04.root()),proof=_SCCTReader(_testUnqualified:proofOwner,descriptor:descriptor,source:source)
        #expect(try proof._testPoint(rows[0].key).rows.first?.ordinal == 0)
        try CC05.testRefuse("noncanonical-repack",.physicalObjectInvalid,descriptor:descriptor,source:source,key:rows[0].key,audit:true)
        // Prior qualified physical table; corrupt an unvisited far leaf by ID.
        let off=CC04Stage();off.objects=stage.objects
        let far=stage.objects.values.first{object in guard Array(object.bytes.prefix(4)) == [83,67,67,80],let page=try? codec.parse(object.bytes) else{return false};return page.level == 0 && page.first == rows.last!.key}!
        var bytes=far.bytes;bytes[bytes.count-1] ^= 1;off.objects[far.id]=try CC05.object(bytes,owner:owner,id:far.id)
        let o=try _SCCTOwner(budget:CC04.root()),reader=_SCCTReader(owner:o,layout:layout,source:off)
        let selected=try reader._testPoint(rows[0].key);#expect(selected.rows.first?.ordinal == 0);#expect(!off.fetched.contains(far.id.description))
        try CC05.emit("CC05_OFF_PATH_RANGE",["fetched":off.fetched,"unvisited":far.id.description,"selectedRows":selected.rows.count])
        let f=try CC03.failure(.artifactIntegrityFailure){_ = try reader._testAudit()}
        #expect(off.fetched.contains(far.id.description))
        try CC05.emit("CC05_OFF_PATH_AUDIT",["code":f.code.rawValue,"fetched":off.fetched])
    }
    @Test func CC05_106_profilesBoundedBatchesHintsAndRealLimits()throws {
        let root=try CC04.root(),owner=try _SCCTOwner(budget:root),stage=CC04Stage()
        let layout=try CC05.make(CC05.table("identity-exact-utf8"),owner:owner,stage:stage),reader=_SCCTReader(owner:owner,layout:layout,source:stage)
        let all=CC05.input(try CC05.table("identity-exact-utf8"))
        let batch=try reader.range(lower:[],upper:[255],rows:2,bytes:4194304)
        #expect(batch.rows.count == 2 && !batch.complete);#expect(batch.next?.ordinal == 2 && batch.next?.key == all[2].0)
        let resumed=try reader.range(lower:batch.next!.key,upper:[255],rows:3,bytes:4194304)
        #expect(resumed.rows.count == 3 && resumed.complete && resumed.next == nil)
        let firstBytes=UInt64(all[0].0.count)+batch.rows[0].reference.length
        let exact=try reader.range(lower:[],upper:[255],rows:5,bytes:firstBytes)
        #expect(exact.rows.count == 1 && !exact.complete && exact.next?.ordinal == 1)
        try CC05.emit("CC05_RANGE_NEXT",["rows":2,"nextOrdinal":batch.next!.ordinal,"resumeRows":resumed.rows.count,"exactFirstBytes":firstBytes])
        for limit in [firstBytes-1,0] {
            let r=try CC04.root(),o=try _SCCTOwner(budget:r),v=_SCCTReader(owner:o,layout:layout,source:stage)
            let f=try CC03.failure(.readLimitExceeded){_ = try v.range(lower:[],upper:[255],rows:5,bytes:limit)};#expect(f.resource == nil)
            try CC05.emit("CC05_RANGE_TOO_SMALL_\(limit)",["code":f.code.rawValue,"resourceIsNull":true,"snapshot":CC03.snapshot(r)])
        }
        let zero=try _SCCTOwner(budget:CC04.root()),z=_SCCTReader(owner:zero,layout:layout,source:stage)
        _ = try CC03.failure(.readLimitExceeded){_ = try z.range(lower:[],upper:[255],rows:0,bytes:0)}
        // Unknown/test-only profiles never enter the production typed registry.
        let opaqueStage=CC04Stage(),opaque=try CC05.make(CC05.table("unsigned-binary-order"),owner:owner,stage:opaqueStage)
        let prod=try _SCCTOwner(budget:CC04.root())
        _ = try CC03.failure(.unsupportedRequiredProfile){_ = try _SCCTReader(owner:prod,layout:opaque,source:opaqueStage).point([])}
        let unknown=_SCCTDescriptor(profile:"scc.value-directory.v2",height:0,rows:5,root:layout.descriptor.root)
        try CC05.testRefuse("required-profile",.unsupportedRequiredProfile,descriptor:unknown,source:stage)
        let noGrant=try _SCCTOwner(budget:CC04.root())
        _ = try CC03.failure(.accountingFailure){_ = try _SCCTReader(_testUnqualified:noGrant,descriptor:layout.descriptor,source:stage).point([97])}
        for suggestion in [try _SCCKID(Array(repeating:0,count:32)),nil] {
            let r=try CC04.root(),o=try _SCCTOwner(budget:r),hint=CC05FalseHint(root:r,suggestion:suggestion)
            stage.fetched=[];let result=try _SCCTReader(owner:o,layout:layout,source:stage,hint:hint).point([97])
            #expect(result.rows.count == 1 && hint.calls == 1);#expect(result.hintMatched == (suggestion == nil ? nil : false))
            if let suggestion{#expect(!stage.fetched.contains(suggestion.description))}
            try CC05.emit("CC05_FALSE_HINT_\(suggestion == nil)",["found":true,"hintCalls":hint.calls,"matched":result.hintMatched as Any? ?? NSNull(),"fetched":stage.fetched])
        }
        // Real proof/page/retention exhaustion remains failure, never a batch.
        for mode in ["pages","proof","live"] {
            let r=try CC04.root(mode == "live" ? [.retainedBytes:0] : [:]);var limits=_SCCTLimits()
            if mode == "pages"{limits.pages=0};if mode == "proof"{limits.proofBytes=0}
            let o=try _SCCTOwner(budget:r,limits:limits),v=_SCCTReader(owner:o,layout:layout,source:stage)
            let f=try CC03.failure(.limitExceeded){_ = try v.range(lower:[],upper:[255],rows:5,bytes:4194304)}
            #expect(mode == "live" ? f.resource?.metric == "retainedBytes" : f.resource == nil)
            try CC05.emit("CC05_RANGE_REAL_FAILURE_"+mode,["code":f.code.rawValue,"snapshot":CC03.snapshot(r)])
        }
    }
}

@Suite(.serialized) struct CC05TableOwnerTests {
    @Test func CC05_107_writerStateOrderingStageOwnershipAndClosedResults()throws {
        for mode in ["duplicate","decreasing","key-cap","underflow","overflow","finish-again","append-terminal","reentry","sink-failure","foreign-stage"] {
            let root=try CC04.root(),owner=try _SCCTOwner(budget:root),stage=CC04Stage(),identity=try _SCCIdentityCodec(owner:owner)
            let total:UInt64=mode == "duplicate" || mode == "decreasing" ? 2 : mode == "overflow" ? 0:1
            let payload=try identity.stage(0,into:stage)
            let builder=try _SCCTBuilder(owner:owner,total:total,stage:stage)
            var reached=false,result:_SCCTLayout?
            if mode == "reentry" {stage.onPut={object in if Array(object.bytes.prefix(4)) == [83,67,67,80]{reached=true;_ = try? builder.finish()}}}
            if mode == "sink-failure" {stage.onPut={object in if Array(object.bytes.prefix(4)) == [83,67,67,80]{reached=true;throw ContentFailure(code:.storeBusy,phase:.materialization)}}}
            let expected:ContentFailureCode=mode == "key-cap" ? .limitExceeded : ["underflow","overflow","foreign-stage"].contains(mode) ? .artifactIntegrityFailure : mode == "sink-failure" ? .storeBusy : ["finish-again","append-terminal","reentry"].contains(mode) ? .accountingFailure:.physicalObjectInvalid
            let f=try CC03.failure(expected){
                if mode == "underflow" {_ = try builder.finish();return}
                if mode == "foreign-stage" {
                    let other=try identity.stage(0,into:CC04Stage());try builder.append(key:[97],payload:other);return
                }
                try builder.append(key:mode == "key-cap" ? Array(repeating:120,count:8193):[98],payload:payload)
                if mode == "duplicate" || mode == "decreasing" {try builder.append(key:mode == "duplicate" ? [98]:[97],payload:payload)}
                result=try builder.finish()
                if mode == "finish-again" {_ = try builder.finish()}
                if mode == "append-terminal"{try builder.append(key:[99],payload:payload)}
            }
            #expect(f == root.snapshot().primary)
            if mode == "finish-again" || mode == "append-terminal"{#expect(result != nil);result=nil}else{#expect(result == nil)}
            if mode == "reentry" || mode == "sink-failure"{#expect(reached && stage.aborts == 1)}
            if mode == "key-cap"{#expect(f.resource == nil)}
            stage.onPut=nil;let before=root.snapshot(),puts=stage.puts
            _ = try CC03.failure(expected){try builder.checkpoint()}
            _ = try CC03.failure(expected){_ = try builder.finish()}
            #expect(root.snapshot().spent == before.spent && root.snapshot().secondary == before.secondary);#expect(stage.puts == puts)
            try CC05.emit("CC05_WRITER_"+mode,["code":f.code.rawValue,"puts":puts,"aborts":stage.aborts,"hookReached":reached,"snapshot":CC03.snapshot(root)])
        }
        let root=try CC04.root(),owner=try _SCCTOwner(budget:root),stage=CC04Stage(),builder=try _SCCTBuilder(owner:owner,total:0,stage:stage)
        let before=root.snapshot()
        for _ in 0..<11{try builder.checkpoint()}
        #expect(root.snapshot().spent[.operations,default:0]-before.spent[.operations,default:0] == 11)
        #expect(root.snapshot().spent[.workUnits,default:0]-before.spent[.workUnits,default:0] == 11)
        let layout=try builder.finish();#expect(layout.descriptor.rows == 0)
        let reader=_SCCTReader(owner:owner,layout:layout,source:stage)
        let empty=try reader.range(lower:[],upper:[255],rows:0,bytes:0);#expect(empty.complete && empty.rows.isEmpty && empty.next == nil)
        try CC05.emit("CC05_EMPTY_CHARGED",["emptyCalls":11,"additionalOperations":11,"additionalWork":11,"provedEmpty":true])
    }
    @Test func CC05_108_actualTableCancellationCallbacksEscrowAndRetainedRegions()throws {
        // Every builder checkpoint below is reached after the row payload has
        // actually completed SCCV/SCCK staging under this same receiving root.
        for target in [_SCCTEvent.row,.page,.staged,.result] {
            let root=try CC04.root(),owner=try _SCCTOwner(budget:root),stage=CC04Stage(),payload=try _SCCIdentityCodec(owner:owner).stage(0,into:stage)
            let builder=try _SCCTBuilder(owner:owner,total:1,stage:stage);var reached=0
            owner._probe={if $0 == target{reached += 1;root.observe(.cancelled)}}
            _ = try CC03.failure(.cancelled){try builder.append(key:[97],payload:payload);_ = try builder.finish()}
            #expect(reached == 1);#expect(root.snapshot().pending[.workUnits,default:0] == 0)
            try CC05.emit("CC05_CANCEL_BUILDER_"+target.rawValue,["reached":reached,"provisionalObjects":stage.objects.count,"snapshot":CC03.snapshot(root)])
        }
        let sourceRoot=try CC04.root(),sourceOwner=try _SCCTOwner(budget:sourceRoot),source=CC04Stage()
        let layout=try CC05.make(CC05.table("historical-one"),owner:sourceOwner,stage:source)
        for target in [_SCCTEvent.fetch,.fetched,.payload,.numeric,.audit,.result] {
            let root=try CC04.root(),owner=try _SCCTOwner(budget:root),reader=_SCCTReader(owner:owner,layout:layout,source:source)
            var reached=0,resultEvents=0
            owner._probe={event in
                if event == .result{resultEvents += 1}
                if event == target && (target != .result || resultEvents == 2){reached += 1;root.observe(.cancelled)}
            }
            _ = try CC03.failure(.cancelled){if target == .audit{_ = try reader.audit()}else{_ = try reader.point([97])}}
            #expect(reached == 1);#expect(root.snapshot().live[.retainedBytes,default:0] == 0);#expect(root.snapshot().pending[.workUnits,default:0] == 0)
            try CC05.emit("CC05_CANCEL_READER_"+target.rawValue,["reached":reached,"resultEvents":resultEvents,"snapshot":CC03.snapshot(root)])
        }
        // Actual page-domain native call consumes full pending allowance after
        // post-update cancellation; no page/layout escapes.
        let r=try CC04.root(),o=try _SCCTOwner(budget:r),s=CC04Stage(),p=try _SCCIdentityCodec(owner:o).stage(0,into:s)
        let b=try _SCCTBuilder(owner:o,total:1,stage:s);try b.append(key:[97],payload:p)
        var pending:UInt64=0,spent:UInt64=0,reached=0
        o.physical._probe={event in
            if event == .nodeAdmitted{pending=r.snapshot().pending[.workUnits,default:0];spent=r.snapshot().spent[.workUnits,default:0]}
            if event == .nodeUpdated{reached += 1;r.observe(.cancelled)}
        }
        _ = try CC03.failure(.cancelled){_ = try b.finish()}
        #expect(reached == 1 && pending > 0);#expect(r.snapshot().pending[.workUnits,default:0] == 0);#expect(r.snapshot().spent[.workUnits,default:0] >= spent+pending)
        try CC05.emit("CC05_PAGE_CRYPTO_FULL_DEBIT",["reached":reached,"pendingBefore":pending,"spentBefore":spent,"snapshot":CC03.snapshot(r)])
        // A fetch callback can reenter the actual reader, but cannot publish.
        let rr=try CC04.root(),oo=try _SCCTOwner(budget:rr),v=_SCCTReader(owner:oo,layout:layout,source:source);var callback=false
        source.onFetch={_ in if !callback{callback=true;_ = try? v.point([97])}}
        _ = try CC03.failure(.accountingFailure){_ = try v.point([97])};source.onFetch=nil;#expect(callback)
        try CC05.emit("CC05_READER_REENTRY",["reached":callback,"snapshot":CC03.snapshot(rr)])
        // Row/result and layout aliases retain leases after scope closure.
        let keepRoot=try CC04.root(),keepOwner=try _SCCTOwner(budget:keepRoot),keepStage=CC04Stage()
        var keepLayout:_SCCTLayout?=try CC05.make(CC05.table("identity-exact-utf8"),owner:keepOwner,stage:keepStage)
        var output:_SCCTBatch?=try _SCCTReader(owner:keepOwner,layout:keepLayout!,source:keepStage).point([97])
        var alias=output,layoutAlias=keepLayout,bytes:[UInt8]?=output!.rows[0].reference.key
        let live=keepRoot.snapshot().live[.retainedBytes]!,consumption=keepRoot.snapshot().spent
        keepRoot.close();output=nil;keepLayout=nil
        #expect(keepRoot.snapshot().live[.retainedBytes] == live);#expect(alias!.rows[0].ordinal == 0 && bytes == [97]);#expect(layoutAlias!.descriptor.rows == 5)
        bytes=nil;alias=nil;layoutAlias=nil;keepStage.objects=[:]
        #expect(keepRoot.snapshot().live[.retainedBytes] == 0);#expect(keepRoot.snapshot().spent == consumption)
        try CC05.emit("CC05_TABLE_RETAINED_AFTER_CLOSE",["liveAtClose":live,"snapshot":CC03.snapshot(keepRoot)])
        // Finite shared region admission cannot be replaced with a fresh root.
        let shared=try CC04.root([.retainedBytes:9453568]),a=try shared.child([:]),c=try shared.child([:])
        let first=try _SCCTBuilder(owner:_SCCTOwner(budget:a),total:0,stage:CC04Stage())
        _ = try CC03.failure(.limitExceeded){_ = try _SCCTBuilder(owner:_SCCTOwner(budget:c),total:0,stage:CC04Stage())}
        _ = try CC03.failure(.limitExceeded){try first.checkpoint()}
        #expect(shared.snapshot().live[.retainedBytes,default:0] == 16384) // two live controllers; payload released
        try CC05.emit("CC05_SIBLING_LIVE_ADMISSION",["snapshot":CC03.snapshot(shared)])
    }
    @Test func CC05_109_actualIntegerQuotaAndDeadlinePaths()async throws {
        let source=try CC04.root(),sourceCodec=try _SCCVCodec(budget:source)
        let input=try sourceCodec.encode(CC03.parsed("{\"ordinal\":18446744073709551615}"))
        let baseline=try CC04.root(),owner=try _SCCTOwner(budget:baseline),codec=try _SCCIdentityCodec(owner:owner)
        var before:UInt64=0
        codec.valueCodec._probe={if $0 == .jsonAdmitted(.ordinalInteger){before=baseline.snapshot().spent[.workUnits,default:0]}}
        #expect(try codec.decode(input.wire.bytes).ordinal == .max);#expect(before > 0)
        let root=try CC04.root([.workUnits:before+1]),o=try _SCCTOwner(budget:root),limited=try _SCCIdentityCodec(owner:o)
        let f=try CC03.failure(.limitExceeded){_ = try limited.decode(input.wire.bytes)}
        #expect(f.resource?.domain == .json(.core));#expect(f.resource?.metric == "workUnits");#expect(root.snapshot().pending[.workUnits,default:0] == 0)
        #expect(limited.valueCodec._lastNativeLimits?[.workUnits] == 1)
        try CC05.emit("CC05_INTEGER_REAL_QUOTA",["nativeWork":1,"beforeInteger":before,"metric":f.resource!.metric,"snapshot":CC03.snapshot(root)])
        let task=Task{()throws->Bool in
            let r=try CC04.root(),owner=try _SCCTOwner(budget:r),c=try _SCCIdentityCodec(owner:owner);var reached=false
            c.valueCodec._probe={if $0 == .jsonEntered(.ordinalInteger){reached=true;withUnsafeCurrentTask{$0?.cancel()}}}
            _ = try CC03.failure(.cancelled){_ = try c.decode(input.wire.bytes)}
            #expect(reached);#expect(r.snapshot().pending[.workUnits,default:0] == 0)
            try CC05.emit("CC05_INTEGER_TASK_CANCEL",["reached":reached,"snapshot":CC03.snapshot(r)])
            return reached
        };#expect(try await task.value)
        let start=ContinuousClock.now,r=try CC04.root(start:start),own=try _SCCTOwner(budget:r),stage=CC04Stage()
        let payload=try _SCCIdentityCodec(owner:own).stage(0,into:stage),builder=try _SCCTBuilder(owner:own,total:1,stage:stage)
        own._probe={if $0 == .result{try? r.checkpoint(at:start.advanced(by:.seconds(301)))}}
        _ = try CC03.failure(.deadlineExceeded){try builder.append(key:[97],payload:payload);_ = try builder.finish()}
        #expect(r.snapshot().primary?.resource?.domain == .operationTimer)
        try CC05.emit("CC05_TABLE_DEADLINE_RESULT",["snapshot":CC03.snapshot(r)])
    }
}

@Suite(.serialized) struct CC05ConcurrentTableTests {
    @Test func CC05_110_concurrentPrivateOwnersShareOneRealAncestorRegion()throws {
        let root=try CC04.root([.retainedBytes:9437184]),entered=DispatchSemaphore(value:0),start=DispatchSemaphore(value:0),arrived=DispatchSemaphore(value:0),release=DispatchSemaphore(value:0),group=DispatchGroup()
        let counts=Mutex<[String:Int]>(["issued":0,"failed":0])
        for _ in 0..<2 {
            group.enter();DispatchQueue.global().async {
                defer{group.leave()}
                do {
                    let owner=try _SCCTOwner(budget:root)
                    owner._probe={if $0 == .entry {entered.signal();#expect(start.wait(timeout:.now()+10) == .success)}}
                    let builder=try _SCCTBuilder(owner:owner,total:0,stage:CC04Stage())
                    counts.withLock{$0["issued",default:0] += 1};arrived.signal()
                    #expect(release.wait(timeout:.now()+10) == .success)
                    withExtendedLifetime(builder){}
                } catch let f as ContentFailure {
                    #expect(f.code == .limitExceeded);counts.withLock{$0["failed",default:0] += 1};arrived.signal()
                } catch {Issue.record("unexpected owner failure");arrived.signal()}
            }
        }
        #expect(entered.wait(timeout:.now()+10) == .success);#expect(entered.wait(timeout:.now()+10) == .success)
        start.signal();start.signal()
        #expect(arrived.wait(timeout:.now()+10) == .success);#expect(arrived.wait(timeout:.now()+10) == .success)
        let observed=counts.withLock{$0},atAdmission=CC03.snapshot(root)
        #expect(observed["issued",default:0] <= 1);#expect(observed["failed",default:0] >= 1)
        #expect(observed.values.reduce(0,+) == 2);#expect(root.snapshot().peaks[.retainedBytes] == 9437184)
        release.signal();release.signal();#expect(group.wait(timeout:.now()+10) == .success)
        #expect(root.snapshot().live[.retainedBytes,default:0] == 0)
        try CC05.emit("CC05_CONCURRENT_TABLE_ANCESTOR",["outcomes":observed,"atAdmission":atAdmission,"final":CC03.snapshot(root),"noFinalizedLayoutIssued":true])
    }
}

@Suite(.serialized) struct CC05ExactPolicyTests {
    @Test func CC05_111_exactLocalProofCapsForwardedCallbackAndNativeDetails()throws {
        let base=try CC04.root(),sourceOwner=try _SCCTOwner(budget:base),source=CC04Stage()
        let layout=try CC05.make(CC05.table("historical-one"),owner:sourceOwner,stage:source)
        for (mode,amount,success) in [("proof",UInt64(96),true),("proof",95,false),("pages",1,true),("pages",0,false)] {
            let root=try CC04.root();var limits=_SCCTLimits()
            if mode == "proof"{limits.proofBytes=amount}else{limits.pages=amount}
            let owner=try _SCCTOwner(budget:root,limits:limits),reader=_SCCTReader(owner:owner,layout:layout,source:source)
            if success{#expect(try reader.point([97]).rows.first?.ordinal == 1)}
            else{let f=try CC03.failure(.limitExceeded){_ = try reader.point([97])};#expect(f.resource == nil)}
            #expect(root.snapshot().live[.retainedBytes,default:0] == 0)
            try CC05.emit("CC05_EXACT_\(mode)_\(amount)",["accepted":success,"snapshot":CC03.snapshot(root)])
        }
        let foreign=try CC04.root([.retainedBytes:0]),quota=try CC03.failure(.limitExceeded){_ = try foreign.reserve(.retainedBytes,amount:1)}
        let root=try CC04.root(),owner=try _SCCTOwner(budget:root),reader=_SCCTReader(owner:owner,layout:layout,source:source)
        source.onFetch={id in if id == layout.descriptor.root{throw ContentBudgetFailure(quota)}}
        let f=try CC03.failure(.limitExceeded){_ = try reader.point([97])};source.onFetch=nil
        #expect(f == root.snapshot().primary && f.resource == quota.resource)
        let before=root.snapshot(),fetchCount=source.fetched.count
        _ = try CC03.failure(.limitExceeded){_ = try reader.point([97])}
        #expect(root.snapshot().spent == before.spent && root.snapshot().secondary == before.secondary);#expect(source.fetched.count == fetchCount)
        try CC05.emit("CC05_TABLE_FOREIGN_WRAPPED_QUOTA",["returnedEqualsPrimary":true,"snapshot":CC03.snapshot(root)])
        let signalRoot=try CC04.root(),signal=signalRoot.observe(.cancelled,phase:.reading,signal:.sigterm)
        let r=try CC04.root(),o=try _SCCTOwner(budget:r),stage=CC04Stage(),payload=try _SCCIdentityCodec(owner:o).stage(0,into:stage),builder=try _SCCTBuilder(owner:o,total:1,stage:stage)
        try builder.append(key:[97],payload:payload)
        stage.onPut={object in if Array(object.bytes.prefix(4)) == [83,67,67,80]{throw ContentBudgetFailure(signal)}}
        let forwarded=try CC03.failure(.cancelled){_ = try builder.finish()};stage.onPut=nil
        #expect(forwarded.signal == .sigterm);#expect(ContentOperationDisposition().exitCode(primary:forwarded,complete:false) == 143)
        try CC05.emit("CC05_TABLE_SIGNAL_STAGE",["signal":forwarded.signal!.rawValue,"exit":143,"snapshot":CC03.snapshot(r)])
        // JSON-native resource/configuration failures retain their actual domains.
        let nativeRoot=try CC04.root(),nativeOwner=try _SCCTOwner(budget:nativeRoot);var limits=_SCCVLimits();limits.numberDigits=0
        let codec=try _SCCIdentityCodec(owner:nativeOwner,valueLimits:limits)
        let wire=CC03.bytes((try CC05.fixture("identity-row-v1.json")["positive"] as! [[String:Any]])[1]["wireHex"] as! String)
        let resource=try CC03.failure(.limitExceeded){_ = try codec.decode(wire)}
        #expect(resource.resource?.domain == .json(.core) && resource.resource?.metric == "numberDigits")
        try CC05.emit("CC05_IDENTITY_NATIVE_DETAIL",["metric":resource.resource!.metric,"snapshot":CC03.snapshot(nativeRoot)])
        let configRoot=try CC04.root(),configOwner=try _SCCTOwner(budget:configRoot);limits.quantum=0
        _ = try CC03.failure(.invalidProfileConfiguration){_ = try _SCCIdentityCodec(owner:configOwner,valueLimits:limits)}
        try CC05.emit("CC05_IDENTITY_INVALID_PROFILE",["code":"invalidProfileConfiguration","snapshot":CC03.snapshot(configRoot)])
    }
}
