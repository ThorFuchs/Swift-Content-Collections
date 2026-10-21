// Assignment draft, NOT compiled or executed by the control-tower review.
// Add to the actual-root StorageImplementation harness beside CC03/CC04 helpers.
// Adapt routine harness signatures; preserve these observable requirements.
import Testing
import Foundation
@testable import ContentCollectionsCore
@testable import ContentCollectionsStorage

@Suite(.serialized) struct CC05OwnerRegressionDraft {
    @Test func CC05_F01_actualForeignQuotaAtStageAndFetch() throws {
        let sourceRoot = try CC04.root(), sourceOwner = try _SCCKOwner(budget: sourceRoot)
        let source = CC04Stage(), layout = try CC04.make(1, owner: sourceOwner, stage: source)
        for port in ["stage", "fetch"] {
            for wrapped in [false, true] {
                for earlier in [false, true] {
                    let foreign = try CC04.root([.retainedBytes: 0])
                    let foreignFailure = try CC03.failure(.limitExceeded) {
                        _ = try foreign.reserve(.retainedBytes, amount: 1)
                    }
                    #expect(foreignFailure.resource != nil)
                    let receiving = try CC04.root(), owner = try _SCCKOwner(budget: receiving)
                    let stage = CC04Stage(), verifier = _SCCKVerifier(owner: owner, source: source)
                    let builder = try _SCCKBuilder(owner: owner, total: 1, stage: stage)
                    let callback: () throws -> Void = {
                        if earlier { receiving.observe(.sourceDataRejected, phase: .reading) }
                        if wrapped { throw ContentBudgetFailure(foreignFailure) }
                        throw foreignFailure
                    }
                    if port == "stage" { stage.onPut = { _ in try callback() } }
                    else { source.onFetch = { _ in try callback() } }
                    defer { stage.onPut = nil; source.onFetch = nil }
                    let expected: ContentFailureCode = earlier ? .sourceDataRejected : .limitExceeded
                    var published: _SCCKLayout?
                    let returned = try CC03.failure(expected) {
                        if port == "stage" {
                            try builder.append([1][...]); published = try builder.finish()
                        } else {
                            _ = try verifier.prepare(layout.anchor, offset: 0, length: 1)
                        }
                    }
                    #expect(published == nil)
                    #expect(receiving.snapshot().primary == returned)
                    if !earlier {
                        #expect(returned.resource == foreignFailure.resource)
                        #expect(returned.phase == foreignFailure.phase)
                    }
                    stage.onPut = nil; source.onFetch = nil
                    let before = receiving.snapshot(), puts = stage.puts, fetches = source.fetched.count
                    _ = try CC03.failure(expected) {
                        if port == "stage" { _ = try builder.finish() }
                        else { _ = try verifier.prepare(layout.anchor, offset: 0, length: 1) }
                    }
                    let after = receiving.snapshot()
                    #expect(after.spent == before.spent); #expect(after.pending == before.pending)
                    #expect(after.secondary == before.secondary)
                    #expect(after.droppedSecondaryCount == before.droppedSecondaryCount)
                    #expect(stage.puts == puts); #expect(source.fetched.count == fetches)
                    try CC04.emit("CC05_F01_\(port)_wrapped-\(wrapped)_earlier-\(earlier)", [
                        "receiving": CC03.snapshot(receiving), "returnedEqualsPrimary": returned == after.primary,
                        "retryAddedWork": false, "retryAddedCallback": false])
                }
            }
        }
    }

