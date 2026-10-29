import Testing
import Foundation
import JSON
import Dispatch
import Synchronization
@testable import ContentCollectionsCore
@testable import ContentCollectionsStorage

@Suite(.serialized) struct CC07ArtifactOwnerTests {
    func record()throws->[UInt8] {let f=try CC07.fixture()["pairs"] as! [[String:Any]];return CC03.bytes((f[0]["directoryRecord"] as! [String:Any])["wireHex"] as! String)}
    @Test func CC07_308_recordCodecDimensionBoundariesAnd49ActualOptions()throws {
        let bytes=try record(),ordinary=try _SCCArtifactRecordCodec(owner:.init(budget:CC07.root())),d=try ordinary.decode(bytes)
        // Independently measure the admitted public value's shape/text. Number text
        // is from the actual normalized public renderer, never a decimal engine.
        let graph=try ordinary.value.decode(bytes).value
        var nodes:UInt64=0,items:UInt64=0,depth:UInt64=0,text:UInt64=0,key:UInt64=0,string:UInt64=0,token:UInt64=0
        func scan(_ j:JSON,_ parent:UInt64)throws {
            nodes += 1
            switch j {
            case .object(let o):depth=max(depth,parent+1);items += UInt64(o.count);for m in o{let n=UInt64(m.key.string.utf8.count);key=max(key,n);text += n;try scan(m.value,parent+1)}
            case .array(let a):depth=max(depth,parent+1);items += UInt64(a.count);for v in a{try scan(v,parent+1)}
            case .string(let s):let n=UInt64(s.utf8.count);string=max(string,n);text += n
            case .number(let n):let t=try ordinary.value.json(.numberRender){try n.numericText(style:.normalized,limits:$0)};token=max(token,UInt64(t.utf8.count));text += UInt64(t.utf8.count)
            default:break
            }
        }
        try scan(graph,0)
        for (dimension,minimum) in [("wire",UInt64(bytes.count)),("nodes",nodes),("items",items),("depth",depth),("text",text),("key",key),("string",string),("token",token)] {
            for amount in Set([minimum,minimum-1,0]).sorted().reversed() {
                let b=try CC07.root();var l=_SCCArtifactLimits()
                switch dimension {case "wire":l.wireBytes=amount;l.codec.wireBytes=amount;case "nodes":l.codec.nodes=amount;case "items":l.codec.items=amount;case "depth":l.codec.depth=amount;case "text":l.codec.textBytes=amount;case "key":l.codec.keyBytes=amount;case "string":l.codec.stringBytes=amount;default:l.codec.numberTokenBytes=amount}
                if dimension=="depth" && amount==0 {_ = try CC03.failure(.invalidProfileConfiguration){_ = try _SCCArtifactRecordCodec(owner:.init(budget:b),limits:l)}}
                else {let c=try _SCCArtifactRecordCodec(owner:.init(budget:b),limits:l)
                    if amount==minimum {#expect(try c.decode(bytes).revision==d.revision)}else{_ = try CC03.failure(.limitExceeded){_ = try c.decode(bytes)}}}
                try CC07.emit("CC07_BOUND_\(dimension)_\(amount)",["required":minimum,"accepted":amount==minimum,"snapshot":CC03.snapshot(b)])
            }
        }
        for field in ["wire","combined","dependencies","role"] {
            let b=try CC07.root();var l=_SCCArtifactLimits()
            switch field{case "wire":l.wireBytes = .max;case "combined":l.combinedBytes = .max;case "dependencies":l.dependencies = .max;default:l.roleBytes = .max}
            _ = try CC03.failure(.invalidProfileConfiguration){_ = try _SCCArtifactRecordCodec(owner:.init(budget:b),limits:l)}
            #expect(b.snapshot().peaks[.retainedBytes,default:0]==0)
            try CC07.emit("CC07_PREALLOCATION_U64_"+field,["peak":0,"snapshot":CC03.snapshot(b)])
        }
        for cap:UInt64 in [65536,40000] {
            let b=try CC07.root(),child=try b.child([.workUnits:10000000000]),c=try _SCCArtifactRecordCodec(owner:.init(budget:child));var options:[String:UInt64]=[:],before:[String:Any]=[:],returned:[String:Any]=[:];var blocker:ContentBudgetAllowance?
            c.value._probe={e in
                if e == .jsonAdmitted(.numberParse),options.isEmpty{options=Dictionary(uniqueKeysWithValues:JSONResourceMetric.allCases.map{($0.rawValue,c.value._lastNativeLimits![$0])});before=CC03.snapshot(b)}
                if e == .jsonReturned(.numberParse),returned.isEmpty{returned=CC03.snapshot(b)}
                if e == .entry && blocker==nil && cap<65536 {let s=b.snapshot();blocker=try? b.beginAllowance([.workUnits:s.caps[.workUnits]!-s.spent[.workUnits,default:0]-cap-64])}
            }
            // For the ordinary lane the whole descriptor completes. Tight opaque
            // allowance is observed on the actual first number parse then terminal.
            if cap==65536 {_ = try c.decode(bytes)} else {_ = try CC03.failure(.limitExceeded){_ = try c.decode(bytes)}}
            #expect(options.count==49);#expect(options["workUnits"]!<=cap);#expect(options["numericWorkUnits"]!<=4096)
            blocker?.consumeRemaining();c.value._probe=nil
            try CC07.emit("CC07_NATIVE_OPTIONS_\(cap)",["options":options,"admitted":before,"returned":returned,"final":CC03.snapshot(b)])
        }
    }
    @Test func CC07_308_dependencyRoleAndCombinedProofBoundaries()throws {
        let data=try record(),base=try _SCCArtifactRecordCodec(owner:.init(budget:CC07.root())).decode(data).descriptor
        for count in [0,64,65] {
            let b=try CC07.root(),c=try _SCCArtifactRecordCodec(owner:.init(budget:b)),deps=(0..<count).map{_SCCArtifactDependency(ordinal:UInt64($0),revision:try! CC07.revision("r1-"+String(repeating:"0",count:64)),role:"a")}
            let d=_SCCArtifactDescriptor(blob:base.blob,length:base.length,context:base.context,dependencies:deps)
            if count==0 {#expect(try c.encode(d).descriptor.dependencies.count==count)}else if count==64{let f=try CC03.failure(.limitExceeded){_ = try c.encode(d)};#expect(f.resource?.metric=="visitedEntries")}else{_ = try CC03.failure(.limitExceeded){_ = try c.encode(d)};#expect(b.snapshot().peaks[.retainedBytes,default:0]==0)}
            try CC07.emit("CC07_DEPENDENCIES_\(count)",["accepted":count==0,"snapshot":CC03.snapshot(b)])
        }
        for cap:UInt64 in [2,1,0] {
            let b=try CC07.root();var l=_SCCArtifactLimits();l.dependencies=cap
            let c=try _SCCArtifactRecordCodec(owner:.init(budget:b),limits:l),deps=(0..<2).map{_SCCArtifactDependency(ordinal:UInt64($0),revision:try! CC07.revision("r1-"+String(repeating:"0",count:64)),role:"a")}
            if cap==2{#expect(try c.encode(.init(blob:base.blob,length:base.length,context:base.context,dependencies:deps)).descriptor.dependencies.count==2)}else{_ = try CC03.failure(.limitExceeded){_ = try c.encode(.init(blob:base.blob,length:base.length,context:base.context,dependencies:deps))};#expect(b.snapshot().peaks[.retainedBytes,default:0]==0)}
            try CC07.emit("CC07_DEP_CAP_\(cap)",["accepted":cap==2,"snapshot":CC03.snapshot(b)])
        }
        for length in [0,1024,1025] {
            let b=try CC07.root(),c=try _SCCArtifactRecordCodec(owner:.init(budget:b)),d=_SCCArtifactDescriptor(blob:base.blob,length:base.length,context:base.context,dependencies:[.init(ordinal:.max,revision:try CC07.revision("r1-"+String(repeating:"1",count:64)),role:String(repeating:"x",count:length))])
            if length==1024{#expect(try c.encode(d).descriptor.dependencies[0].ordinal == .max)}else{_ = try CC03.failure(length==0 ? .artifactEncodingInvalid:.limitExceeded){_ = try c.encode(d)}}
            try CC07.emit("CC07_ROLE_\(length)",["accepted":length==1024,"snapshot":CC03.snapshot(b)])
        }
        // Role admission uses the actual ancestor persisted-key cap, separately
        // from fixed metadata keys. It does not use the logical identifier cap.
        let rb=try CC07.root([.persistedJSONKeyBytes:1023,.logicalIdentifierUTF8Bytes:0]),rc=try _SCCArtifactRecordCodec(owner:.init(budget:rb))
        _ = try CC03.failure(.limitExceeded){_ = try rc.encode(.init(blob:base.blob,length:base.length,context:base.context,dependencies:[.init(ordinal:0,revision:try CC07.revision("r1-"+String(repeating:"0",count:64)),role:String(repeating:"x",count:1024))]))}
        try CC07.emit("CC07_ROLE_ANCESTOR",["snapshot":CC03.snapshot(rb)])
        let p=(try CC07.fixture()["pairs"] as! [[String:Any]])[0],(_,stage)=try CC07.prepared("null"),b=try CC07.root(),e=try CC07.engine(b)
        let pair=try CC07.validate(p,engine:e,stage:stage),objects=e._proofObjects,proof=e._proofBytes,combined=UInt64(pair.root.wire.bytes.count+pair.directory.wire.bytes.count)
        for (field,exact) in [("objects",objects),("bytes",proof),("combined",combined)] {
            for n in [exact,exact-1,0] {
                var l=_SCCArtifactPairLimits(),r=_SCCArtifactLimits()
                if field=="objects"{l.proofObjects=n}else if field=="bytes"{l.proofBytes=n}else{r.combinedBytes=n}
                let root=try CC07.root(),engine=try CC07.engine(root,limits:l,records:r);stage.fetched=[]
                if n==exact{_ = try CC07.validate(p,engine:engine,stage:stage)}else{let f=try CC03.failure(.limitExceeded){_ = try CC07.validate(p,engine:engine,stage:stage)};#expect(f.resource==nil);if field=="combined"{#expect(stage.fetched.isEmpty && root.snapshot().peaks[.retainedBytes,default:0]==0)}}
                try CC07.emit("CC07_PAIR_CAP_\(field)_\(n)",["required":exact,"accepted":n==exact,"fetched":stage.fetched.count,"snapshot":CC03.snapshot(root)])
            }
        }
    }
    @Test func CC07_309_hashExactEscrowScratchAndCancellationQuanta()throws {
        let bytes=try record()
        for mode in ["exact","under","zero","scratch-exact","scratch-under","first","last","before-first","before-last","final","result"] {
            let b=try CC07.root(),c=try _SCCArtifactRecordCodec(owner:.init(budget:b));var blocker:ContentBudgetAllowance?,scratch:ContentBudgetLease?,admitted=false,entered=false,pre:UInt64=0,pending:UInt64=0,blocked:UInt64=0,reached=false
            var at:[String:Any]=[:];var updates=0
            c._probe={event in
                if event == .hashAdmission {
                    pre=b.snapshot().spent[.workUnits,default:0]
                    if ["exact","under","zero"].contains(mode){let cap=b.snapshot().caps[.workUnits]!,remaining:UInt64=mode=="exact" ? c._hashWork+UInt64(bytes.count)+53:mode=="under" ? c._hashWork:1;blocked=cap-pre-remaining;blocker=try b.beginAllowance([.workUnits:blocked])}
                    if mode.hasPrefix("scratch-"){let s=b.snapshot(),free=s.caps[.retainedBytes]!-s.live[.retainedBytes,default:0];scratch=try b.reserve(.retainedBytes,amount:free-(mode=="scratch-exact" ? 5152:5151))}
                }
                if event == .hashAdmitted{admitted=true;pending=b.snapshot().pending[.workUnits,default:0]-blocked;at=CC03.snapshot(b)}
                if event == .hashBegin{entered=true}
                let cancel:Bool
                switch event {case .hashBytes(let n):if n>0{updates += 1};cancel=(mode=="before-first" && updates==6)||(mode=="before-last" && updates==7);case .hashUpdated(let n):cancel=(mode=="first" && n==1)||(mode=="last" && n==2);case .hashFinalize:cancel=mode=="final";case .hashResult:cancel=mode=="result";default:cancel=false}
                if cancel{reached=true;_ = b.observe(.cancelled)}
            }
            if mode=="exact" || mode=="scratch-exact"{_ = try c.decode(bytes);#expect(admitted && entered && pending==c._hashWork)}else{_ = try CC03.failure(["under","zero","scratch-under"].contains(mode) ? .limitExceeded:.cancelled){_ = try c.decode(bytes)}}
            let after=b.snapshot(),delta=after.spent[.workUnits,default:0]-pre
            if entered{#expect(delta>=c._hashWork && after.pending[.workUnits,default:0]==blocked)}else{#expect(!admitted && delta==1)}
            if ["first","last","before-first","before-last","final","result"].contains(mode){#expect(reached)}
            let beforeRetry=b.snapshot();if mode != "exact" && mode != "scratch-exact"{_ = try CC03.failure(after.primary!.code){_ = try c.decode(bytes)};#expect(b.snapshot().spent==beforeRetry.spent)}
            scratch?.release();blocker?.consumeRemaining();c._probe=nil
            try CC07.emit("CC07_HASH_BOUND_"+mode,["entered":entered,"admitted":admitted,"hook":reached,"cost":c._hashWork,"delta":delta,"atAdmission":at,"after":CC03.snapshot(b)])
        }
    }
    @Test func CC07_309_actualTaskForeignQuotaSignalAndTimerPreservation()async throws {
        let bytes=try record()
        let task=Task {()throws->Bool in
            let b=try CC07.root(),c=try _SCCArtifactRecordCodec(owner:.init(budget:b));var entered=false
            c._probe={if $0 == .hashBegin{entered=true;withUnsafeCurrentTask{$0?.cancel()}}}
            let f=try CC03.failure(.cancelled){_ = try c.decode(bytes)}
            #expect(entered && f==b.snapshot().primary && b.snapshot().pending[.workUnits,default:0]==0)
            c._probe=nil;try CC07.emit("CC07_HASH_TASK_CANCEL",["entered":entered,"snapshot":CC03.snapshot(b)]);return entered
        }
        #expect(try await task.value)
        for mode in ["direct","wrapped","signal","timer"] {
            let b=try CC07.root(),c=try _SCCArtifactRecordCodec(owner:.init(budget:b)),foreign=try CC07.root([.retainedBytes:0]);var reached=false
            let quota=try CC03.failure(.limitExceeded){_ = try foreign.reserve(.retainedBytes,amount:1)}
            let signal=ContentFailure(code:.cancelled,phase:.reading,signal:.sigterm)
            c._probe={e in if e == .hashUpdated(1){reached=true;switch mode{case "direct":throw quota;case "wrapped":throw ContentBudgetFailure(quota);case "signal":throw ContentBudgetFailure(signal);default:try b.checkpoint(at:ContinuousClock.now.advanced(by:.seconds(301)))}}}
            let f=try CC03.failure(mode=="signal" ? .cancelled:mode=="timer" ? .deadlineExceeded:.limitExceeded){_ = try c.decode(bytes)}
            #expect(reached && f==b.snapshot().primary && b.snapshot().pending[.workUnits,default:0]==0)
            if mode=="direct" || mode=="wrapped"{#expect(f.resource==quota.resource)}
            if mode=="signal"{#expect(f.signal == .sigterm)}
            let before=b.snapshot();_ = try CC03.failure(f.code){_ = try c.decode(bytes)};#expect(before.spent==b.snapshot().spent && before.secondary==b.snapshot().secondary)
            c._probe=nil;try CC07.emit("CC07_HASH_FOREIGN_"+mode,["code":f.code.rawValue,"signal":f.signal?.rawValue as Any? ?? NSNull(),"resource":f.resource?.metric as Any? ?? NSNull(),"snapshot":CC03.snapshot(b)])
        }
    }
    @Test func CC07_310_pairCallbacksCloseReentryErrorsAndPublicationHealth()throws {
        let (binding,stage)=try CC07.prepared("null"),p=(try CC07.fixture()["pairs"] as! [[String:Any]])[0]
        for lane in ["producer","stored"] {
            for mode in ["close","reentry","foreign","wrapped","signal","cancel","oversized"] {
                let b=try CC07.root(),e=try CC07.engine(b),foreign=try CC07.root([.retainedBytes:0]),quota=try CC03.failure(.limitExceeded){_ = try foreign.reserve(.retainedBytes,amount:1)};var callbacks=0
                stage.onFetch={_ in
                    callbacks += 1
                    // This real admission inside a host callback would deadlock
                    // if the receiving ledger lock were held.
                    let l=try b.reserve(.retainedBytes,amount:1);l.release()
                    switch mode {
                    case "close":e.close()
                    case "reentry":_ = try e.produce(binding,source:stage)
                    case "foreign":throw quota
                    case "wrapped":throw ContentBudgetFailure(quota)
                    case "signal":throw ContentBudgetFailure(ContentFailure(code:.cancelled,phase:.reading,signal:.sigint))
                    case "cancel":_ = b.observe(.cancelled)
                    default:break
                    }
                }
                let saved=stage.objects[binding.root.root]!
                if mode=="oversized"{stage.objects[binding.root.root]=try CC04.object(Array(repeating:0,count:65560),owner:e.owner.physical,id:binding.root.root)}
                let code:ContentFailureCode=mode=="close" ? .preparationClosed:mode=="reentry" ? .accountingFailure:mode=="foreign" || mode=="wrapped" ? .limitExceeded:mode=="oversized" ? .physicalObjectInvalid:.cancelled
                let f=try CC03.failure(code){if lane=="producer"{_ = try e.produce(binding,source:stage)}else{_ = try CC07.validate(p,engine:e,stage:stage)}}
                stage.onFetch=nil;stage.objects[binding.root.root]=saved
                #expect(callbacks==1 && f==b.snapshot().primary)
                if mode=="signal"{#expect(f.signal == .sigint)}
                if mode=="foreign" || mode=="wrapped"{#expect(f.resource==quota.resource)}
                let before=b.snapshot(),count=stage.fetched.count
                _ = try CC03.failure(code){_ = try e.produce(binding,source:stage)};#expect(before.spent==b.snapshot().spent && stage.fetched.count==count)
                try CC07.emit("CC07_CALLBACK_\(lane)_\(mode)",["callbacks":callbacks,"code":f.code.rawValue,"signal":f.signal?.rawValue as Any? ?? NSNull(),"pairIssued":false,"snapshot":CC03.snapshot(b)])
            }
        }
        for phase in ["verified","directoryRecord","rootRecord","result","native"] {
            let b=try CC07.root(),e=try CC07.engine(b);var reached=false
            if phase=="native" {e._recordProbe={c in c.value._probe={event in if event == .jsonReturned(.objectBuild){reached=true;e.close()}}}}
            else {e._probe={event in let match:Bool;switch event{case .verified:match=phase=="verified";case .directoryRecord:match=phase=="directoryRecord";case .rootRecord:match=phase=="rootRecord";case .result:match=phase=="result";default:match=false};if match{reached=true;e.close()}}}
            _ = try CC03.failure(.preparationClosed){_ = try e.produce(binding,source:stage)};#expect(reached)
            e._probe=nil;e._recordProbe=nil
            try CC07.emit("CC07_PUBLICATION_CLOSE_"+phase,["reached":reached,"pairIssued":false,"snapshot":CC03.snapshot(b)])
        }
    }
    @Test func CC07_310_retainedPairAliasesAncestryAndSimultaneousRecordOverlap()throws {
        let (_,stage)=try CC07.prepared("null"),p=(try CC07.fixture()["pairs"] as! [[String:Any]])[0]
        let root=try CC07.root(),child=try root.child([:]),e=try CC07.engine(child)
        var pair:_SCCRootArtifactPair?=try CC07.validate(p,engine:e,stage:stage),alias=pair
        let held=root.snapshot().live[.retainedBytes,default:0],revision=pair!.root.revision
        e.close();child.close();pair=nil
        #expect(held>0 && root.snapshot().live[.retainedBytes]==held && alias!.root.revision==revision && alias!.binding.nodes==1)
        alias=nil;#expect(root.snapshot().live[.retainedBytes,default:0]==8192) // child/engine control remains live
        try CC07.emit("CC07_PAIR_RETAINED_ALIAS",["held":held,"final":CC03.snapshot(root)])
        let bytes=try record(),baseline=try CC07.root(),codec=try _SCCArtifactRecordCodec(owner:.init(budget:baseline));var first:_SCCArtifactRecordObservation?=try codec.decode(bytes)
        let peak=baseline.snapshot().peaks[.retainedBytes]!,retained=baseline.snapshot().live[.retainedBytes]!
        first=nil;#expect(baseline.snapshot().live[.retainedBytes,default:0]==0)
        let b=try CC07.root([.retainedBytes:peak+16384]),a=try b.child([:]),c=try b.child([:]),one=try _SCCArtifactRecordCodec(owner:.init(budget:a)),two=try _SCCArtifactRecordCodec(owner:.init(budget:c))
        var result:_SCCArtifactRecordObservation?=try one.decode(bytes)
        let f=try CC03.failure(.limitExceeded){_ = try two.decode(bytes)}
        #expect(f.resource?.metric=="retainedBytes" && result!.wire.bytes==bytes)
        result=nil;#expect(b.snapshot().live[.retainedBytes,default:0]==16384) // two controllers, no record payload
        try CC07.emit("CC07_RECORD_ANCESTOR_OVERLAP",["singlePeak":peak,"singleRetained":retained,"final":CC03.snapshot(b)])
    }
    @Test func CC07_310_concurrentAuxiliaryAdmissionHasAtomicSharedAncestor()throws {
        let bytes=try record(),model=try _SCCArtifactRecordCodec(owner:.init(budget:CC07.root())),size=model.auxiliaryBytes
        let b=try CC07.root([.retainedBytes:size]),entered=DispatchSemaphore(value:0),go=DispatchSemaphore(value:0),arrived=DispatchSemaphore(value:0),group=DispatchGroup(),outcomes=Mutex<[String:Int]>([:])
        for _ in 0..<2 {group.enter();DispatchQueue.global().async {
            defer{group.leave()}
            do{let c=try _SCCArtifactRecordCodec(owner:.init(budget:b));c._probe={if $0 == .entry{entered.signal();#expect(go.wait(timeout:.now()+10) == .success)}};_ = try c.decode(bytes);outcomes.withLock{$0["issued",default:0] += 1}}
            catch{#expect(((error as? ContentFailure) ?? (error as? ContentBudgetFailure)?.failure)?.code == .limitExceeded);outcomes.withLock{$0["refused",default:0] += 1}}
            arrived.signal()
        }}
        #expect(entered.wait(timeout:.now()+10) == .success && entered.wait(timeout:.now()+10) == .success);go.signal();go.signal()
        #expect(arrived.wait(timeout:.now()+10) == .success && arrived.wait(timeout:.now()+10) == .success);#expect(group.wait(timeout:.now()+10) == .success)
        let actual=outcomes.withLock{$0};#expect(actual["issued",default:0]==0 && actual["refused"]==2)
        #expect(b.snapshot().peaks[.retainedBytes,default:0]<=size && b.snapshot().live[.retainedBytes,default:0]==0)
        try CC07.emit("CC07_CONCURRENT_RECORD_ADMISSION",["outcomes":actual,"cap":size,"final":CC03.snapshot(b)])
    }
    @Test func CC07_310_recordGatewayHealthAroundActualNativeCalls()throws {
        let bytes=try record()
        for mode in ["json-close","json-reentry","hash-close","hash-reentry"] {
            let b=try CC07.root(),c=try _SCCArtifactRecordCodec(owner:.init(budget:b));var reached=0
            func refuse()throws {reached += 1;if mode.hasSuffix("reentry"){_ = try c.decode(bytes)}else{c.close()}}
            if mode.hasPrefix("json") {c.value._probe={e in if e == .jsonReturned(.numberParse){try? refuse()}}}
            else {c._probe={e in if e == .hashBegin{try refuse()}}}
            let f=try CC03.failure(mode.hasSuffix("reentry") ? .accountingFailure:.preparationClosed){_ = try c.decode(bytes)}
            #expect(reached==1 && f==b.snapshot().primary && b.snapshot().pending[.workUnits,default:0]==0)
            c.value._probe=nil;c._probe=nil
            try CC07.emit("CC07_RECORD_HEALTH_"+mode,["reached":reached,"recordIssued":false,"snapshot":CC03.snapshot(b)])
        }
    }

}
