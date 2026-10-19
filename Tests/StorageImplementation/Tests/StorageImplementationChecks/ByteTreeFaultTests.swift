import Testing
import Foundation
@testable import ContentCollectionsCore
@testable import ContentCollectionsStorage

@Suite(.serialized) struct CC04ByteTreeFaultTests {
    @Test func CC04_005_fifteenHostileProofScenariosAndUnvisitedScope() throws {
        let fixtureRoot = try CC04.root(), fixtureOwner = try _SCCKOwner(budget:fixtureRoot), stage = CC04Stage()
        let layout = try CC04.make(65537,owner:fixtureOwner,stage:stage), anchor = layout.anchor
        let leaf0 = stage.objects.values.first { $0.bytes.count == 65559 }!, leaf1 = stage.objects.values.first { $0.bytes.count == 24 }!
        func refuse(_ id: String, _ expected: ContentFailureCode, anchor a: _SCCKAnchor = anchor, offset: UInt64 = 0, length: UInt64 = 65537, full: Bool = false, source: CC04Stage? = nil) throws {
            let root = try CC04.root(), owner = try _SCCKOwner(budget:root), src = source ?? stage
            src.fetched = []
            let error = try CC03.failure(expected) { _ = try _SCCKVerifier(owner:owner,source:src).prepare(a,offset:offset,length:length,full:full) }
            #expect(error == root.snapshot().primary); #expect(root.snapshot().live[.retainedBytes,default:0] == 0)
            #expect(root.snapshot().pending[.workUnits,default:0] == 0)
            try CC04.emit(id,["code":error.code.rawValue,"fetched":src.fetched,"snapshot":CC03.snapshot(root)])
        }
        func custom(_ rootObject: _SCCKObject, total: UInt64 = 65537, height: Int = 1, objects: [_SCCKObject] = []) -> (CC04Stage,_SCCKAnchor) {
            let source = CC04Stage(); source.objects = stage.objects
            for o in objects+[rootObject] { source.objects[o.id] = o }
            return (source,.init(blob:anchor.blob,total:total,root:rootObject.id,height:height))
        }
        let one = try CC04.branch([leaf1],lengths:[1],level:1,owner:fixtureOwner)
        let (single,singleAnchor) = custom(one,total:1)
        try refuse("P01-single-child-root",.physicalObjectInvalid,anchor:singleAnchor,length:1,source:single)
        let extra = try CC04.branch([stage.objects[anchor.root]!],lengths:[65537],level:2,owner:fixtureOwner)
        let (extraSource,extraAnchor) = custom(extra,height:2)
        try refuse("P02-extra-root-level",.physicalObjectInvalid,anchor:extraAnchor,source:extraSource)
        let short = try CC04.leaf(0,[17],owner:fixtureOwner), long = try CC04.leaf(1,CC04.pattern(1,65536),owner:fixtureOwner)
        let shortRoot = try CC04.branch([short,long],lengths:[1,65536],level:1,owner:fixtureOwner)
        let (shortSource,shortAnchor) = custom(shortRoot,objects:[short,long])
        try refuse("P03-short-nonfinal-leaf",.physicalObjectInvalid,anchor:shortAnchor,source:shortSource)
        for (name,start) in [("P04-child-gap",UInt64(65537)),("P05-child-overlap",65535)] {
            let bad = try CC04.leaf(start,[17],owner:fixtureOwner), parent = try CC04.branch([leaf0,bad],lengths:[65536,1],level:1,owner:fixtureOwner)
            let (src,a) = custom(parent,objects:[bad]); try refuse(name,.physicalObjectInvalid,anchor:a,source:src)
        }
        let reordered = try CC04.branch([leaf1,leaf0],lengths:[65536,1],level:1,owner:fixtureOwner)
        let (reorderSource,reorderAnchor) = custom(reordered)
        try refuse("P06-reordered-children",.physicalObjectInvalid,anchor:reorderAnchor,source:reorderSource)
        let wrongLevel = try CC04.branch([leaf0],lengths:[65536],level:1,owner:fixtureOwner)
        let wrongParent = try CC04.branch([wrongLevel,leaf1],lengths:[65536,1],level:1,owner:fixtureOwner)
        let (wrongSource,wrongAnchor) = custom(wrongParent,objects:[wrongLevel])
        try refuse("P07-wrong-child-level",.physicalObjectInvalid,anchor:wrongAnchor,source:wrongSource)
        var corruptBytes = leaf0.bytes; corruptBytes[23] ^= 1
        let corrupt = try CC04.object(corruptBytes,owner:fixtureOwner,id:leaf0.id)
        let corrupted = CC04Stage(); corrupted.objects = stage.objects; corrupted.objects[leaf0.id] = corrupt
        try refuse("P08-hash-corruption",.artifactIntegrityFailure,source:corrupted)
        let rawID = try _SCCKID(CC03.bytes(String(try CC04.raw(stage.objects[anchor.root]!.bytes,root:fixtureRoot).dropFirst(7))))
        let rawSource = CC04Stage(); rawSource.objects[rawID] = stage.objects[anchor.root]!
        try refuse("P09-raw-hash-as-id",.artifactIntegrityFailure,anchor:.init(blob:anchor.blob,total:65537,root:rawID,height:1),source:rawSource)
        let wrongDomain = try CC03.fixture("cc04-extra-oracle.json")
        let emptyBytes = CC03.bytes(wrongDomain["emptyFrameHex"] as! String), wrongID = try CC04.id(wrongDomain["emptyFrameTableDomainID"] as! String)
        let domainSource = CC04Stage(); domainSource.objects[wrongID] = try CC04.object(emptyBytes,owner:fixtureOwner,id:wrongID)
        try refuse("P10-wrong-domain",.artifactIntegrityFailure,anchor:.init(blob:anchor.blob,total:0,root:wrongID,height:0),length:0,source:domainSource)
        let missing = CC04Stage(); missing.objects = stage.objects; missing.objects[leaf1.id] = nil
        try refuse("P11-missing-child",.artifactClosureIncomplete,source:missing)
        try refuse("P12-wrong-full-blob",.artifactIntegrityFailure,anchor:.init(blob:ContentBlobID(verifiedBytes:Array(repeating:0,count:32)),total:65537,root:anchor.root,height:1),full:true)
        try refuse("P13-invalid-anchor-length",.physicalObjectInvalid,anchor:.init(blob:anchor.blob,total:65538,root:anchor.root,height:1))
        // Real257-leaf payload, regroup the actual emitted leaf IDs128/129.
        let large = CC04Stage(), largeLayout = try CC04.make(16777217,owner:fixtureOwner,stage:large)
        let leaves = try large.objects.values.filter { try fixtureOwner.parse($0.bytes).level == 0 }.sorted { a,b in
            a.bytes[7..<15].lexicographicallyPrecedes(b.bytes[7..<15])
        }
        let early = try CC04.branch(Array(leaves.prefix(128)),lengths:Array(repeating:65536,count:128),level:1,owner:fixtureOwner)
        let late = try CC04.branch(Array(leaves.suffix(129)),lengths:Array(repeating:65536,count:128)+[1],level:1,start:8388608,owner:fixtureOwner)
        let regrouped = try CC04.branch([early,late],lengths:[8388608,8388609],level:2,owner:fixtureOwner)
        for o in [early,late,regrouped] { large.objects[o.id] = o }
        try refuse("P14-nonfinal-short-group",.physicalObjectInvalid,anchor:.init(blob:largeLayout.anchor.blob,total:16777217,root:regrouped.id,height:2),length:1,source:large)
        // Corruption outside the selected range remains unvisited, explicitly.
        let off = CC04Stage(); off.objects = stage.objects
        var last = leaf1.bytes; last[23] ^= 1; off.objects[leaf1.id] = try CC04.object(last,owner:fixtureOwner,id:leaf1.id)
        let proofOwner = try _SCCKOwner(budget:CC04.root())
        let result = try _SCCKVerifier(owner:proofOwner,source:off).prepare(anchor,offset:0,length:3)
        #expect(result.bytes == CC04.pattern(0,3)); #expect(!off.fetched.contains(leaf1.id.description))
        try CC04.emit("P15-off-path-range",["fetched":off.fetched,"unvisitedCorruptID":leaf1.id.description,"bytesHex":CC03.hex(result.bytes)])
        try refuse("P15-off-path-full",.artifactIntegrityFailure,full:true,source:off)
    }
    @Test func CC04_006_streamStateReentryErrorsEmptyAndRequests() throws {
        for mode in ["S01-stream-underflow","S02-stream-overflow","S03-finish-again","S04-append-terminal","S05-reentry","S06-sink-error","S08-repeat-failed-stream"] {
            let root = try CC04.root(), owner = try _SCCKOwner(budget:root), stage = CC04Stage()
            let builder = try _SCCKBuilder(owner:owner,total:1,stage:stage)
            var final: _SCCKLayout?
            var reached = false
            if mode == "S05-reentry" { stage.onPut = { _ in reached = true; _ = try? builder.finish() } }
            if mode == "S06-sink-error" { stage.onPut = { _ in reached = true; throw ContentFailure(code:.storeBusy,phase:.materialization) } }
            let expected: ContentFailureCode = mode == "S01-stream-underflow" || mode == "S02-stream-overflow" || mode == "S08-repeat-failed-stream" ? .artifactIntegrityFailure : mode == "S06-sink-error" ? .storeBusy : .accountingFailure
            _ = try CC03.failure(expected) {
                if mode == "S01-stream-underflow" || mode == "S08-repeat-failed-stream" { final = try builder.finish() }
                else if mode == "S02-stream-overflow" { try builder.append([1,2][...]) }
                else {
                    try builder.append([1][...]); final = try builder.finish()
                    if mode == "S03-finish-again" { _ = try builder.finish() }
                    if mode == "S04-append-terminal" { try builder.append([1][...]) }
                }
            }
            if mode == "S03-finish-again" || mode == "S04-append-terminal" { #expect(final != nil); final = nil }
            else { #expect(final == nil) }
            if mode == "S05-reentry" || mode == "S06-sink-error" { #expect(reached); #expect(stage.aborts == 1) }
            let spent = root.snapshot().spent, pending = root.snapshot().pending
            _ = try CC03.failure(expected) { try builder.append([9][...]) }
            _ = try CC03.failure(expected) { _ = try builder.finish() }
            #expect(root.snapshot().spent == spent); #expect(root.snapshot().pending == pending)
            let provisionalLive = root.snapshot().live[.retainedBytes,default:0]
            stage.onPut = nil; stage.objects = [:]
            #expect(root.snapshot().live[.retainedBytes,default:0] == 0)
            try CC04.emit(mode,["code":expected.rawValue,"reachedHook":reached,"puts":stage.puts,"aborts":stage.aborts,"provisionalLive":provisionalLive,"final":CC03.snapshot(root)])
        }
        let root = try CC04.root(), owner = try _SCCKOwner(budget:root), stage = CC04Stage()
        let builder = try _SCCKBuilder(owner:owner,total:0,stage:stage)
        let before = root.snapshot()
        for _ in 0..<17 { try builder.append([][...]) }
        #expect(root.snapshot().spent[.operations,default:0]-before.spent[.operations,default:0] == 17)
        #expect(root.snapshot().spent[.workUnits,default:0]-before.spent[.workUnits,default:0] == 17)
        #expect(stage.puts == 0)
        let layout = try builder.finish()
        try CC04.emit("S09-empty-chunks",["emptyCalls":17,"additionalOperations":17,"additionalOwnedWork":17,"snapshot":CC03.snapshot(root)])
        for (name,offset,length,code) in [("R01-request-overflow",UInt64.max,UInt64(1),ContentFailureCode.counterOverflow),("R02-request-end",0,1,.readLimitExceeded)] {
            let r = try CC04.root(), o = try _SCCKOwner(budget:r)
            _ = try CC03.failure(code) { _ = try _SCCKVerifier(owner:o,source:stage).prepare(layout.anchor,offset:offset,length:length) }
            try CC04.emit(name,["code":code.rawValue,"snapshot":CC03.snapshot(r)])
        }
        let r = try CC04.root(), o = try _SCCKOwner(budget:r)
        stage.onFetch = { _ in throw ContentFailure(code:.storeBusy,phase:.reading) }
        _ = try CC03.failure(.storeBusy) { _ = try _SCCKVerifier(owner:o,source:stage).prepare(layout.anchor,offset:0,length:0) }
        try CC04.emit("S07-fetch-error",["code":"storeBusy","snapshot":CC03.snapshot(r)])
    }
    @Test func CC04_007_allActualCancellationBoundariesDeadlineAndNoLockCallback() throws {
        let streamEvents: [_SCCKEvent] = [.rawAdmitted,.rawBegin,.rawBytes,.rawUpdated,.rawFinalize,.rawResult,.nodeAdmitted,.nodeBegin,.nodeBytes,.nodeUpdated,.nodeFinalize,.nodeResult,.emission,.emitted,.stageFinish,.stageFinished,.result]
        for event in streamEvents {
            let root = try CC04.root(), owner = try _SCCKOwner(budget:root), stage = CC04Stage()
            var reached = 0
            owner._probe = { e in
                if e == event { reached += 1; root.observe(.cancelled) }
            }
            _ = try CC03.failure(.cancelled) {
                let builder = try _SCCKBuilder(owner:owner,total:1,stage:stage)
                try builder.append([17][...]); _ = try builder.finish()
            }
            #expect(reached == 1); #expect(stage.aborts == 1)
            #expect(root.snapshot().pending[.workUnits,default:0] == 0)
            let provisional = root.snapshot().live[.retainedBytes,default:0]
            stage.objects = [:]; #expect(root.snapshot().live[.retainedBytes,default:0] == 0)
            try CC04.emit("CC04_CANCEL_STREAM_"+event.rawValue,["reached":reached,"provisionalLive":provisional,"snapshot":CC03.snapshot(root)])
        }
        let sourceRoot = try CC04.root(), sourceOwner = try _SCCKOwner(budget:sourceRoot), stage = CC04Stage()
        let layout = try CC04.make(1,owner:sourceOwner,stage:stage)
        for event in [_SCCKEvent.fetch,.fetched,.nodeUpdated,.rawUpdated,.result] {
            let root = try CC04.root(), owner = try _SCCKOwner(budget:root); var reached = 0
            owner._probe = { if $0 == event { reached += 1; root.observe(.cancelled) } }
            _ = try CC03.failure(.cancelled) { _ = try _SCCKVerifier(owner:owner,source:stage).prepare(layout.anchor,offset:0,length:1,full:true) }
            #expect(reached == 1); #expect(root.snapshot().live[.retainedBytes,default:0] == 0)
            #expect(root.snapshot().pending[.workUnits,default:0] == 0)
            try CC04.emit("CC04_CANCEL_PROOF_"+event.rawValue,["reached":reached,"snapshot":CC03.snapshot(root)])
        }
        // Callback obtains the actual ancestor snapshot and reservation while the
        // owning call is active: a lock held over callback would deadlock here.
        let r = try CC04.root(), child = try r.child([:]), o = try _SCCKOwner(budget:child), callbackStage = CC04Stage()
        var observedPending: UInt64 = 0
        callbackStage.onPut = { _ in
            observedPending = r.snapshot().pending[.workUnits,default:0]
            let lease = try r.reserve(.retainedBytes,amount:1); lease.release()
        }
        let retained = try CC04.make(1,owner:o,stage:callbackStage)
        #expect(observedPending == 384) // raw context still live, node call settled
        callbackStage.onFetch = { _ in let lease = try child.reserve(.retainedBytes,amount:1); lease.release() }
        _ = try _SCCKVerifier(owner:o,source:callbackStage).prepare(retained.anchor,offset:0,length:1)
        try CC04.emit("CC04_CALLBACK_OUTSIDE_LOCK",["rawPendingAtStage":observedPending,"snapshot":CC03.snapshot(r)])
        let expired = try CC04.root(start:ContinuousClock.now.advanced(by:.seconds(-301))), expiredOwner = try _SCCKOwner(budget:expired)
        _ = try CC03.failure(.deadlineExceeded) { _ = try _SCCKBuilder(owner:expiredOwner,total:0,stage:CC04Stage()) }
        #expect(expired.snapshot().primary?.resource?.domain == .operationTimer)
        try CC04.emit("CC04_DEADLINE_ENTRY",["snapshot":CC03.snapshot(expired)])
    }
    @Test func CC04_008_exactZeroCumulativeCapsAndRetainedOwnerBundles() throws {
        // Exact empty stream cost is observed then replayed against exact/one-under
        // work/operations caps in genuinely distinct pre-admitted test operations.
        let baseline = try CC04.root(), owner = try _SCCKOwner(budget:baseline), stage = CC04Stage()
        var layout: _SCCKLayout? = try CC04.make(0,owner:owner,stage:stage)
        let spent = baseline.snapshot().spent, peak = baseline.snapshot().peaks[.retainedBytes]!
        for (metric,cap) in [(ContentBudgetMetric.workUnits,spent[.workUnits]!),(.operations,spent[.operations]!),(.retainedBytes,peak)] {
            for exact in [true,false] {
                let r = try CC04.root([metric:cap-(exact ? 0 : 1)]), o = try _SCCKOwner(budget:r), s = CC04Stage()
                if exact { _ = try CC04.make(0,owner:o,stage:s) }
                else { _ = try CC03.failure(.limitExceeded) { _ = try CC04.make(0,owner:o,stage:s) } }
                s.objects = [:]; #expect(r.snapshot().live[.retainedBytes,default:0] == 0)
                #expect(r.snapshot().pending[.workUnits,default:0] == 0)
                try CC04.emit("CC04_CAP_\(metric.rawValue)_\(exact)",["cap":cap-(exact ? 0 : 1),"snapshot":CC03.snapshot(r)])
            }
        }
        for metric in [ContentBudgetMetric.workUnits,.operations,.retainedBytes] {
            let r = try CC04.root([metric:0]), o = try _SCCKOwner(budget:r)
            _ = try CC03.failure(.limitExceeded) { _ = try CC04.make(0,owner:o,stage:CC04Stage()) }
            try CC04.emit("CC04_ZERO_"+metric.rawValue,["snapshot":CC03.snapshot(r)])
        }
        var prepared: _SCCKPrepared? = try _SCCKVerifier(owner:owner,source:stage).prepare(layout!.anchor,offset:0,length:0,full:true)
        var alias = prepared, copiedBytes: [UInt8]? = prepared!.bytes, layoutAlias = layout
        let live = baseline.snapshot().live[.retainedBytes]!, cumulative = baseline.snapshot().spent
        baseline.close(); prepared = nil; layout = nil
        #expect(baseline.snapshot().live[.retainedBytes] == live); #expect(copiedBytes == [])
        #expect(layoutAlias!.profile == "scck-1"); #expect(alias!.fullRawVerified)
        copiedBytes = nil; alias = nil; layoutAlias = nil
        stage.objects = [:]
        #expect(baseline.snapshot().live[.retainedBytes] == 0); #expect(baseline.snapshot().spent == cumulative)
        try CC04.emit("CC04_RETAINED_AFTER_CLOSE",["liveAtClose":live,"snapshot":CC03.snapshot(baseline),"aliasProtocol":"retain matching private bundle until all extracted copies are destroyed"])
        // Two sibling builders share cumulative and pending admission. First raw
        // escrow survives empty append; second cannot manufacture another root.
        let r = try CC04.root([.workUnits:500]), a = try r.child([:]), b = try r.child([:])
        let first = try _SCCKBuilder(owner:_SCCKOwner(budget:a),total:1,stage:CC04Stage())
        #expect(r.snapshot().pending[.workUnits] == 384)
        _ = try CC03.failure(.limitExceeded) { _ = try _SCCKBuilder(owner:_SCCKOwner(budget:b),total:1,stage:CC04Stage()) }
        _ = try CC03.failure(.limitExceeded) { try first.append([1][...]) }
        #expect(r.snapshot().spent[.workUnits,default:0] >= 384); #expect(r.snapshot().pending[.workUnits] == 0)
        try CC04.emit("CC04_SIBLING_PENDING_FULL_DEBIT",["snapshot":CC03.snapshot(r)])
    }
}

@Suite(.serialized) struct CC04ByteTreePolicyTests {
    @Test func CC04_009_privateFiniteProfileLimitsAndActualResultDeadline() throws {
        let sourceRoot = try CC04.root(), sourceOwner = try _SCCKOwner(budget:sourceRoot), stage = CC04Stage()
        let layout = try CC04.make(65537,owner:sourceOwner,stage:stage)
        for (label,limit,exact) in [("output",UInt64(3),true),("output",2,false),("output",0,false),
                                    ("proof",65672,true),("proof",65671,false),("proof",0,false),
                                    ("nodes",2,true),("nodes",1,false),("nodes",0,false),
                                    ("depth",1,true),("depth",0,false),("frame",65559,true),("frame",65558,false)] {
            let root = try CC04.root(); var limits = _SCCKLimits()
            switch label {
            case "output": limits.outputBytes = limit
            case "proof": limits.proofBytes = limit
            case "nodes": limits.nodes = limit
            case "depth": limits.depth = limit
            default: limits.frameBytes = limit
            }
            let owner = try _SCCKOwner(budget:root,limits:limits)
            if exact { let result = try _SCCKVerifier(owner:owner,source:stage).prepare(layout.anchor,offset:0,length:3); #expect(result.bytes == CC04.pattern(0,3)) }
            else { _ = try CC03.failure(.limitExceeded) { _ = try _SCCKVerifier(owner:owner,source:stage).prepare(layout.anchor,offset:0,length:3) } }
            #expect(root.snapshot().live[.retainedBytes,default:0] == 0); #expect(root.snapshot().pending[.workUnits,default:0] == 0)
            try CC04.emit("CC04_LOCAL_\(label)_\(limit)",["accepted":exact,"snapshot":CC03.snapshot(root)])
        }
        for n in [UInt64(23),22,0] {
            let root = try CC04.root(); var limits = _SCCKLimits(); limits.frameBytes = n
            let owner = try _SCCKOwner(budget:root,limits:limits), s = CC04Stage()
            if n == 23 { _ = try CC04.make(0,owner:owner,stage:s) }
            else { _ = try CC03.failure(.limitExceeded) { _ = try CC04.make(0,owner:owner,stage:s) } }
            try CC04.emit("CC04_LOCAL_EMPTY_FRAME_\(n)",["accepted":n == 23,"snapshot":CC03.snapshot(root)])
        }
        let r = try CC04.root(); var invalid = _SCCKLimits(); invalid.totalBytes = .max
        _ = try CC03.failure(.invalidProfileConfiguration) { _ = try _SCCKOwner(budget:r,limits:invalid) }
        try CC04.emit("CC04_INVALID_WIDTH_PROFILE",["snapshot":CC03.snapshot(r)])
        let start = ContinuousClock.now, root = try CC04.root(start:start), owner = try _SCCKOwner(budget:root), sink = CC04Stage()
        var reached = 0
        owner._probe = { if $0 == .result { reached += 1; try? root.checkpoint(at:start.advanced(by:.seconds(301))) } }
        _ = try CC03.failure(.deadlineExceeded) { _ = try CC04.make(1,owner:owner,stage:sink) }
        #expect(reached == 1); #expect(root.snapshot().primary?.resource?.domain == .operationTimer)
        #expect(sink.aborts == 1); #expect(root.snapshot().pending[.workUnits,default:0] == 0)
        sink.objects = [:]; #expect(root.snapshot().live[.retainedBytes,default:0] == 0)
        try CC04.emit("CC04_DEADLINE_RESULT",["reached":reached,"snapshot":CC03.snapshot(root)])
        // Actual owner failure wins over a later callback failure. No description
        // or arbitrary backend text is retained in the fixed diagnostic.
        let first = try CC04.root(), o = try _SCCKOwner(budget:first), s = CC04Stage()
        s.onPut = { _ in first.observe(.sourceDataRejected); throw ContentFailure(code:.storeBusy,phase:.materialization) }
        _ = try CC03.failure(.sourceDataRejected) { _ = try CC04.make(1,owner:o,stage:s) }
        #expect(first.snapshot().primary?.code == .sourceDataRejected)
        try CC04.emit("CC04_CALLBACK_FIRST_CAUSE",["snapshot":CC03.snapshot(first)])
        // Immutable put refuses a conflicting actual frame under the same ID.
        let object = stage.objects[layout.anchor.root]!
        var changed = object.bytes; changed[changed.count-1] ^= 1
        let wrong = try CC04.object(changed,owner:sourceOwner,id:object.id)
        _ = try CC03.failure(.artifactIntegrityFailure) { try stage.put(wrong) }
        #expect(stage.objects[object.id]!.bytes == object.bytes)
        try CC04.emit("CC04_IMMUTABLE_STAGE_CONFLICT",["id":object.id.description,"originalPreserved":true])
    }
    @Test func CC04_010_actualTaskCancellationAtReturnedFetch() async throws {
        let task = Task { () throws -> Bool in
            let root = try CC04.root(), owner = try _SCCKOwner(budget:root), stage = CC04Stage()
            let layout = try CC04.make(1,owner:owner,stage:stage)
            var reached = false
            stage.onFetch = { _ in reached = true; withUnsafeCurrentTask { $0?.cancel() } }
            _ = try CC03.failure(.cancelled) { _ = try _SCCKVerifier(owner:owner,source:stage).prepare(layout.anchor,offset:0,length:1) }
            #expect(reached); #expect(root.snapshot().pending[.workUnits,default:0] == 0)
            try CC04.emit("CC04_TASK_CANCEL_FETCH_RETURN",["reached":reached,"snapshot":CC03.snapshot(root)])
            return reached
        }
        #expect(try await task.value)
    }
}