    @Test func CC05_F02_directAndWrappedSignalProjection() throws {
        let sourceRoot = try CC04.root(), sourceOwner = try _SCCKOwner(budget: sourceRoot)
        let source = CC04Stage(), layout = try CC04.make(1, owner: sourceOwner, stage: source)
        let signals: [(ContentFailure.Signal?, Int)] = [(.sigint, 130), (.sigterm, 143), (nil, 10)]
        for (signal, exit) in signals {
            for wrapped in [false, true] {
                for port in ["stage", "fetch"] {
                    let foreign = try CC04.root()
                    let cancellation = foreign.observe(.cancelled, phase: .reading, signal: signal)
                    let receiving = try CC04.root(), owner = try _SCCKOwner(budget: receiving)
                    let callback: () throws -> Void = {
                        if wrapped { throw ContentBudgetFailure(cancellation) }
                        throw cancellation
                    }
                    let stage = CC04Stage()
                    if port == "stage" { stage.onPut = { _ in try callback() } }
                    else { source.onFetch = { _ in try callback() } }
                    defer { stage.onPut = nil; source.onFetch = nil }
                    let returned = try CC03.failure(.cancelled) {
                        if port == "stage" {
                            let builder = try _SCCKBuilder(owner: owner, total: 1, stage: stage)
                            try builder.append([1][...]); _ = try builder.finish()
                        } else {
                            _ = try _SCCKVerifier(owner: owner, source: source).prepare(layout.anchor, offset: 0, length: 1)
                        }
                    }
                    #expect(returned == receiving.snapshot().primary)
                    #expect(returned.signal == signal); #expect(returned.phase == .reading)
                    #expect(ContentOperationDisposition().exitCode(primary: returned, complete: false) == exit)
                    #expect(ContentOperationDisposition(activation: .unknown).exitCode(primary: returned, complete: false) == 8)
                    #expect(ContentOperationDisposition().exitCode(primary: returned, knownOutputFailure: true, complete: false) == 7)
                    try CC04.emit("CC05_F02_\(port)_\(exit)_wrapped-\(wrapped)", ["exit": exit, "receiving": CC03.snapshot(receiving)])
                }
            }
        }
        // Also add a receiving earlier-primary + foreign signal case: the
        // earlier cause remains primary; forwarding never invents signal facts.
    }

