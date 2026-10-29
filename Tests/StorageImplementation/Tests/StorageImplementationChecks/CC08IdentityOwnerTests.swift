import Testing
import Foundation
import JSON
import Dispatch
import Synchronization
@testable import ContentCollectionsCore
@testable import ContentCollectionsStorage
@testable import _ContentDigestSupport

/// Exclusive per-thread owners for a deterministic admission rendezvous. The
/// shared pair/stage is never read in the none lane used by this test.
private final class CC08AdmissionBox:@unchecked Sendable {
    let engine:_SCCIdentityIndexEngine,request:_SCCIdentityRequest,pair:_SCCRootArtifactPair,stage:CC04Stage
    init(_ engine:_SCCIdentityIndexEngine,_ request:_SCCIdentityRequest,_ pair:_SCCRootArtifactPair,_ stage:CC04Stage){self.engine=engine;self.request=request;self.pair=pair;self.stage=stage}
}
@Suite(.serialized) struct CC08IdentityOwnerTests {
    @Test func CC08_408_exactTightZeroLocalAndActualAncestorBounds()throws {
        let c=try CC08.caseNamed("required-exact-order"),(pair,stage)=try CC08.prepared(c),rows=c["rows"] as! [[String:Any]]
        let maxKey=UInt64(rows.map{($0["idText"] as! String).utf8.count}.max()!)
        for (field,minimum) in [("records",UInt64(8)),("key",maxKey),("collection",7),("segments",1),("selector",11)] {
            for amount in Set([minimum,minimum-1,0]).sorted().reversed() {
                var limits=_SCCIdentityIndexLimits()
                switch field {case "records":limits.records=amount;case "key":limits.keyBytes=amount;case "collection":limits.collectionBytes=amount;case "segments":limits.pathSegments=amount;default:limits.pathBytes=amount}
                let b=try CC08.root(),e=try CC08.engine(b,limits:limits);stage.fetched=[]
                if amount==minimum {let i=try CC08.produce(c,e,pair,stage);#expect(i.identifiedCount==8)}else{let f=try CC03.failure(.limitExceeded){_ = try CC08.produce(c,e,pair,stage)};#expect(f.resource==nil)}
                try CC08.emit("CC08_LOCAL_CAP_\(field)_\(amount)",["required":minimum,"accepted":amount==minimum,"fetched":stage.fetched.count,"snapshot":CC03.snapshot(b)])
            }
        }
        let r=try CC08.request(c),shortCollection=_SCCIdentityRequest(generation:r.generation,collection:.init(exact:JSONKey("x")),rootMode:r.rootMode,policy:r.policy)
        for amount in [maxKey,maxKey-1,0] {
            let b=try CC08.root([.logicalIdentifierUTF8Bytes:amount]),e=try CC08.engine(b)
            if amount==maxKey {guard case .index=try e.produce(shortCollection,pair:pair,source:stage,stage:stage) else {Issue.record("index absent");continue}}
            else {_ = try CC03.failure(.limitExceeded){_ = try e.produce(shortCollection,pair:pair,source:stage,stage:stage)}}
            try CC08.emit("CC08_LOGICAL_ANCESTOR_\(amount)",["accepted":amount==maxKey,"snapshot":CC03.snapshot(b)])
        }
        for amount:UInt64 in [8,7,0] {
            let b=try CC08.root([.records:amount]),e=try CC08.engine(b)
            if amount==8 {_ = try CC08.produce(c,e,pair,stage)}else{let f=try CC03.failure(.limitExceeded){_ = try CC08.produce(c,e,pair,stage)};#expect(f.resource?.metric=="records")}
            #expect(b.snapshot().spent[.records,default:0]<=amount)
            try CC08.emit("CC08_RECORDS_ANCESTOR_\(amount)",["accepted":amount==8,"snapshot":CC03.snapshot(b),"recordsSpent":b.snapshot().spent[.records,default:0]])
        }
        for (metric,amount) in [(ContentBudgetMetric.persistedJSONKeyBytes,UInt64(1)),(.typedPathEncodedBytes,10),(.numericWorkUnits,0),(.workUnits,0)] {
            let b=try CC08.root([metric:amount]),e=try CC08.engine(b)
            _ = try CC03.failure(.limitExceeded){_ = try CC08.produce(c,e,pair,stage)}
            #expect(b.snapshot().pending.values.allSatisfy{$0==0})
            try CC08.emit("CC08_SMALLER_ANCESTOR_"+metric.rawValue,["cap":amount,"snapshot":CC03.snapshot(b)])
        }
    }
    @Test func CC08_408_measuredGlobalLookupProofAndPreallocationGuards()throws {
        let c=try CC08.caseNamed("required-exact-order"),(pair,stage)=try CC08.prepared(c),b=try CC08.root(),e=try CC08.engine(b),index=try CC08.produce(c,e,pair,stage)
        let objects=e._proofObjects,bytes=e._proofBytes
        #expect(e.pairEngine.limits.proofBytes==16777216 && e.limits.proofBytes==134217728)
        for (field,minimum) in [("objects",objects),("bytes",bytes)] {
            for n in [minimum,minimum-1,0] {
                var l=_SCCIdentityIndexLimits();if field=="objects"{l.proofObjects=n}else{l.proofBytes=n}
                let root=try CC08.root(),engine=try CC08.engine(root,limits:l);stage.fetched=[]
                if n==minimum {_ = try CC08.produce(c,engine,pair,stage)}else{let f=try CC03.failure(.limitExceeded){_ = try CC08.produce(c,engine,pair,stage)};#expect(f.resource==nil)}
                try CC08.emit("CC08_GLOBAL_PROOF_\(field)_\(n)",["required":minimum,"accepted":n==minimum,"fetches":stage.fetched.count,"objects":engine._proofObjects,"bytes":engine._proofBytes,"snapshot":CC03.snapshot(root)])
            }
        }
        let q=try CC08.engine(CC08.root());_ = try q.lookup(index,id:"A",source:stage)
        for (field,minimum) in [("objects",q._proofObjects),("bytes",q._proofBytes)] {
            for n in [minimum,minimum-1,0] {
                var l=_SCCIdentityIndexLimits();if field=="objects"{l.lookupObjects=n}else{l.lookupBytes=n}
                let root=try CC08.root(),engine=try CC08.engine(root,limits:l);stage.fetched=[]
                if n==minimum {_ = try engine.lookup(index,id:"A",source:stage)}else{_ = try CC03.failure(.limitExceeded){_ = try engine.lookup(index,id:"A",source:stage)}}
                try CC08.emit("CC08_LOOKUP_PROOF_\(field)_\(n)",["required":minimum,"accepted":n==minimum,"fetches":stage.fetched.count,"snapshot":CC03.snapshot(root)])
            }
        }
        _ = try CC03.failure(.sourceDataRejected){_ = try CC08.engine(CC08.root()).lookup(index,id:"",source:stage)}
        for field in ["records","key","collection","segments","selector","objects","bytes","lookupObjects","lookupBytes"] {
            var l=_SCCIdentityIndexLimits()
            switch field {case "records":l.records = .max;case "key":l.keyBytes = .max;case "collection":l.collectionBytes = .max;case "segments":l.pathSegments = .max;case "selector":l.pathBytes = .max;case "objects":l.proofObjects = .max;case "bytes":l.proofBytes = .max;case "lookupObjects":l.lookupObjects = .max;default:l.lookupBytes = .max}
            let root=try CC08.root();_ = try CC03.failure(.invalidProfileConfiguration){_ = try CC08.engine(root,limits:l)}
            #expect(root.snapshot().peaks[.retainedBytes,default:0]==0)
            try CC08.emit("CC08_PREALLOCATION_U64_"+field,["snapshot":CC03.snapshot(root)])
        }
        let workspace=e.workspaceBytes,small=try CC08.root([.retainedBytes:workspace-1]),denied=try CC08.engine(small);stage.fetched=[]
        _ = try CC03.failure(.limitExceeded){_ = try CC08.produce(c,denied,pair,stage)}
        #expect(stage.fetched.isEmpty && small.snapshot().peaks[.retainedBytes,default:0]==0)
        try CC08.emit("CC08_WORKSPACE_PREALLOCATION",["required":workspace,"cap":workspace-1,"snapshot":CC03.snapshot(small)])
    }
    @Test func CC08_408_innerTableAndIdentityRecordCapsRemainEffective()throws {
        let c=try CC08.caseNamed("required-exact-order"),(pair,stage)=try CC08.prepared(c),directory=(c["basePair"] as! [String:Any])["directory"] as! [String:Any],minimum=UInt64(directory["rowCount"] as! Int)
        for n in [minimum,minimum-1,0] {
            var l=_SCCTLimits();l.rows=n
            let b=try CC08.root(),table=try _SCCTOwner(budget:b,limits:l),d=try _SCCDirectoryEngine(table:table),e=try _SCCIdentityIndexEngine(pair:.init(directory:d))
            if n==minimum {_ = try CC08.produce(c,e,pair,stage)}else{_ = try CC03.failure(.limitExceeded){_ = try CC08.produce(c,e,pair,stage)}}
            try CC08.emit("CC08_INNER_TABLE_ROWS_\(n)",["requiredByDirectory":minimum,"accepted":n==minimum,"snapshot":CC03.snapshot(b)])
        }
        let record=c["indexArtifact"] as! [String:Any],wire=CC03.bytes(record["wireHex"] as! String)
        for n in [UInt64(wire.count),UInt64(wire.count)-1,0] {
            var l=_SCCArtifactLimits();l.wireBytes=n;l.codec.wireBytes=n
            let b=try CC08.root(),codec=try _SCCArtifactRecordCodec(owner:.init(budget:b),limits:l)
            if n==UInt64(wire.count) {#expect(try codec.decode(wire,claimed:CC07.revision(record["artifactRevision"] as! String)).wire.bytes==wire)}else{_ = try CC03.failure(.limitExceeded){_ = try codec.decode(wire)}}
            try CC08.emit("CC08_IDENTITY_RECORD_WIRE_\(n)",["required":wire.count,"accepted":n==UInt64(wire.count),"snapshot":CC03.snapshot(b)])
        }
    }
    @Test func CC08_409_stageFetchForeignSignalsCloseReentryAndFirstCause()throws {
        let c=try CC08.caseNamed("required-exact-order"),(pair,stage)=try CC08.prepared(c),index=try CC08.produce(c,CC08.engine(CC08.root()),pair,stage)
        let foreign=try CC08.root([.retainedBytes:0]),quota=try CC03.failure(.limitExceeded){_ = try foreign.reserve(.retainedBytes,amount:1)}
        for lane in ["producer","stored","stage"] {
            for mode in ["direct","wrapped","signal","prior","close","reentry"] {
                let b=try CC08.root(),e=try CC08.engine(b);var reached=0
                func callback()throws {
                    reached += 1;let lease=try b.reserve(.retainedBytes,amount:1);lease.release() // real no-lock callback proof
                    switch mode {
                    case "direct":throw quota
                    case "wrapped":throw ContentBudgetFailure(quota)
                    case "signal":throw ContentBudgetFailure(ContentFailure(code:.cancelled,phase:.reading,signal:.sigterm))
                    case "prior":_ = b.observe(.sourceDataRejected);throw ContentBudgetFailure(ContentFailure(code:.cancelled,phase:.reading,signal:.sigint))
                    case "close":e.close()
                    default:_ = try CC08.produce(c,e,pair,stage)
                    }
                }
                if lane=="stage" {stage.onPut={_ in try callback()}}else{stage.onFetch={_ in try callback()}}
                let code:ContentFailureCode=mode=="direct" || mode=="wrapped" ? .limitExceeded:mode=="signal" ? .cancelled:mode=="prior" ? .sourceDataRejected:mode=="close" ? .preparationClosed:.accountingFailure
                let f=try CC03.failure(code){if lane=="stored"{_ = try CC08.revalidate(index,e,stage)}else{_ = try CC08.produce(c,e,pair,stage)}}
                stage.onPut=nil;stage.onFetch=nil;#expect(reached==1 && f==b.snapshot().primary)
                if mode=="direct" || mode=="wrapped"{#expect(f.resource==quota.resource)}
                if mode=="signal"{#expect(f.signal == .sigterm)}
                if mode=="prior"{#expect(b.snapshot().secondary.contains{$0.code == .cancelled && $0.signal == .sigint})}
                let before=b.snapshot(),fetches=stage.fetched.count,puts=stage.puts
                _ = try CC03.failure(code){_ = try CC08.produce(c,e,pair,stage)}
                #expect(b.snapshot().spent==before.spent && stage.fetched.count==fetches && stage.puts==puts)
                try CC08.emit("CC08_CALLBACK_\(lane)_\(mode)",["reached":reached,"code":f.code.rawValue,"signal":f.signal?.rawValue as Any? ?? NSNull(),"resource":f.resource?.metric as Any? ?? NSNull(),"completedIndexIssued":false,"snapshot":CC03.snapshot(b)])
            }
        }
        let fresh=try CC08.prepared(c),b=try CC08.root(),e=try CC08.engine(b),saved=fresh.1.objects
        fresh.1.onPut={_ in throw ContentFailure(code:.upstreamFailure,phase:.materialization)}
        _ = try CC03.failure(.upstreamFailure){_ = try CC08.produce(c,e,fresh.0,fresh.1)}
        fresh.1.onPut=nil;#expect(fresh.1.objects.count>saved.count && b.snapshot().live[.retainedBytes,default:0]>0)
        let held=CC03.snapshot(b);fresh.1.objects=saved
        #expect(b.snapshot().live[.retainedBytes,default:0]==0 && b.snapshot().pending.values.allSatisfy{$0==0})
        try CC08.emit("CC08_PROVISIONAL_ABORT_OWNERSHIP",["held":held,"released":CC03.snapshot(b),"durableRollbackClaimed":false])
    }
    @Test func CC08_409_allOwnedCancellationPhasesAndMonotonicDeadline()throws {
        let c=try CC08.caseNamed("required-exact-order"),(pair,stage)=try CC08.prepared(c)
        for name in ["entry","admission","pair","record","selected","sort","row","staged","fetch","fetched","audit","correspondence","artifact","result"] {
            let b=try CC08.root(),e=try CC08.engine(b);var reached=false
            e._probe={event in if String(describing:event)==name {reached=true;_ = b.observe(.cancelled)}}
            _ = try CC03.failure(.cancelled){_ = try CC08.produce(c,e,pair,stage)}
            #expect(reached && b.snapshot().pending.values.allSatisfy{$0==0});e._probe=nil
            try CC08.emit("CC08_CANCEL_"+name,["reached":reached,"completedIndexIssued":false,"snapshot":CC03.snapshot(b)])
        }
        for expired in [false,true] {
            let b=try CC08.root(start:expired ? ContinuousClock.now.advanced(by:.seconds(-301)):.now),e=try CC08.engine(b);var reached=expired
            if !expired {e._probe={if case .sort=$0 {reached=true;try b.checkpoint(at:ContinuousClock.now.advanced(by:.seconds(301)))}}}
            let f=try CC03.failure(.deadlineExceeded){_ = try CC08.produce(c,e,pair,stage)}
            #expect(reached && f.resource?.domain == .operationTimer);e._probe=nil
            try CC08.emit("CC08_DEADLINE_\(expired)",["reached":reached,"resource":f.resource!.metric,"snapshot":CC03.snapshot(b)])
        }
    }
    @Test func CC08_409_actualTaskNativeHashFullDebitAndPublicationCancellation()async throws {
        for phase in ["nativeEntered","nativeReturned","hashFirst","hashLast","hashResult"] {
            let task=Task.detached {
                let c=try CC08.caseNamed("required-exact-order"),(pair,stage)=try CC08.prepared(c),b=try CC08.root(),e=try CC08.engine(b)
                var reached=false,before:UInt64=0,admittedWork:UInt64=0,numericBefore:UInt64=0,hashCost:UInt64=0,hashBytes:UInt64=0,options:[String:UInt64]=[:]
                e._recordProbe={codec in
                    codec.value._probe={[weak codec] event in guard let codec else{return}
                        if event == .jsonAdmitted(.objectBuild),options.isEmpty {options=Dictionary(uniqueKeysWithValues:JSONResourceMetric.allCases.map{($0.rawValue,codec.value._lastNativeLimits![$0])})}
                        if !reached && ((phase=="nativeEntered" && event == .jsonEntered(.objectBuild)) || (phase=="nativeReturned" && event == .jsonReturned(.objectBuild))) {
                            reached=true;before=b.snapshot().spent[.workUnits,default:0];numericBefore=b.snapshot().spent[.numericWorkUnits,default:0];admittedWork=b.snapshot().pending[.workUnits,default:0]
                            withUnsafeCurrentTask{$0?.cancel()}
                        }
                    }
                    codec._probe={[weak codec] event in guard let codec else{return}
                        if event == .hashAdmitted {before=b.snapshot().spent[.workUnits,default:0];hashCost=codec._hashWork}
                        if case .hashBytes(let n)=event {hashBytes += n}
                        let hit:Bool
                        switch event {case .hashUpdated(let n):hit=(phase=="hashFirst" && n==1) || (phase=="hashLast" && n==Int((codec._hashLimits!.frameBytes-52+1023)/1024));case .hashResult:hit=phase=="hashResult";default:hit=false}
                        if hit {reached=true;withUnsafeCurrentTask{$0?.cancel()}}
                    }
                }
                let f=try CC03.failure(.cancelled){_ = try CC08.produce(c,e,pair,stage)}
                e._recordProbe=nil;#expect(reached && f==b.snapshot().primary && b.snapshot().pending.values.allSatisfy{$0==0})
                if phase.hasPrefix("native") {#expect(options.count==49 && admittedWork==65536);#expect(b.snapshot().spent[.workUnits,default:0]-before==admittedWork);#expect(b.snapshot().spent[.numericWorkUnits,default:0]-numericBefore==4096)}
                else {#expect(hashCost>0 && b.snapshot().spent[.workUnits,default:0]-before==hashCost+hashBytes)}
                try CC08.emit("CC08_ACTUAL_TASK_"+phase,["reached":reached,"options":options,"admittedWork":admittedWork,"hashCost":hashCost,"hashBytes":hashBytes,"completedIndexIssued":false,"snapshot":CC03.snapshot(b)]);return reached
            }
            #expect(try await task.value)
        }
    }
    @Test func CC08_410_aliasesRetainClosedAncestryAndSimultaneousOwners()throws {
        let c=try CC08.caseNamed("required-exact-order"),(pair,stage)=try CC08.prepared(c),parent=try CC08.root(),child=try parent.child([:]),e=try CC08.engine(child)
        var index:_SCCIdentityIndex?=try CC08.produce(c,e,pair,stage),alias=index
        var found:_SCCIdentityLookup?=try e.lookup(index!,id:"A",source:stage)
        let revision=index!.artifact.revision;index=nil;e.close();child.close();stage.objects=[:]
        #expect(alias!.artifact.revision==revision && parent.snapshot().live[.retainedBytes,default:0]>0)
        let held=CC03.snapshot(parent)
        alias=nil;#expect(parent.snapshot().live[.retainedBytes,default:0]>0)
        guard case .ordinal(let n)=found!.value else {Issue.record("lost retained result");return};#expect(n==4)
        found=nil;#expect(parent.snapshot().live[.retainedBytes,default:0]==8192) // child/engine controller remains live
        try CC08.emit("CC08_RETAINED_ANCESTRY",["held":held,"released":CC03.snapshot(parent),"ordinal":n])
        let a=try CC08.prepared(c),z=try CC08.prepared(c),root=try CC08.root(),left=try root.child([:]),right=try root.child([:])
        let one=try CC08.produce(c,CC08.engine(left),a.0,a.1),live=left.snapshot().live[.retainedBytes,default:0]
        let two=try CC08.produce(c,CC08.engine(right),z.0,z.1),sum=left.snapshot().live[.retainedBytes,default:0]+right.snapshot().live[.retainedBytes,default:0]
        #expect(live>0 && root.snapshot().live[.retainedBytes,default:0]==sum && sum>live)
        try CC08.emit("CC08_SIMULTANEOUS_ANCESTORS",["leftLive":left.snapshot().live[.retainedBytes,default:0],"rightLive":right.snapshot().live[.retainedBytes,default:0],"parent":CC03.snapshot(root)])
        withExtendedLifetime((one,two)){}
    }
    @Test func CC08_410_concurrentWorkspaceAdmissionIsAtomic()throws {
        let c=try CC08.caseNamed("required-exact-order"),(pair,stage)=try CC08.prepared(c),r=try CC08.request(c)
        let size=try CC08.engine(CC08.root()).workspaceBytes,root=try CC08.root([.retainedBytes:size+16384]),held=DispatchSemaphore(value:0),release=DispatchSemaphore(value:0),denied=DispatchSemaphore(value:0),group=DispatchGroup(),outcomes=Mutex<[String]>([])
        let none=_SCCIdentityRequest(generation:r.generation,collection:r.collection,rootMode:r.rootMode,policy:.none)
        let a=CC08AdmissionBox(try CC08.engine(root.child([:])),none,pair,stage),b=CC08AdmissionBox(try CC08.engine(root.child([:])),none,pair,stage)
        a.engine._probe={if case .admission=$0 {held.signal();#expect(release.wait(timeout:.now()+10) == .success)}}
        group.enter();DispatchQueue.global().async {defer{group.leave()};do{_ = try a.engine.produce(a.request,pair:a.pair,source:a.stage,stage:a.stage);outcomes.withLock{$0.append("issued")}}catch{outcomes.withLock{$0.append((error as! ContentFailure).code.rawValue)}}}
        #expect(held.wait(timeout:.now()+10) == .success)
        group.enter();DispatchQueue.global().async {defer{denied.signal();group.leave()};do{_ = try b.engine.produce(b.request,pair:b.pair,source:b.stage,stage:b.stage);outcomes.withLock{$0.append("issued")}}catch{outcomes.withLock{$0.append((error as! ContentFailure).code.rawValue)}}}
        #expect(denied.wait(timeout:.now()+10) == .success);release.signal();#expect(group.wait(timeout:.now()+10) == .success)
        a.engine._probe=nil;#expect(outcomes.withLock{$0}==["limitExceeded","limitExceeded"])
        #expect(root.snapshot().peaks[.retainedBytes,default:0]==size+16384 && root.snapshot().live[.retainedBytes,default:0]==16384 && stage.fetched.isEmpty)
        try CC08.emit("CC08_CONCURRENT_ADMISSION",["outcomes":outcomes.withLock{$0},"workspace":size,"snapshot":CC03.snapshot(root)])
    }
}
