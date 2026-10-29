import Testing
import JSON
import Foundation
@testable import ContentCollectionsCore
@testable import ContentCollectionsStorage

private enum ProducerFixture {
    static func pairs()throws->[[String:Any]]{try CC07.fixture()["pairs"] as! [[String:Any]]}
    static func pair(_ name:String="null")throws->[String:Any]{let all=try pairs();return try #require(all.first{$0["id"] as? String==name})}
    static func stored(_ fixture:[String:Any],engine:_SCCArtifactPairEngine,source:CC04Stage)throws->_SCCResidentArtifactRecords {
        let r=fixture["rootRecord"] as! [String:Any],d=fixture["directoryRecord"] as! [String:Any]
        return try engine.prepareResident(root:CC03.bytes(r["wireHex"] as! String),rootRevision:CC07.revision(r["artifactRevision"] as! String),directory:CC03.bytes(d["wireHex"] as! String),directoryRevision:CC07.revision(d["artifactRevision"] as! String),source:source)
    }
    static func identityStored(_ fixture:[String:Any],expected:_SCCIdentityRequest?=nil,engine:_SCCIdentityIndexEngine,source:CC04Stage)throws->_SCCResidentArtifactRecords {
        let pair=fixture["basePair"] as! [String:Any],r=pair["rootRecord"] as! [String:Any],d=pair["directoryRecord"] as! [String:Any],i=fixture["indexArtifact"] as! [String:Any]
        return try engine.prepareResident(expected ?? CC08.request(fixture),index:CC03.bytes(i["wireHex"] as! String),revision:CC07.revision(i["artifactRevision"] as! String),root:CC03.bytes(r["wireHex"] as! String),rootRevision:CC07.revision(r["artifactRevision"] as! String),directory:CC03.bytes(d["wireHex"] as! String),directoryRevision:CC07.revision(d["artifactRevision"] as! String),source:source)
    }
    static func record(_ record:ContentArtifactRecord,_ expected:[String:Any],budget:_ContentBudgetLedger)throws {
        #expect(record.revisionID.description==expected["artifactRevision"] as! String)
        let decoded=try _SCCArtifactRecordCodec(owner:.init(budget:budget)).decode(CC03.bytes(expected["wireHex"] as! String))
        #expect(record.blobID==decoded.descriptor.blob && record.byteLength==decoded.descriptor.length)
        #expect(record.dependencies.count==decoded.descriptor.dependencies.count)
        let json=try _SCCVCodec(budget:budget).decode(decoded.wire.bytes)
        guard case .object(let object)=json.value else {Issue.record("descriptor object missing");return}
        #expect(try JSONComparison.equals(record.context,object[2].value,limits:.balanced))
        for (actual,source) in zip(record.dependencies,decoded.descriptor.dependencies){#expect(actual.role.string.utf8.elementsEqual(source.role.utf8));#expect(actual.ordinal==source.ordinal && actual.revision==source.revision)}
    }
}

@Suite(.serialized) struct ResidentProducerContracts {
    @Test func F04_PRODUCER_001_allPairVectorsIssueExactResidentDescriptors()throws {
        for p in try ProducerFixture.pairs() {
            let (binding,stage)=try CC07.prepared(p["sourceFixtureID"] as! String)
            for stored in [false,true] {
                let b=try CC07.root(),engine=try CC07.engine(b)
                let records=try stored ? ProducerFixture.stored(p,engine:engine,source:stage) : engine.prepareResident(binding,source:stage)
                try ProducerFixture.record(records.root,p["rootRecord"] as! [String:Any],budget:CC07.root())
                try ProducerFixture.record(records.directory,p["directoryRecord"] as! [String:Any],budget:CC07.root())
                #expect(records.root.kind == .exactRoot && records.directory.kind == .semanticMetadata && records.identity == nil)
                #expect(records.root.dependencies[0].role == "valueIndex" && records.root.dependencies[0].ordinal==0)
                #expect(records.root.dependencies[0].revision==records.directory.revisionID)
                #expect(b.snapshot().live[.preparedHandles]==2)
                try CC07.emit("F04_RESIDENT_PAIR_\(p["id"]!)_\(stored)",["root":records.root.revisionID.description,"directory":records.directory.revisionID.description,"snapshot":CC03.snapshot(b)])
            }
        }
    }
    @Test func F04_PRODUCER_002_allIdentityVectorsUseExpectedTupleAndRealIssuer()throws {
        for c in try CC08.cases() {
            let (pair,stage)=try CC08.prepared(c)
            for stored in [false,true] {
                let b=try CC08.root(),engine=try CC08.engine(b)
                let records: _SCCResidentArtifactRecords
                if stored {records=try ProducerFixture.identityStored(c,engine:engine,source:stage)}
                else {let prepared=try engine.prepareResident(CC08.request(c),pair:pair,source:stage,stage:stage);records=try #require(prepared)}
                let identity=try #require(records.identity)
                try ProducerFixture.record(identity,c["indexArtifact"] as! [String:Any],budget:CC08.root())
                #expect(identity.kind == .identityIndex && identity.format == "scct-1")
                #expect(identity.dependencies.count==1 && identity.dependencies[0].role == "root" && identity.dependencies[0].ordinal==0 && identity.dependencies[0].revision==records.root.revisionID)
                #expect(records.root.dependencies[0].revision==records.directory.revisionID)
                #expect(b.snapshot().live[.preparedHandles]==3)
                try CC08.emit("F04_RESIDENT_IDENTITY_\(c["id"]!)_\(stored)",["identity":identity.revisionID.description,"root":records.root.revisionID.description,"snapshot":CC03.snapshot(b)])
            }
        }
    }
    @Test func F04_PRODUCER_003_admissionPrecedesFetchAndDeniesZeroHandles()throws {
        let p=try ProducerFixture.pair(),(_,stage)=try CC07.prepared("null")
        for metric in [ContentBudgetMetric.retainedBytes,.preparedHandles] {
            stage.fetched=[];let b=try CC07.root([metric:0]),engine=try CC07.engine(b)
            let failure=try CC03.failure(.limitExceeded){_=try ProducerFixture.stored(p,engine:engine,source:stage)}
            #expect(failure.resource?.metric==metric.rawValue && stage.fetched.isEmpty)
            #expect(b.snapshot().live[.retainedBytes,default:0]==0 && b.snapshot().live[.preparedHandles,default:0]==0)
        }
    }
    @Test func F04_PRODUCER_004_exactCohortReservationIsLiveAndNotAHeaderClaim()throws {
        let probe=try CC07.engine(CC07.root()),size=try probe.residentAdmission(records:2).retainedBytes
        #expect(size==2895872) // Closed v1 profile, independently recorded in the contract.
        let b=try CC07.root([.retainedBytes:size,.preparedHandles:2]),engine=try CC07.engine(b)
        var admission:_SCCArtifactResidentAdmission?=try engine.residentAdmission(records:2)
        #expect(admission?.retainedBytes==size);#expect(b.snapshot().live[.retainedBytes]==size && b.snapshot().live[.preparedHandles]==2)
        _=try CC03.failure(.limitExceeded){_=try b.reserve(.retainedBytes,amount:1)}
        withExtendedLifetime(admission){};admission=nil
        #expect(b.snapshot().live[.retainedBytes]==0 && b.snapshot().live[.preparedHandles]==0)
    }
    @Test func F04_PRODUCER_005_currentClosureCorruptionCannotIssueCoreMetadata()throws {
        let p=try ProducerFixture.pair(),(binding,stage)=try CC07.prepared("null"),b=try CC07.root(),engine=try CC07.engine(b)
        var reached=false
        stage.onFetch={_ in reached=true;#expect(b.snapshot().live[.preparedHandles]==2);#expect(b.snapshot().live[.retainedBytes,default:0]>128)}
        stage.objects[binding.root.root]=nil
        _=try CC03.failure(.artifactIntegrityFailure){_=try ProducerFixture.stored(p,engine:engine,source:stage)}
        #expect(reached && b.snapshot().primary?.code == .artifactIntegrityFailure)
        #expect(b.snapshot().live[.retainedBytes]==0 && b.snapshot().live[.preparedHandles]==0)
    }
    @Test func F04_PRODUCER_006_residentKeysUseActualNativeOptionsAndFailedFullDebit()async throws {
        let checked=try await Task{()throws->Bool in
            let p=try ProducerFixture.pair(),(_,stage)=try CC07.prepared("null")
            var caps=ContentOperationalPolicy.defaults(for:.build).caps;caps[.workUnits]=100000000000
            let b=_ContentBudgetLedger(policy:try .init(caps:caps,deadlineMilliseconds:300000,cancellationQuantum:1),phase:.reading),engine=try CC07.engine(b)
            var before:UInt64=0,work:UInt64=0,numeric:UInt64=0,reached=false
            var nativeOptions:[String:UInt64]=[:],admitted:[String:Any]=[:]
            engine._recordProbe={codec in codec.value._probe={[weak codec] event in
                guard let codec else{return}
                if case .jsonEntered(.residentKey)=event {
                    reached=true;let limits=codec.value._lastNativeLimits!
                    #expect(limits[.cancellationQuantum]==1 && limits[.keyBytes]==1024)
                    #expect(JSONResourceMetric.allCases.count==49)
                    nativeOptions=Dictionary(uniqueKeysWithValues:JSONResourceMetric.allCases.map{($0.rawValue,limits[$0])})
                    admitted=CC03.snapshot(b)
                    before=b.snapshot().spent[.workUnits,default:0];work=b.snapshot().pending[.workUnits,default:0];numeric=b.snapshot().pending[.numericWorkUnits,default:0]
                    withUnsafeCurrentTask{$0?.cancel()}
                }
            }}
            _=try CC03.failure(.cancelled){_=try ProducerFixture.stored(p,engine:engine,source:stage)}
            #expect(reached && work==65536 && numeric==4096)
            #expect(b.snapshot().spent[.workUnits]==before+work && b.snapshot().pending[.workUnits]==0)
            #expect(b.snapshot().live[.retainedBytes]==0 && b.snapshot().live[.preparedHandles]==0)
            try CC03.emit("F04_RESIDENT_KEY_CANCEL",["nativeOptions":nativeOptions,"admitted":admitted,"beforeWork":before,"allowanceWork":work,"allowanceNumeric":numeric,"result":CC03.snapshot(b)])
            return true
        }.value
        #expect(checked)
    }
    @Test func F04_PRODUCER_007_extractedSendableRecordOwnsWholeCohortAfterClose()async throws {
        let p=try ProducerFixture.pair(),(_,stage)=try CC07.prepared("null"),b=try CC07.root(),engine=try CC07.engine(b)
        var record:ContentArtifactRecord?
        do {let bundle=try ProducerFixture.stored(p,engine:engine,source:stage);record=bundle.root}
        engine.close();b.close()
        #expect(record?.dependencies.count==1 && b.snapshot().live[.preparedHandles]==2)
        do {
        let alias=try #require(record)
        let all=await withTaskGroup(of:Bool.self,returning:Bool.self){group in
            for _ in 0..<8 {group.addTask{alias.kind == .exactRoot && alias.dependencies[0].role == "valueIndex"}}
            var result=true;for await value in group{result = result && value};return result
        }
        #expect(all);withExtendedLifetime(record){};record=nil
        // The independent alias still owns both descriptor reservations.
        #expect(b.snapshot().live[.preparedHandles]==2)
        withExtendedLifetime(alias){}
        }
        #expect(b.snapshot().live[.preparedHandles]==0 && b.snapshot().live[.retainedBytes]==0)
    }
    @Test func F04_PRODUCER_008_finalRevocationDropsAllPartialCarriers()throws {
        let p=try ProducerFixture.pair(),(_,stage)=try CC07.prepared("null"),b=try CC07.root(),engine=try CC07.engine(b)
        var reached=false
        engine._probe={[weak engine] event in if case .result=event {reached=true;engine?.close()}}
        _=try CC03.failure(.preparationClosed){_=try ProducerFixture.stored(p,engine:engine,source:stage)}
        #expect(reached && b.snapshot().spent[.deliveredBytes,default:0]>0)
        #expect(b.snapshot().live[.retainedBytes]==0 && b.snapshot().live[.preparedHandles]==0)
    }
    @Test func F04_PRODUCER_009_siblingsShareHandleAdmissionAndRetainedAncestry()throws {
        let p=try ProducerFixture.pair(),(_,stage)=try CC07.prepared("null"),parent=try CC07.root([.preparedHandles:3]),a=try parent.child([:]),b=try parent.child([:])
        var first:ContentArtifactRecord?
        do {let result=try ProducerFixture.stored(p,engine:CC07.engine(a),source:stage);first=result.root}
        stage.fetched=[]
        let failure=try CC03.failure(.limitExceeded){_=try ProducerFixture.stored(p,engine:CC07.engine(b),source:stage)}
        #expect(failure.resource?.metric==ContentBudgetMetric.preparedHandles.rawValue && stage.fetched.isEmpty)
        #expect(parent.snapshot().live[.preparedHandles]==2)
        parent.close();a.close();b.close();#expect(first?.kind == .exactRoot)
        withExtendedLifetime(first){};first=nil
        #expect(parent.snapshot().live[.preparedHandles]==0)
        #expect(parent.snapshot().live[.retainedBytes]==16384)
    }
    @Test func F04_PRODUCER_010_foreignExpectedGenerationCannotIssueIdentityCarrier()throws {
        let foreign=try CC08.caseNamed("other-generation"),expected=try CC08.request(CC08.caseNamed("required-exact-order")),(_,stage)=try CC08.prepared(foreign),b=try CC08.root(),engine=try CC08.engine(b)
        _=try CC03.failure(.generationMismatch){_=try ProducerFixture.identityStored(foreign,expected:expected,engine:engine,source:stage)}
        #expect(stage.fetched.isEmpty && b.snapshot().primary?.code == .generationMismatch)
        #expect(b.snapshot().live[.retainedBytes]==0 && b.snapshot().live[.preparedHandles]==0)
    }
    @Test func F04_PRODUCER_011_noneDocumentsAndOriginKeepTheirSeparateDispositions()throws {
        let c=try CC08.caseNamed("required-empty"),(pair,stage)=try CC08.prepared(c),request=try CC08.request(c)
        stage.objects=[:];stage.fetched=[]
        let none=_SCCIdentityRequest(generation:request.generation,collection:request.collection,rootMode:.document,policy:.none)
        let b=try CC08.root([.preparedHandles:0]),engine=try CC08.engine(b)
        #expect(try engine.prepareResident(none,pair:pair,source:stage,stage:stage)==nil)
        #expect(stage.fetched.isEmpty && b.snapshot().live[.preparedHandles,default:0]==0)
        for origin in [false,true] {
            let other=try CC08.root(),e=try CC08.engine(other)
            let bad=_SCCIdentityRequest(generation:request.generation,collection:request.collection,rootMode:.document,policy:origin ? .origin:request.policy)
            _=try CC03.failure(origin ? .unsupportedRequiredProfile:.wrongRootMode){_=try e.prepareResident(bad,pair:pair,source:stage,stage:stage)}
            #expect(stage.fetched.isEmpty && other.snapshot().live[.preparedHandles,default:0]==0)
        }
    }
    @Test func F04_PRODUCER_012_smallStoredPairFitsStockReadPolicy()throws {
        let p=try ProducerFixture.pair(),(_,stage)=try CC07.prepared("null")
        let b=_ContentBudgetLedger(policy:.defaults(for:.read),phase:.reading),engine=try CC07.engine(b)
        var record:ContentArtifactRecord?
        do {let result=try ProducerFixture.stored(p,engine:engine,source:stage);record=result.directory}
        #expect(b.snapshot().primary==nil && b.snapshot().live[.preparedHandles]==2)
        b.close();#expect(record?.format == "scct-1")
        withExtendedLifetime(record){};record=nil
        #expect(b.snapshot().live[.retainedBytes]==0 && b.snapshot().live[.preparedHandles]==0)
    }
    @Test func F04_PRODUCER_013_reentryAtActualResidentKeyCannotIssuePartialRecords()throws {
        let p=try ProducerFixture.pair(),(_,stage)=try CC07.prepared("null"),b=try CC07.root(),engine=try CC07.engine(b)
        var reached=false
        engine._recordProbe={[weak engine] codec in codec.value._probe={[weak engine] event in
            guard let engine else{return}
            if case .jsonEntered(.residentKey)=event {
                reached=true
                do {_=try ProducerFixture.stored(p,engine:engine,source:stage);Issue.record("reentry issued records")}
                catch let f as ContentFailure {#expect(f.code == .accountingFailure)}
                catch {Issue.record("unexpected reentry failure")}
            }
        }}
        _=try CC03.failure(.accountingFailure){_=try ProducerFixture.stored(p,engine:engine,source:stage)}
        #expect(reached && b.snapshot().primary?.code == .accountingFailure)
        #expect(b.snapshot().live[.retainedBytes]==0 && b.snapshot().live[.preparedHandles]==0)
    }
    @Test func F04_PRODUCER_014_deliveredCapFailureDropsCompletedButUnpublishedCohort()throws {
        let p=try ProducerFixture.pair(),(_,stage)=try CC07.prepared("null"),b=try CC07.root([.deliveredBytes:0]),engine=try CC07.engine(b)
        let f=try CC03.failure(.limitExceeded){_=try ProducerFixture.stored(p,engine:engine,source:stage)}
        #expect(f.resource?.metric==ContentBudgetMetric.deliveredBytes.rawValue)
        #expect(!stage.fetched.isEmpty && b.snapshot().spent[.workUnits,default:0]>0)
        #expect(b.snapshot().spent[.deliveredBytes,default:0]==0)
        #expect(b.snapshot().live[.retainedBytes]==0 && b.snapshot().live[.preparedHandles]==0)
    }

}