    @Test func CC05_F03_localDimensionsVersusRealQuota() throws {
        let sourceRoot = try CC04.root(), sourceOwner = try _SCCKOwner(budget: sourceRoot)
        let source = CC04Stage(), layout = try CC04.make(65537, owner: sourceOwner, stage: source)
        for mode in ["depth", "request-overflow", "request-end", "real-retained-quota"] {
            let receiving = try CC04.root(mode == "real-retained-quota" ? [.retainedBytes: 0] : [:])
            var limits = _SCCKLimits(); if mode == "depth" { limits.depth = 0 }
            let owner = try _SCCKOwner(budget: receiving, limits: limits)
            let code: ContentFailureCode = mode == "request-overflow" ? .counterOverflow : mode == "request-end" ? .readLimitExceeded : .limitExceeded
            let returned = try CC03.failure(code) {
                _ = try _SCCKVerifier(owner: owner, source: source).prepare(layout.anchor,
                    offset: mode == "request-overflow" ? .max : mode == "request-end" ? 65537 : 0,
                    length: mode == "depth" ? 65537 : 1)
            }
            #expect(returned == receiving.snapshot().primary)
            if mode == "real-retained-quota" { #expect(returned.resource?.metric == ContentBudgetMetric.retainedBytes.rawValue) }
            else { #expect(returned.resource == nil) }
            try CC04.emit("CC05_F03_\(mode)", ["receiving": CC03.snapshot(receiving), "code": returned.code.rawValue])
        }
        // Extend to all listed local dimensions and stage/fetch/table guards.
        // H01: inspect reserved output capacity and execute growth-boundary,
        // exact/one-under lease caps, alias lifetime and cancellation cases.
    }
}

@Suite(.serialized) struct CC05OwnerExtensions {
    @Test func CC05_F02_priorSignalLocalSequenceAndIdempotentForwarding() throws {
        for signal in [ContentFailure.Signal.sigint,.sigterm] {
            let root=try CC04.root();let first=root.observe(.sourceDataRejected,phase:.decoding)
            let foreign=ContentFailure(code:.cancelled,phase:.reading,sequence:99,signal:signal)
            let owner=try _SCCKOwner(budget:root), returned=owner.map(ContentBudgetFailure(foreign))
            #expect(returned == first);#expect(root.snapshot().secondary.count == 1)
            #expect(root.snapshot().secondary[0].signal == signal);#expect(root.snapshot().secondary[0].sequence == 2)
            let before=root.snapshot()
            for _ in 0..<5 {_ = owner.map(foreign);_ = owner.map(ContentBudgetFailure(foreign))}
            #expect(root.snapshot().secondary == before.secondary);#expect(root.snapshot().droppedSecondaryCount == before.droppedSecondaryCount)
            #expect(ContentOperationDisposition().exitCode(primary:returned,complete:false) == 5)
            try CC04.emit("CC05_F02_PRIOR_\(signal.rawValue)",["snapshot":CC03.snapshot(root),"secondarySequence":2,"secondarySignal":signal.rawValue,"repeatHistoryAdded":false])
        }
    }
    @Test func CC05_F03_allLocalDimensionsAndRealCoreOverflow()throws {
        let sourceRoot=try CC04.root(),sourceOwner=try _SCCKOwner(budget:sourceRoot),source=CC04Stage()
        let layout=try CC04.make(65537,owner:sourceOwner,stage:source)
        for label in ["total","output","proof","nodes","frame","depth","append","arithmetic"] {
            let root=try CC04.root();var limits=_SCCKLimits()
            switch label {case "total":limits.totalBytes=0;case "output":limits.outputBytes=0;case "proof":limits.proofBytes=0;case "nodes":limits.nodes=0;case "frame":limits.frameBytes=0;case "depth":limits.depth=0;default:break}
            let owner=try _SCCKOwner(budget:root,limits:limits)
            let f=try CC03.failure(label == "arithmetic" ? .counterOverflow : .limitExceeded) {
                if label == "arithmetic" {_ = try owner.add(.max,1)}
                else if label == "total" {_ = try _SCCKBuilder(owner:owner,total:1,stage:CC04Stage())}
                else if label == "append" {let builder=try _SCCKBuilder(owner:owner,total:131073,stage:CC04Stage());try builder.append(Array(repeating:UInt8(0),count:131073)[...])}
                else {_ = try _SCCKVerifier(owner:owner,source:source).prepare(layout.anchor,offset:0,length:1)}
            }
            #expect(f.resource == nil)
            try CC04.emit("CC05_F03_LOCAL_"+label,["code":f.code.rawValue,"resourceIsNull":f.resource == nil,"snapshot":CC03.snapshot(root)])
        }
        let root=try CC04.root([.workUnits:UInt64.max-1]);try root.charge(.workUnits,amount:UInt64.max-1)
        let f=try CC03.failure(.counterOverflow){try root.charge(.workUnits,amount:2)}
        #expect(f.resource?.metric == "workUnits");#expect(f.resource?.overflow == true && f.resource?.attemptedUsage == nil)
        try CC04.emit("CC05_F03_REAL_CORE_COUNTER",["metric":f.resource!.metric,"overflow":true,"snapshot":CC03.snapshot(root)])
    }
    @Test func CC05_H01_actualPreparedCapacityAboveGrowthBoundaryAndExactLease()throws {
        let sourceRoot=try CC04.root(),sourceOwner=try _SCCKOwner(budget:sourceRoot),stage=CC04Stage()
        let layout=try CC04.make(65537,owner:sourceOwner,stage:stage)
        let baseline=try CC04.root(),owner=try _SCCKOwner(budget:baseline),verifier=_SCCKVerifier(owner:owner,source:stage)
        var output:_SCCKPrepared?=try verifier.prepare(layout.anchor,offset:0,length:65537,full:true)
        #expect(verifier._lastPreparedCapacity! >= 65537);#expect(output!.bytes.count == 65537)
        let peak=baseline.snapshot().peaks[.retainedBytes]!
        var alias=output,bytes:[UInt8]?=output!.bytes;let live=baseline.snapshot().live[.retainedBytes]!
        baseline.close();output=nil;#expect(baseline.snapshot().live[.retainedBytes] == live)
        #expect(bytes!.first == 17);#expect(alias!.fullRawVerified)
        bytes=nil;alias=nil;#expect(baseline.snapshot().live[.retainedBytes] == 0)
        for exact in [true,false] {
            let root=try CC04.root([.retainedBytes:peak-(exact ? 0:1)]),owner=try _SCCKOwner(budget:root),v=_SCCKVerifier(owner:owner,source:stage)
            if exact {_ = try v.prepare(layout.anchor,offset:0,length:65537,full:true)}
            else {let f=try CC03.failure(.limitExceeded){_ = try v.prepare(layout.anchor,offset:0,length:65537,full:true)};#expect(f.resource?.metric == "retainedBytes")}
            #expect(root.snapshot().live[.retainedBytes,default:0] == 0)
            try CC04.emit("CC05_H01_\(exact)",["length":65537,"admittedPeak":peak-(exact ? 0:1),"capacity":v._lastPreparedCapacity as Any? ?? NSNull(),"snapshot":CC03.snapshot(root)])
        }
    }
}
