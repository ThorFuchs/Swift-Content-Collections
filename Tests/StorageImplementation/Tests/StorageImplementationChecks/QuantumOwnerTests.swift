import Testing
import JSON
import Foundation
@testable import _ContentDigestSupport
@testable import ContentCollectionsCore
@testable import ContentCollectionsStorage

private func quantumOwnerRoot(_ quantum: UInt64) throws -> _ContentBudgetLedger {
    let defaults = ContentOperationalPolicy.defaults(for:.build)
    return _ContentBudgetLedger(policy:try .init(caps:defaults.caps,deadlineMilliseconds:300000,cancellationQuantum:quantum),phase:.verification)
}
@Suite(.serialized) struct QuantumOwnerContracts {
    @Test func M0_STORAGE_001_actualJSONAndRawCryptoHonorEffectiveMinimum() throws {
        let vector = try #require(CC03.vectors().first { $0.0 == "W-object-ab" })
        for quantum: UInt64 in [1,13,1024] {
            let root=try quantumOwnerRoot(quantum),codec=try _SCCVCodec(budget:root)
            var options:[UInt64]=[],chunks:[UInt64]=[]
            codec._probe = { [weak codec] event in
                guard let codec else { return }
                if case .jsonEntered = event { options.append(codec._lastNativeLimits![.cancellationQuantum]) }
                if event == .cryptoBytes { chunks.append(codec._lastCryptoChunkBytes!) }
            }
            let result=try codec.encode(CC03.parsed(vector.1))
            #expect(result.wire.bytes == vector.2); #expect(result.blob.id.description == "sha256:"+vector.3)
            #expect(!options.isEmpty && options.allSatisfy { $0 == quantum })
            #expect(!chunks.isEmpty && chunks.allSatisfy { $0 <= quantum })
            #expect(chunks.reduce(0,+) == UInt64(vector.2.count))
            try CC04.emit("M0_JSON_CRYPTO_\(quantum)",["nativeQuanta":options,"cryptoChunks":chunks,"wireHex":CC03.hex(result.wire.bytes),"blob":result.blob.id.description,"snapshot":CC03.snapshot(root)])
        }
        let root=try quantumOwnerRoot(17);var limits=_SCCVLimits();limits.quantum=3
        let codec=try _SCCVCodec(budget:root,limits:limits)
        _=try codec.encode(.null)
        #expect(codec.quantum == 3);#expect(codec._lastNativeLimits?[.cancellationQuantum] == 3)
    }
    @Test func M0_STORAGE_002_nondividingQuantumAcrossLeafBoundaryKeepsIDsAndFullDebit() throws {
        let rows=try CC03.fixture("byte-tree-vectors-v1.json")["streamedCases"] as! [[String:Any]]
        let expected=try #require(rows.first { ($0["totalLength"] as? NSNumber)?.uint64Value == 65537 })
        for quantum: UInt64 in [1,13,1024] {
            let root=try quantumOwnerRoot(quantum),owner=try _SCCKOwner(budget:root),stage=CC04Stage()
            var updates=0,total:UInt64=0,maximum:UInt64=0,cost:UInt64=0,rawCompletions=0
            owner._probe = { [weak owner] event in
                guard let owner else {return}
                if event == .rawBegin {
                    #expect(owner._lastDigestChunkBytes == quantum)
                    updates=0;total=0;maximum=0;cost=owner._lastDigestCallWork!
                }
                if event == .rawBytes {
                    let bytes=owner._lastDigestByteCount!;updates += 1;total += bytes;maximum=max(maximum,bytes)
                    #expect(bytes <= quantum)
                }
                if event == .rawResult {
                    #expect(total == 65537);#expect(maximum <= quantum)
                    #expect(cost == 256 + UInt64(updates)*128)
                    if quantum == 13 {#expect(updates == 5043)}
                    rawCompletions += 1
                }
            }
            let layout=try CC04.make(65537,split:1009,owner:owner,stage:stage)
            #expect(layout.anchor.root.description == expected["rootID"] as! String)
            #expect(layout.anchor.blob.description == expected["rawBlobID"] as! String)
            let full=try _SCCKVerifier(owner:owner,source:stage).prepare(layout.anchor,offset:0,length:65537,full:true)
            #expect(full.fullRawVerified && full.bytes == CC04.pattern(0,65537));#expect(rawCompletions == 2)
            try CC04.emit("M0_LEAF_QUANTUM_\(quantum)",["rawUpdates":updates,"rawCost":cost,"maximumChunk":maximum,"root":layout.anchor.root.description,"blob":layout.anchor.blob.description])
        }
    }
    @Test func M0_STORAGE_003_artifactRecordHashesSplitActualHeadersAndKeepRevision() throws {
        let descriptor=(try CC07.fixture()["descriptorOnly"] as! [[String:Any]])[0]
        let expected=descriptor["record"] as! [String:Any]
        for quantum: UInt64 in [1,13,1024] {
            let root=try quantumOwnerRoot(quantum),codec=try _SCCArtifactRecordCodec(owner:.init(budget:root))
            var updates=0,total:UInt64=0,maximum:UInt64=0
            codec._probe = { event in
                if case .hashBytes(let n)=event {total += n;maximum=max(maximum,n);if n>0 {updates += 1}}
            }
            let result=try codec.decode(CC03.bytes(expected["wireHex"] as! String),claimed:CC07.revision(expected["artifactRevision"] as! String))
            try CC07.assertRecord(result,expected)
            #expect(codec._hashLimits?.chunkBytes == Int(quantum));#expect(maximum <= quantum)
            #expect(total == UInt64(result.wire.bytes.count)+52)
            #expect(codec._hashWork == 256 + UInt64(updates)*128)
            try CC07.emit("M0_RECORD_QUANTUM_\(quantum)",["updates":updates,"framedBytes":total,"maximumChunk":maximum,"cost":codec._hashWork,"revision":result.revision.description])
        }
    }
    @Test func M0_STORAGE_004_ownerWorkAndComparisonsStopAtTightQuantum() throws {
        let root=try quantumOwnerRoot(3),owner=try _SCCKOwner(budget:root)
        var reached=false
        owner._probe = { if $0 == .work {reached=true;root.observe(.cancelled)} }
        _=try CC03.failure(.cancelled) {try owner.work(17)}
        #expect(reached);#expect(root.snapshot().spent[.workUnits] == 3)
        let other=try quantumOwnerRoot(3),table=try _SCCTOwner(budget:other)
        table.physical._probe = { if $0 == .work {other.observe(.sourceDataRejected)} }
        _=try CC03.failure(.sourceDataRejected) {_=try table.compare(Array(repeating:1,count:100),Array(repeating:1,count:100))}
        #expect(other.snapshot().spent[.workUnits] == 3)
        let valueRoot=try quantumOwnerRoot(3),codec=try _SCCVCodec(budget:valueRoot)
        codec._probe = { if $0 == .work {valueRoot.observe(.cancelled)} }
        _=try CC03.failure(.cancelled) {try codec.work(17)}
        #expect(valueRoot.snapshot().spent[.workUnits] == 3)
    }
    @Test func M0_STORAGE_005_tightCryptoCancellationKeepsFullAllowanceAndInputOwner() throws {
        let root=try quantumOwnerRoot(1),codec=try _SCCVCodec(budget:root)
        var input:_SCCVBytes?=_SCCVBytes([1,2,3,4],region:try root.reserve(.retainedBytes,amount:4))
        var chunks=0
        codec._probe = { if $0 == .cryptoBytes {chunks += 1;if chunks==2 {root.observe(.cancelled)}} }
        _=try CC03.failure(.cancelled) {_=try codec.rawBlob(input!)}
        #expect(chunks == 2);#expect(root.snapshot().spent[.workUnits] == 770)
        #expect(root.snapshot().pending[.workUnits] == 0);#expect(root.snapshot().live[.retainedBytes] == 4)
        input=nil;#expect(root.snapshot().live[.retainedBytes] == 0)
    }
    @Test func M0_STORAGE_006_actualNumericSiblingCancellationKeepsLegacyDebit() async throws {
        let checked=try await Task { () throws -> Bool in
            let root=try quantumOwnerRoot(1),codec=try _SCCVCodec(budget:root)
            var before:UInt64=0,pending:UInt64=0,reached=false
            codec._probe = { event in
                if event == .jsonEntered(.numberParse) {
                    reached=true;before=root.snapshot().spent[.workUnits,default:0];pending=root.snapshot().pending[.workUnits,default:0]
                    withUnsafeCurrentTask {$0?.cancel()}
                }
            }
            _=try CC03.failure(.cancelled) {_=try codec.decode(CC03.bytes("53434356000103000000000000000131"))}
            #expect(reached && pending == 65536);#expect(codec._lastNativeLimits?[.cancellationQuantum] == 1)
            #expect(root.snapshot().spent[.workUnits] == before+65536)
            #expect(root.snapshot().spent[.numericWorkUnits] == 4096)
            #expect(root.snapshot().pending[.workUnits] == 0);#expect(root.snapshot().live[.retainedBytes] == 0)
            return true
        }.value
        #expect(checked)
    }
}
