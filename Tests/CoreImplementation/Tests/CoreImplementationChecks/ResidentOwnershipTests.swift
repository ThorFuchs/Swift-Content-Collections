import Testing
import JSON
import Synchronization
@testable import ContentCollectionsCore

// Actual root carrier/handoff fixtures. No accepted Storage/Compiler generation,
// physical closure, durable pin, sealer or activation service is created here.
private enum ResidentFixture {
    static func ledger() throws -> _ContentBudgetLedger {
        _ContentBudgetLedger(policy: .defaults(for: .read), phase: .reading)
    }
    static func hasNull(_ value: JSON?) -> Bool {
        guard case .object(let object)? = value else { return false }; return object["nil"] == .null
    }
    static func revision() throws -> ContentRevisionID { try .init(verifiedBytes: Array(repeating: 1, count: 32)) }
    static func generation() throws -> ContentGenerationID { try .init(verifiedBytes: Array(repeating: 2, count: 16)) }
    static func store() throws -> ContentStoreID { try .init(verifiedBytes: Array(repeating: 3, count: 16)) }
    static func descriptor() throws -> ContentDescriptor {
        let r=try revision()
        return .init(id:.init(generationID:try generation(),ordinal:0),schemaIdentity:.init(documentRevision:r,registryRevision:r,profileRevision:r),schemaAuthority:.authored,variantRevision:r,semanticPlanRevision:r,title:"exact",description:"",titleOrigins:[],descriptionOrigins:[],requiredInParent:.notApplicable,allowsNull:.known(true),annotations:[:])
    }
    static func record(_ budget: _ContentBudgetLedger, lifetime: _ContentLifetime,
                       dependencies: [ContentArtifactRecord.Dependency] = []) throws -> ContentArtifactRecord {
        let call=try budget.beginAllowance([.workUnits:65536,.numericWorkUnits:4096])
        var options=JSONLimits.balanced;options[.retainedBytes]=65536
        let context=try call.parseJSON(Array(#"{"spelling":"e\u0301","nil":null}"#.utf8),limits:options)
        return try .init(verifiedRevision:revision(),blobID:.init(verifiedBytes:Array(repeating:4,count:32)),kind:.exactRoot,format:"sccv-1",byteLength:0,context:context.value,dependencies:dependencies,retention:context.retention,lifetime:lifetime,budget:budget)
    }
    static func manifest(_ budget: _ContentBudgetLedger, lifetime: _ContentLifetime,
                         artifacts: [ContentArtifactRecord] = [], lease: ContentBudgetLease? = nil) throws -> ContentGenerationManifest {
        let r=try revision()
        return try .init(verifiedStoreID:store(),scopeID:.init(exact:"s"),generationID:generation(),buildID:.init(verifiedBytes:Array(repeating:5,count:16)),planRevision:r,planArtifact:r,expectedActive:.init(storeID:store(),scopeID:.init(exact:"s"),selectionEpoch:0,generationID:nil,authorityRevision:r),engineProfiles:[],durabilityProfile:.init(kind:.processResident,backendProfileRevision:r),targets:[],removedCollections:[],views:[],productCatalog:r,sourceEvidence:r,stageEvidence:r,dependencyLedger:r,authorityTransition:r,acceptancePolicy:r,artifacts:artifacts,retention:lease ?? budget.reserve(.retainedBytes,amount:4096),lifetime:lifetime,budget:budget)
    }
}

@Suite struct ResidentOwnershipContracts {
    @Test func F04_CORE_001_transferProtectsLiveCarrierFromOldReleaseAlias() throws {
        let b=try ResidentFixture.ledger(),lease=try b.reserve(.retainedBytes,amount:128),released=Mutex(0)
        var region:_ContentResidentRegion?=try .init(lease:lease,lifetime:.init{released.withLock{$0 += 1}},budget:b)
        lease.release();lease.release();b.close()
        #expect(b.snapshot().live[.retainedBytes]==128);#expect(released.withLock{$0}==0)
        withExtendedLifetime(region){};region=nil
        #expect(b.snapshot().live[.retainedBytes]==0);#expect(released.withLock{$0}==1)
    }
    @Test func F04_CORE_002_releasedWrongMetricAndUndersizedRegionsAreRejected() throws {
        for variant in 0..<3 {
            let b=try ResidentFixture.ledger()
            let lease=try b.reserve(variant==1 ? .stagingBytes : .retainedBytes,amount:variant==1 ? 0 : variant==2 ? 127 : 128)
            if variant==0 {lease.release()}
            #expect(throws:ContentFailure.self){try _ContentResidentRegion(lease:lease,lifetime:.init(onRelease:{}),budget:b)}
            #expect(b.snapshot().primary?.code == .accountingFailure)
            lease.release();#expect(b.snapshot().live[.retainedBytes,default:0]==0)
        }
    }
    @Test func F04_CORE_003_foreignRootAndSiblingCannotAdoptAnUnchargedRegion() throws {
        let donor=try ResidentFixture.ledger(),receiver=try ResidentFixture.ledger(),lease=try donor.reserve(.retainedBytes,amount:128)
        #expect(throws:ContentFailure.self){try _ContentResidentRegion(lease:lease,lifetime:.init(onRelease:{}),budget:receiver)}
        #expect(receiver.snapshot().primary?.code == .accountingFailure);#expect(donor.snapshot().primary == nil)
        lease.release();#expect(donor.snapshot().live[.retainedBytes]==0)
        let parent=try ResidentFixture.ledger(),a=try parent.child([:]),b=try parent.child([:]),owned=try a.reserve(.retainedBytes,amount:128)
        #expect(throws:ContentFailure.self){try _ContentResidentRegion(lease:owned,lifetime:.init(onRelease:{}),budget:b)}
        #expect(parent.snapshot().primary?.code == .accountingFailure)
        #expect(a.snapshot().live[.retainedBytes]==8320);#expect(b.snapshot().live[.retainedBytes]==8192)
        owned.release();#expect(a.snapshot().live[.retainedBytes]==8192)
    }
    @Test func F04_CORE_004_reusedHandoffDoesNotReleaseTheOriginalOwner() throws {
        let b=try ResidentFixture.ledger(),lease=try b.reserve(.retainedBytes,amount:128)
        var first:_ContentResidentRegion?=try .init(lease:lease,lifetime:.init(onRelease:{}),budget:b)
        #expect(throws:ContentFailure.self){try _ContentResidentRegion(lease:lease,lifetime:.init(onRelease:{}),budget:b)}
        lease.release();#expect(b.snapshot().live[.retainedBytes]==128)
        withExtendedLifetime(first){};first=nil;#expect(b.snapshot().live[.retainedBytes]==0)
    }
    @Test func F04_CORE_005_concurrentHandoffNeverCreatesTwoOwners() async throws {
        let b=try ResidentFixture.ledger(),lease=try b.reserve(.retainedBytes,amount:128)
        var owners=await withTaskGroup(of:_ContentRetainedLease?.self,returning:[_ContentRetainedLease].self){group in
            for _ in 0..<8 {group.addTask{try? lease.transferToResident(minimumBytes:128,budget:b)}}
            var result:[_ContentRetainedLease]=[]
            for await owner in group {if let owner {result.append(owner)}}
            return result
        }
        #expect(owners.count<=1);#expect(b.snapshot().primary?.code == .accountingFailure)
        #expect(b.snapshot().live[.retainedBytes]==UInt64(owners.count)*128)
        owners.removeAll();#expect(b.snapshot().live[.retainedBytes]==0)
    }
    @Test func F04_CORE_006_revocationBetweenClaimAndPublicationReleasesOnlyOwnedBytes() throws {
        for close in [false,true] {
            let b=try ResidentFixture.ledger(),lease=try b.reserve(.retainedBytes,amount:128)
            var reached=false
            #expect(throws:ContentFailure.self){try b._challengeResidentTransfer(lease){
                reached=true;#expect(b.snapshot().live[.retainedBytes]==128)
                if close {b.close()} else {b.observe(.cancelled)}
            }}
            #expect(reached);#expect(b.snapshot().live[.retainedBytes]==0)
            #expect(b.snapshot().primary?.code == (close ? .readScopeClosed : .cancelled))
            lease.release();#expect(b.snapshot().live[.retainedBytes]==0)
        }
    }
    @Test func F04_CORE_007_artifactCarrierOwnsActualParserContextAfterClose() throws {
        let b=try ResidentFixture.ledger(),released=Mutex(0),r=try ResidentFixture.revision()
        var record:ContentArtifactRecord?=try ResidentFixture.record(b,lifetime:.init{released.withLock{$0 += 1}},dependencies:[.init(role:"a",ordinal:0,revision:r),.init(role:"a",ordinal:1,revision:r)])
        let live=b.snapshot().live[.retainedBytes]!
        var alias=record;record=nil;b.close()
        #expect(live==65536);#expect(ResidentFixture.hasNull(alias?.context));#expect(alias?.dependencies.count==2)
        #expect(b.snapshot().live[.retainedBytes]==live);#expect(released.withLock{$0}==0)
        withExtendedLifetime(alias){};alias=nil
        #expect(b.snapshot().live[.retainedBytes]==0);#expect(released.withLock{$0}==1)
    }
    @Test func F04_CORE_008_invalidArtifactDependenciesReleaseClaimedContext() throws {
        let b=try ResidentFixture.ledger(),r=try ResidentFixture.revision()
        #expect(throws:ContentFailure.self){try ResidentFixture.record(b,lifetime:.init(onRelease:{}),dependencies:[.init(role:"z",ordinal:0,revision:r),.init(role:"a",ordinal:0,revision:r)])}
        #expect(b.snapshot().live[.retainedBytes]==0)
        #expect(b.snapshot().spent[.workUnits,default:0]>0);#expect(b.snapshot().pending[.workUnits]==0)
    }
    @Test func F04_CORE_009_sealAndReceiptRetainManifestAndArtifactOwners() throws {
        let b=try ResidentFixture.ledger(),released=Mutex(0),r=try ResidentFixture.revision()
        var receipt:ContentActivationReceipt?
        do {
            let artifact=try ResidentFixture.record(b,lifetime:.init{released.withLock{$0 += 1}})
            let manifest=try ResidentFixture.manifest(b,lifetime:.init{released.withLock{$0 += 1}},artifacts:[artifact])
            let verification=ContentSealVerification(semanticManifestRevision:r,catalogLayout:.init(revision:r,byteLength:1),manifestLayout:.init(revision:r,byteLength:1),physicalRootSetRevision:r,physicalRootCount:1,verifierRevision:r,profileRevision:r)
            let seal=try SealedContentGeneration(verifiedManifest:manifest,manifestRevision:r,manifestBlobID:.init(verifiedBytes:Array(repeating:4,count:32)),acceptanceRevision:r,verification:verification)
            receipt=try .init(verifiedRequestID:.init(verifiedBytes:Array(repeating:6,count:16)),seal:seal,predecessor:manifest.expectedActive,result:.init(storeID:manifest.storeID,scopeID:manifest.scopeID,selectionEpoch:1,generationID:manifest.generationID,authorityRevision:r),activationPolicyRevision:r,commitEvidenceRevision:r)
        }
        b.close();#expect(b.snapshot().live[.retainedBytes]==69632);#expect(released.withLock{$0}==0)
        #expect(receipt?.result.selectionEpoch==1);withExtendedLifetime(receipt){};receipt=nil
        #expect(b.snapshot().live[.retainedBytes]==0);#expect(released.withLock{$0}==2)
    }
    @Test func F04_CORE_010_extractedDescriptorFacetsAndRepresentationKeepSharedRegion() throws {
        let b=try ResidentFixture.ledger(),released=Mutex(0),r=try ResidentFixture.revision(),g=try ResidentFixture.generation()
        let address=ContentValueAddress(generationID:g,collectionID:.init(exact:"c"),path:.init())
        let repr=ContentRepresentation(name:.init(exact:"plain"),mediaType:"text/plain",byteLength:0,receipt:.init(owner:address,sourceRevision:r,outputRevision:r,converterRevision:r,qualifierRevision:r,context:.plainText))
        var descriptor:ContentDescriptor?,facets:ContentSemanticFacets?,representation:ContentRepresentation?
        do {
            let value=try ContentValue.prepare(verifiedJSON:.null,address:address,metadata:[.init():.init(descriptor:ResidentFixture.descriptor(),representations:["plain":.qualified(repr)])],retention:b.reserve(.retainedBytes,amount:4096),generationLifetime:.init{released.withLock{$0 += 1}},budget:b)
            descriptor=value.descriptor;facets=value.semanticFacets
            if case .qualified(let result)=try value.representation(named:"plain"){representation=result}
        }
        b.close();#expect(descriptor?.title=="exact");#expect(b.snapshot().live[.retainedBytes]==4096)
        #expect(facets?.bodies.isEmpty == true);descriptor=nil;facets=nil;#expect(b.snapshot().live[.retainedBytes]==4096)
        #expect(representation?.owner==address);withExtendedLifetime(representation){};representation=nil
        #expect(b.snapshot().live[.retainedBytes]==0);#expect(released.withLock{$0}==1)
    }
    @Test func F04_CORE_011_extractedPreparedMetadataKeepsPayloadRegion() throws {
        let b=try ResidentFixture.ledger(),r=try ResidentFixture.revision(),g=try ResidentFixture.generation()
        var metadata:ContentResource?
        do {
            let resource=ContentResource(reference:.init(generationID:g,id:.init(exact:"r"),revision:.init(revision:r)),blobID:try .init(verifiedBytes:Array(repeating:4,count:32)),mediaType:"application/octet-stream",mediaProfileRevision:r,byteLength:3,provenanceRevision:r,dependencies:[])
            let prepared=try PreparedContentResource(verified:resource,bytes:[1,2,3],limit:3,lifetime:.init(onRelease:{}),budget:b)
            metadata=prepared.resource
        }
        b.close();#expect(metadata?.byteLength==3);#expect(b.snapshot().live[.retainedBytes]==131)
        withExtendedLifetime(metadata){};metadata=nil;#expect(b.snapshot().live[.retainedBytes]==0)
        let bodyBudget=try ResidentFixture.ledger(),address=ContentValueAddress(generationID:g,collectionID:.init(exact:"c"),path:.init())
        var body:ContentBody?
        do {
            let source=try ContentBody(association:.init(owner:address,name:"main",revision:r,qualificationRevision:r),mediaType:"text/plain",encoding:.utf8,profileRevision:r,byteLength:1,provenanceRevision:r,dependencies:[],resources:[],budget:bodyBudget)
            body=try PreparedContentBody(verified:source,utf8:[65],limit:1,lifetime:.init(onRelease:{}),budget:bodyBudget).body
        }
        bodyBudget.close();#expect(body?.byteLength==1);#expect(bodyBudget.snapshot().live[.retainedBytes]==129)
        withExtendedLifetime(body){};body=nil;#expect(bodyBudget.snapshot().live[.retainedBytes]==0)
        let textBudget=try ResidentFixture.ledger();var representation:ContentRepresentation?
        do {
            let source=ContentRepresentation(name:.init(exact:"text"),mediaType:"text/plain",byteLength:1,receipt:.init(owner:address,sourceRevision:r,outputRevision:r,converterRevision:r,qualifierRevision:r,context:.plainText))
            representation=try PreparedContentRepresentation(verified:source,utf8:[66],limit:1,lifetime:.init(onRelease:{}),budget:textBudget).representation
        }
        textBudget.close();#expect(representation?.byteLength==1);#expect(textBudget.snapshot().live[.retainedBytes]==129)
        withExtendedLifetime(representation){};representation=nil;#expect(textBudget.snapshot().live[.retainedBytes]==0)
    }
    @Test func F04_CORE_012_terminalHistoryAndPlainJSONExportRemainDistinct() throws {
        let b=try ResidentFixture.ledger(),lease=try b.reserve(.retainedBytes,amount:4096)
        b.observe(.sourceDataRejected)
        #expect(throws:ContentFailure.self){try _ContentResidentRegion(lease:lease,lifetime:.init(onRelease:{}),budget:b)}
        #expect(b.snapshot().primary?.code == .sourceDataRejected);#expect(b.snapshot().secondary.isEmpty)
        lease.release();#expect(b.snapshot().live[.retainedBytes]==0)
        let other=try ResidentFixture.ledger();var exported:JSON?
        do {let record=try ResidentFixture.record(other,lifetime:.init(onRelease:{}));exported=record.context}
        other.close();#expect(ResidentFixture.hasNull(exported))
        #expect(other.snapshot().live[.retainedBytes]==0) // Explicit plain value export, no pin/read authority.
    }
    @Test func F04_CORE_013_publicationMapRetainsItsAdmittedMetadata() throws {
        let b=try ResidentFixture.ledger(),r=try ResidentFixture.revision(),released=Mutex(0)
        let policy=ContentPublicationPolicy(verifiedRevision:r,canonicalBaseOrigin:"https://example.invalid",canonicalPathScope:"/",accessPartitionRevision:r,deliveryProfileRevision:r,retentionPolicyRevision:r)
        var map:ContentPublicationMap?=try .init(verifiedRevision:r,generationID:ResidentFixture.generation(),policy:policy,resources:[],limit:0,retention:b.reserve(.retainedBytes,amount:128),lifetime:.init{released.withLock{$0 += 1}},budget:b)
        b.close();#expect(map?.resources.isEmpty == true);#expect(b.snapshot().live[.retainedBytes]==128)
        withExtendedLifetime(map){};map=nil
        #expect(b.snapshot().live[.retainedBytes]==0);#expect(released.withLock{$0}==1)
    }
    @Test func F04_CORE_014_actualValueGateCannotReuseManifestReservation() throws {
        let b=try ResidentFixture.ledger(),lease=try b.reserve(.retainedBytes,amount:4096)
        var manifest:ContentGenerationManifest?=try ResidentFixture.manifest(b,lifetime:.init(onRelease:{}),lease:lease)
        let address=ContentValueAddress(generationID:try ResidentFixture.generation(),collectionID:.init(exact:"c"),path:.init())
        #expect(throws:ContentFailure.self){try ContentValue.prepare(verifiedJSON:.null,address:address,metadata:[:],retention:lease,generationLifetime:.init(onRelease:{}),budget:b)}
        #expect(b.snapshot().primary?.code == .accountingFailure)
        lease.release();#expect(b.snapshot().live[.retainedBytes]==4096)
        #expect(manifest?.format=="scc-manifest-v1");withExtendedLifetime(manifest){};manifest=nil
        #expect(b.snapshot().live[.retainedBytes]==0)
    }

