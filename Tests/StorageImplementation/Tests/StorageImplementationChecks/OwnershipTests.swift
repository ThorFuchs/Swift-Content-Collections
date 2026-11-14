import Testing
import Foundation
import Dispatch
import Synchronization
import JSON
@testable import ContentCollectionsCore
@testable import ContentCollectionsStorage

@Suite struct CC03OwnershipTests {
    @Test func CC03_007_actualSharedSiblingRootAndFullDebitSchedule() throws {
        let root = try CC03.root(), a = try root.child([:]), b = try root.child([:])
        let first = try _SCCVCodec(budget: a), second = try _SCCVCodec(budget: b)
        var stages: [[String: Any]] = []
        first._probe = { [weak first] event in
            if case .jsonAdmitted = event {
                var stage = CC03.snapshot(root)
                stage["nativeLimits"] = Dictionary(uniqueKeysWithValues: JSONResourceMetric.allCases.map { ($0.rawValue,first!._lastNativeLimits![$0]) })
                stages.append(stage)
            }
            if case .jsonReturned = event { stages.append(CC03.snapshot(root)) }
            if event == .cryptoAdmitted { stages.append(CC03.snapshot(root)) }
        }
        let one = try first.encode(.null), before = root.snapshot()
        #expect(before.spent[.workUnits] == 65937); #expect(before.spent[.numericWorkUnits] == 4096)
        #expect(stages.count == 3); #expect(stages[0]["workPending"] as? UInt64 == 65536)
        #expect(stages[1]["workPending"] as? UInt64 == 65536); #expect(stages[2]["workPending"] as? UInt64 == 384)
        let two = try second.encode(.null)
        #expect(root.snapshot().spent[.workUnits] == 131872)
        #expect(root.snapshot().spent[.numericWorkUnits] == 8192)
        #expect(root.snapshot().pending[.workUnits] == 0)
        #expect(a.snapshot().spent[.workUnits] == 65935 && b.snapshot().spent[.workUnits] == 65935)
        #expect(root.snapshot().spent[.operations,default:0] >= 2) // two admitted controllers
        #expect(root.snapshot().spent[.sourceBytes,default:0] == 0)
        #expect(root.snapshot().spent[.artifactBytesWritten,default:0] == 0)
        #expect(root.snapshot().spent[.deliveredBytes,default:0] == 0)
        #expect(root.snapshot().spent[.outputBytes,default:0] == 0)
        try CC03.emit("CC03_BUDGET_SHARED",["stages":stages,"afterTwo":CC03.snapshot(root),"jsonWorkPerCall":65536,"jsonNumericPerCall":4096,"rawCryptoCost":384])
        withExtendedLifetime((one,two)) {}
    }
    @Test func CC03_008_atomicAncestorClampPendingAndIdempotentFullConsume() throws {
        let root = try CC03.root([.workUnits:102,.numericWorkUnits:100,.retainedBytes:16484])
        let a = try root.child([:]), b = try root.child([:])
        let first = try a.admitUnreportedCall(work:90,numeric:60,live:60)
        let second = try b.admitUnreportedCall(work:90,numeric:60,live:60)
        #expect(first.work == 90 && first.numeric == 60 && first.live == 60)
        #expect(second.work == 10 && second.numeric == 40 && second.live == 40)
        let pending = CC03.snapshot(root)
        #expect(root.snapshot().pending[.workUnits] == 100); #expect(root.snapshot().spent[.workUnits,default:0] == 2)
        _ = try CC03.failure(.limitExceeded) { _ = try root.admitUnreportedCall(work:1,numeric:1,live:1) }
        #expect(root.snapshot().pending[.workUnits] == 100); #expect(root.snapshot().live[.retainedBytes] == 16484)
        first.allowance.consumeRemaining(); first.allowance.consumeRemaining(); second.allowance.close(); second.allowance.close()
        #expect(root.snapshot().spent[.workUnits] == 102); #expect(root.snapshot().spent[.numericWorkUnits] == 100)
        #expect(root.snapshot().pending[.workUnits] == 0)
        root.close(); first.retention.release(); first.retention.release(); second.retention.release(); second.retention.release()
        #expect(root.snapshot().live[.retainedBytes] == 16384); #expect(root.snapshot().spent[.workUnits] == 102)
        try CC03.emit("CC03_ESCROW_ATOMIC",["pending":pending,"final":CC03.snapshot(root)])
    }
    @Test func CC03_009_concurrentAdmissionClampsCompleteAncestorTuple() throws {
        let root = try CC03.root([.workUnits:100,.numericWorkUnits:100,.retainedBytes:100])
        let admitted = Mutex<[_ContentUnreportedCall]>([]), errors = Mutex<Int>(0), group = DispatchGroup()
        let start = DispatchSemaphore(value: 0)
        for _ in 0..<2 {
            // Dedicated threads keep this concurrency check runnable while
            // other tests occupy the shared cooperative/global worker pool.
            group.enter(); Thread.detachNewThread {
                defer { group.leave() }
                #expect(start.wait(timeout: .now() + 10) == .success)
                do { let call = try root.admitUnreportedCall(work:80,numeric:50,live:70); admitted.withLock { $0.append(call) } }
                catch { errors.withLock { $0 += 1 } }
            }
        }
        start.signal(); start.signal(); #expect(group.wait(timeout: .now() + 10) == .success)
        #expect(errors.withLock { $0 } == 0)
        #expect(root.snapshot().pending[.workUnits] == 100); #expect(root.snapshot().pending[.numericWorkUnits] == 100)
        #expect(root.snapshot().live[.retainedBytes] == 100)
        admitted.withLock { calls in for call in calls { call.allowance.close(); call.retention.release() }; calls.removeAll() }
        #expect(root.snapshot().spent[.workUnits] == 100); #expect(root.snapshot().live[.retainedBytes] == 0)
        try CC03.emit("CC03_ESCROW_CONCURRENT",["snapshot":CC03.snapshot(root)])
    }
    @Test func CC03_010_actualJSONFailureAndNoncanonicalValidationFullDebit() throws {
        for (token, expectedCalls) in [("01",1),("1.0",2)] {
            let root = try CC03.root(), codec = try _SCCVCodec(budget: root)
            var calls: [String] = []
            codec._probe = { event in if case .jsonEntered(let kind) = event { calls.append(kind.rawValue) } }
            let frame = CC03.bytes("53434356000103") + (0..<8).reversed().map { UInt8(truncatingIfNeeded: UInt64(token.utf8.count) >> ($0 * 8)) } + Array(token.utf8)
            _ = try CC03.failure(.artifactEncodingInvalid) { _ = try codec.decode(frame) }
            #expect(calls.count == expectedCalls)
            #expect(root.snapshot().spent[.numericWorkUnits] == UInt64(expectedCalls * 4096))
            #expect(root.snapshot().spent[.workUnits,default:0] >= UInt64(expectedCalls * 65536))
            #expect(root.snapshot().pending[.workUnits] == 0); #expect(root.snapshot().live[.retainedBytes] == 0)
            let spent = root.snapshot().spent
            _ = try CC03.failure(.artifactEncodingInvalid) { _ = try codec.decode(frame) }
            #expect(root.snapshot().spent == spent)
            try CC03.emit("CC03_JSON_FAILURE_\(expectedCalls)",["calls":calls,"snapshot":CC03.snapshot(root)])
        }
        var limits = _SCCVLimits(); limits.numberDigits = 0
        let root = try CC03.root(), codec = try _SCCVCodec(budget: root,limits:limits)
        let error = try CC03.failure(.limitExceeded) { _ = try codec.decode(CC03.bytes("53434356000103000000000000000131")) }
        #expect(error.category == .resource); #expect(error.resource?.metric == "numberDigits")
        #expect(root.snapshot().spent[.numericWorkUnits] == 4096)
        try CC03.emit("CC03_JSON_RESOURCE_PRESERVED",["code":error.code.rawValue,"category":error.category.rawValue,"metric":error.resource!.metric,"snapshot":CC03.snapshot(root)])
    }
    @Test func CC03_011_exactWorkNumericLiveAndPrecallDenial() throws {
        let null = CC03.bytes("53434356000100")
        let template = try _SCCVCodec(budget: CC03.root()), region = template.regionBytes
        let workMinimum: UInt64 = _ContentJSONEngineProfile.selected == .legacy ? 9 : 59
        let nativeLive: UInt64 = _ContentJSONEngineProfile.selected == .legacy ? 32 : 456
        for (work,numeric,live,passes) in [(workMinimum,UInt64(1),region+nativeLive,true),(workMinimum-1,1,region+nativeLive,false),(0,1,region+nativeLive,false),(workMinimum,0,region+nativeLive,false),(workMinimum,1,region+nativeLive-1,false),(workMinimum,1,region-1,false)] {
            let root = try CC03.root([.workUnits:work,.numericWorkUnits:numeric,.retainedBytes:live]), codec = try _SCCVCodec(budget:root)
            var calls = 0
            codec._probe = { if case .jsonEntered = $0 { calls += 1 } }
            if passes {
                let result = try codec.decode(null)
                #expect(result.value == .null); #expect(calls == 1)
                #expect(root.snapshot().spent[.workUnits] == workMinimum); #expect(root.snapshot().spent[.numericWorkUnits] == 1)
                #expect(root.snapshot().live[.retainedBytes] == region)
                withExtendedLifetime(result) {}
            } else {
                _ = try CC03.failure(.limitExceeded) { _ = try codec.decode(null) }
                #expect(root.snapshot().live[.retainedBytes,default:0] == 0)
                if work < workMinimum || numeric == 0 || live < region { #expect(calls == 0) }
            }
            try CC03.emit("CC03_SHARED_CAP_\(work)_\(numeric)_\(live)",["accepted":passes,"actualCalls":calls,"snapshot":CC03.snapshot(root),"effectiveNativeLimits":codec._lastNativeLimits.map { options in Dictionary(uniqueKeysWithValues: JSONResourceMetric.allCases.map { ($0.rawValue,options[$0]) }) } as Any? ?? NSNull()])
        }
    }
    @Test func CC03_012_outputBundlesRetainLeaseAfterCloseAndAliases() throws {
        let root = try CC03.root(), child = try root.child([:]), codec = try _SCCVCodec(budget: child)
        var encoded: _SCCVEncoded? = try codec.encode(.string("retained-owned-value"))
        var wireAlias: _SCCVBytes? = encoded!.wire, blobAlias: _SCCVBlob? = encoded!.blob
        var decoded: _SCCVDecoded? = try codec.decode(encoded!.wire.bytes), decodedAlias = decoded
        var borrowedCopy: JSON? = decoded!.value // Keep decodedAlias until this copy is released.
        var borrowedBytes: [UInt8]? = wireAlias!.bytes
        let live = root.snapshot().live[.retainedBytes]!, spent = root.snapshot().spent
        root.close(); child.close()
        encoded = nil; decoded = nil
        #expect(root.snapshot().live[.retainedBytes] == live)
        #expect(wireAlias!.bytes.count == 35); #expect(blobAlias!.id.description.hasPrefix("sha256:")); #expect(borrowedCopy == .string("retained-owned-value"))
        #expect(borrowedBytes?.count == 35)
        borrowedCopy = nil; borrowedBytes = nil // Release extracted aliases before their accounting bundles.
        wireAlias = nil; blobAlias = nil
        #expect(root.snapshot().live[.retainedBytes] == codec.regionBytes + 8192)
        withExtendedLifetime(decodedAlias) {}; decodedAlias = nil; decodedAlias = nil
        // The still-live codec/child own their controller; all payload is gone.
        #expect(root.snapshot().live[.retainedBytes] == 8192); #expect(root.snapshot().spent == spent)
        try CC03.emit("CC03_OWNER_LIFETIME",["liveBeforeClose":live,"final":CC03.snapshot(root),"protocol":"retain bundle for all extracted copyable JSON/byte aliases; not type-enforced"])
    }
    @Test func CC03_013_cryptoSuccessDenialFailureAndResultCancellationActualSnapshots() throws {
        let source = try CC03.root(), sourceCodec = try _SCCVCodec(budget: source)
        let input = try sourceCodec.encode(.null)
        for mode in ["success","precall","mid","result"] {
            // The separately owned fixture input stays retained/accounted at source
            // for this borrowed synchronous call; new root owns context/result only.
            let root = try CC03.root(mode == "precall" ? [.workUnits:383] : [:]), codec = try _SCCVCodec(budget:root)
            var reached: [String] = [], snapshots: [[String:Any]] = []
            codec._probe = { event in
                if event == .cryptoAdmitted { reached.append("admitted"); snapshots.append(CC03.snapshot(root)) }
                if event == .cryptoBytes { reached.append("bytes"); if mode == "mid" { root.observe(.sourceDataRejected) } }
                if event == .cryptoResult { reached.append("result"); snapshots.append(CC03.snapshot(root)); if mode == "result" { root.observe(.cancelled) } }
            }
            if mode == "success" {
                let blob = try codec.rawBlob(input.wire); #expect(blob.id == input.blob.id)
                #expect(root.snapshot().spent[.workUnits] == 391); #expect(root.snapshot().live[.retainedBytes] == 64)
                withExtendedLifetime(blob) {}
            } else {
                _ = try CC03.failure(mode == "precall" ? .limitExceeded : mode == "mid" ? .sourceDataRejected : .cancelled) { _ = try codec.rawBlob(input.wire) }
                #expect(root.snapshot().live[.retainedBytes,default:0] == 0)
                if mode == "precall" { #expect(reached.isEmpty); #expect(root.snapshot().spent[.workUnits,default:0] == 0) }
                else { #expect(root.snapshot().spent[.workUnits] == 391) }
            }
            #expect(root.snapshot().pending[.workUnits,default:0] == 0)
            try CC03.emit("CC03_CRYPTO_OWNER_" + mode,["reached":reached,"stages":snapshots,"final":CC03.snapshot(root),"borrowedInputRetainedAtItsRealOwner":true])
        }
        withExtendedLifetime(input) {}
    }
    @Test func CC03_017_multichunkOwnerHashAndSecondChunkCancellation() throws {
        let fixture = try CC03.fixture("owner-chunk-v1.json"), text = fixture["text"] as! String
        let expected = CC03.bytes(fixture["expectedWireHex"] as! String)
        for cancel in [false,true] {
            let root = try CC03.root(), codec = try _SCCVCodec(budget:root)
            var chunks: [UInt64] = [], stages: [[String:Any]] = []
            codec._probe = { [weak codec] event in
                if event == .cryptoBytes {
                    chunks.append(codec!._lastCryptoChunkBytes!); stages.append(CC03.snapshot(root))
                    if cancel && chunks.count == 2 { root.observe(.cancelled) }
                }
            }
            if cancel {
                _ = try CC03.failure(.cancelled) { _ = try codec.encode(.string(text)) }
                #expect(chunks == [1024,1024]); #expect(root.snapshot().spent[.workUnits] == 72342)
                #expect(root.snapshot().live[.retainedBytes] == 0)
            } else {
                let encoded = try codec.encode(.string(text))
                #expect(encoded.wire.bytes == expected)
                #expect(encoded.blob.id.description == "sha256:" + (fixture["expectedRawSHA256"] as! String))
                #expect(chunks == [1024,1024,18]); #expect(root.snapshot().spent[.workUnits] == 72360)
                let decoded = try codec.decode(expected)
                #expect(decoded.value == .string(text)); withExtendedLifetime(encoded) {}
            }
            #expect(stages.allSatisfy { $0["workPending"] as? UInt64 == 640 })
            #expect(root.snapshot().pending[.workUnits] == 0)
            try CC03.emit("CC03_OWNER_CHUNKS_\(cancel)",["chunks":chunks,"stages":stages,"final":CC03.snapshot(root),"opaqueFullDebit":640,"expectedRawSHA256":fixture["expectedRawSHA256"]!])
        }
    }
    @Test func CC03_014_cancelEntryWorkSiblingCryptoAndResultFirstCause() throws {
        for boundary in [_SCCVEvent.entry,.work,.jsonAdmitted(.admission),.jsonReturned(.admission),.cryptoBegin,.cryptoBytes,.cryptoUpdated,.cryptoFinalize,.cryptoResult] {
            let root = try CC03.root(); var limits = _SCCVLimits(); limits.quantum = 1
            let codec = try _SCCVCodec(budget:root,limits:limits); var reached = false
            codec._probe = { event in if event == boundary && !reached { reached = true; root.observe(.cancelled) } }
            _ = try CC03.failure(.cancelled) { _ = try codec.encode(.string("cancel-sentinel-secret")) }
            #expect(reached); #expect(root.snapshot().live[.retainedBytes,default:0] == 0)
            #expect(root.snapshot().pending[.workUnits,default:0] == 0)
            let first = root.snapshot().primary; root.observe(.sourceDataRejected)
            #expect(root.snapshot().primary == first)
            #expect(first?.code.messageReference == "scc.error.cancelled")
            try CC03.emit("CC03_CANCEL_" + String(describing: boundary),["snapshot":CC03.snapshot(root)])
        }
        let now = ContinuousClock.now, root = try CC03.root(start: now), codec = try _SCCVCodec(budget:root)
        codec._probe = { if $0 == .cryptoResult { try? root.checkpoint(at: now.advanced(by:.milliseconds(300000))) } }
        _ = try CC03.failure(.deadlineExceeded) { _ = try codec.encode(.null) }
        #expect(root.snapshot().live[.retainedBytes,default:0] == 0)
        let expired = try CC03.root(start: now.advanced(by:.milliseconds(-300001)))
        _ = try CC03.failure(.deadlineExceeded) { _ = try _SCCVCodec(budget:expired).decode([0]) }
        #expect(expired.snapshot().spent.isEmpty)
        try CC03.emit("CC03_DEADLINE",["atResult":CC03.snapshot(root),"entry":CC03.snapshot(expired)])
    }
    @Test func CC03_015_actualSiblingSeesTaskCancellationAndFullFailureDebit() async throws {
        let result = try await Task { () throws -> Bool in
            let root = try CC03.root(), codec = try _SCCVCodec(budget:root)
            var entered = false
            codec._probe = { if $0 == .jsonEntered(.numberParse) { entered = true; withUnsafeCurrentTask { $0?.cancel() } } }
            _ = try CC03.failure(.cancelled) { _ = try codec.decode(CC03.bytes("53434356000103000000000000000131")) }
            #expect(entered); #expect(root.snapshot().spent[.numericWorkUnits] == 4096)
            #expect(root.snapshot().spent[.workUnits,default:0] >= 65536)
            #expect(root.snapshot().pending[.workUnits] == 0); #expect(root.snapshot().live[.retainedBytes] == 0)
            try CC03.emit("CC03_NATIVE_CANCEL",["actualMethod":"JSONNumber.init(parsing:limits:)","snapshot":CC03.snapshot(root)])
            return entered
        }.value
        #expect(result)
    }
}