    @Test func F04_CORE_015_sharedRegionKeepsEveryCarrierUntilLastAlias() throws {
        let b=try ResidentFixture.ledger(),released=Mutex(0),r=try ResidentFixture.revision()
        var first:ContentArtifactRecord?,second:ContentArtifactRecord?
        do {
            let region=try _ContentResidentRegion(lease:b.reserve(.retainedBytes,amount:4096),lifetime:.init{released.withLock{$0 += 1}},minimumBytes:4096,budget:b)
            first=try .init(verifiedRevision:r,blobID:.init(verifiedBytes:Array(repeating:4,count:32)),kind:.exactRoot,format:"sccv-1",byteLength:0,context:.null,dependencies:[],admittedRegion:region,budget:b)
            second=try .init(verifiedRevision:r,blobID:first!.blobID,kind:.identityIndex,format:"scct-1",byteLength:0,context:.null,dependencies:[],admittedRegion:region,budget:b)
        }
        b.close();#expect(first?.context == .null && second?.context == .null)
        withExtendedLifetime(first){};first=nil
        #expect(b.snapshot().live[.retainedBytes]==4096 && released.withLock{$0}==0)
        withExtendedLifetime(second){};second=nil
        #expect(b.snapshot().live[.retainedBytes]==0 && released.withLock{$0}==1)
    }
    @Test func F04_CORE_016_sharedRegionRejectsForeignAndSiblingReceivers() throws {
        for sibling in [false,true] {
            let parent=try ResidentFixture.ledger(),donor=sibling ? try parent.child([:]) : parent
            let receiving=sibling ? try parent.child([:]) : try ResidentFixture.ledger()
            var region:_ContentResidentRegion?=try .init(lease:donor.reserve(.retainedBytes,amount:4096),lifetime:.init(onRelease:{}),budget:donor)
            #expect(throws:ContentFailure.self){try region!.check(budget:receiving)}
            #expect(receiving.snapshot().primary?.code == .accountingFailure)
            #expect(donor.snapshot().live[.retainedBytes]==(sibling ? 12288:4096))
            if !sibling {#expect(donor.snapshot().primary==nil)}
            withExtendedLifetime(region){};region=nil
            #expect(donor.snapshot().live[.retainedBytes]==(sibling ? 8192:0))
        }
    }
    @Test func F04_CORE_017_sharedRegionRechecksTerminalHealth() throws {
        for closed in [false,true] {
            let b=try ResidentFixture.ledger()
            var region:_ContentResidentRegion?=try .init(lease:b.reserve(.retainedBytes,amount:4096),lifetime:.init(onRelease:{}),budget:b)
            if closed {b.close()} else {b.observe(.cancelled)}
            #expect(throws:ContentFailure.self){try region!.check(budget:b)}
            #expect(b.snapshot().primary?.code == (closed ? .readScopeClosed:.cancelled))
            #expect(b.snapshot().live[.retainedBytes]==4096)
            withExtendedLifetime(region){};region=nil;#expect(b.snapshot().live[.retainedBytes]==0)
        }
    }
    @Test func F04_CORE_018_invalidSharedDependencyDoesNotReleaseEarlierCarrier() throws {
        let b=try ResidentFixture.ledger(),r=try ResidentFixture.revision()
        var valid:ContentArtifactRecord?
        do {
            let region=try _ContentResidentRegion(lease:b.reserve(.retainedBytes,amount:4096),lifetime:.init(onRelease:{}),budget:b)
            valid=try .init(verifiedRevision:r,blobID:.init(verifiedBytes:Array(repeating:4,count:32)),kind:.exactRoot,format:"sccv-1",byteLength:0,context:.null,dependencies:[],admittedRegion:region,budget:b)
            do {
                _=try ContentArtifactRecord(verifiedRevision:r,blobID:valid!.blobID,kind:.exactRoot,format:"sccv-1",byteLength:0,context:.null,dependencies:[.init(role:"root",ordinal:0,revision:r),.init(role:"root",ordinal:0,revision:r)],admittedRegion:region,budget:b)
                Issue.record("duplicate dependency issued")
            } catch let failure as ContentFailure {#expect(failure.code == .artifactEncodingInvalid)}
        }
        #expect(valid?.kind == .exactRoot && b.snapshot().live[.retainedBytes]==4096)
        withExtendedLifetime(valid){};valid=nil;#expect(b.snapshot().live[.retainedBytes]==0)
    }

}
