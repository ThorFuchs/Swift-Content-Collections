import JSON

// Exact byte comparison with fixed iterator state. No proportional temporary
// UTF-8 arrays or unmetered String normalization/comparison in carrier checks.
private func _contentMetadataOrder<A: Sequence, B: Sequence>(_ a: A, _ b: B,
    budget: any ContentBudgetContext) throws -> Int where A.Element == UInt8, B.Element == UInt8 {
    var left = a.makeIterator(), right = b.makeIterator()
    while true {
        try budget.checkCancellation(); try budget.charge(.workUnits, amount: 1)
        let x = left.next(), y = right.next()
        if x == nil { return y == nil ? 0 : -1 }
        if y == nil { return 1 }
        if x! != y! { return x! < y! ? -1 : 1 }
    }
}

public enum ContentArtifactKind: String, Sendable, CaseIterable {
    case exactRoot, schemaBundle, semanticMetadata, identityIndex, referenceTable, viewMembers
    case body, resource, representation, dependencyLedger, evidence, plan, policy, authorityState, productCatalog
}
public struct ContentArtifactRecord: Sendable {
    public struct Dependency: Sendable {
        public let role: JSONKey
        public let ordinal: UInt64
        public let revision: ContentRevisionID
        package init(role: JSONKey, ordinal: UInt64, revision: ContentRevisionID) {
            self.role = role; self.ordinal = ordinal; self.revision = revision
        }
    }
    public let revisionID: ContentRevisionID
    public let blobID: ContentBlobID
    public let kind: ContentArtifactKind
    public let format: JSONKey
    public let byteLength: UInt64
    public let context: JSON
    public let dependencies: [Dependency]
    private let region: _ContentResidentRegion
    // Digest/framing/payload verification is performed by Storage's canonical
    // codec gateway. This read carrier does not certify caller-provided bytes.
    package init(verifiedRevision: ContentRevisionID, blobID: ContentBlobID, kind: ContentArtifactKind,
                 format: JSONKey, byteLength: UInt64, context: JSON, dependencies: [Dependency],
                 retention: ContentBudgetLease, lifetime: _ContentLifetime,
                 budget: any ContentBudgetContext) throws {
        // Storage's producer pre-admits the entire decoded context/dependency
        // region before loading it and keeps the full conservative reservation.
        // This is not artifact revision/payload/semantic validation authority.
        let region = try _ContentResidentRegion(lease: retention, lifetime: lifetime, budget: budget)
        try self.init(verifiedRevision: verifiedRevision, blobID: blobID, kind: kind, format: format,
                      byteLength: byteLength, context: context, dependencies: dependencies,
                      admittedRegion: region, budget: budget)
    }
    /// A production issuer can share its pre-admitted cohort region. That
    /// issuer owns the complete bound and verified descriptor; this gate only
    /// verifies region provenance and immutable carrier invariants.
    package init(verifiedRevision: ContentRevisionID, blobID: ContentBlobID, kind: ContentArtifactKind,
                 format: JSONKey, byteLength: UInt64, context: JSON, dependencies: [Dependency],
                 admittedRegion region: _ContentResidentRegion, budget: any ContentBudgetContext) throws {
        try region.check(budget: budget)
        var prior: Dependency?
        for dependency in dependencies {
            try budget.checkCancellation(); try budget.charge(.workUnits, amount: 1)
            if let prior {
                let order = try _contentMetadataOrder(prior.role.string.utf8, dependency.role.string.utf8, budget: budget)
                guard order < 0 || (order == 0 && prior.ordinal < dependency.ordinal) else {
                    throw ContentFailure(code: .artifactEncodingInvalid, phase: .verification)
                }
            }
            prior = dependency
        }
        revisionID = verifiedRevision; self.blobID = blobID; self.kind = kind; self.format = format
        self.byteLength = byteLength; self.context = context; self.dependencies = dependencies
        try budget.checkCancellation()
        self.region = region
    }
}
public struct ContentDurabilityProfile: Sendable, Equatable {
    public enum Kind: String, Sendable { case processResident, qualifiedPersistent }
    public let kind: Kind
    public let backendProfileRevision: ContentRevisionID
    package init(kind: Kind, backendProfileRevision: ContentRevisionID) {
        self.kind = kind; self.backendProfileRevision = backendProfileRevision
    }
}
public struct ContentActiveState: Sendable, Equatable {
    public let storeID: ContentStoreID
    public let scopeID: ContentGenerationScopeID
    public let selectionEpoch: UInt64
    public let generationID: ContentGenerationID?
    public let authorityRevision: ContentRevisionID
    package init(storeID: ContentStoreID, scopeID: ContentGenerationScopeID, selectionEpoch: UInt64,
                 generationID: ContentGenerationID?, authorityRevision: ContentRevisionID) throws {
        guard (selectionEpoch == 0) == (generationID == nil) else {
            throw ContentFailure(code: .artifactIntegrityFailure, phase: .verification)
        }
        self.storeID = storeID; self.scopeID = scopeID; self.selectionEpoch = selectionEpoch
        self.generationID = generationID; self.authorityRevision = authorityRevision
    }
}
public struct ContentGenerationManifest: Sendable {
    public let format = "scc-manifest-v1"
    public struct EngineProfile: Sendable {
        public let name: JSONKey
        public let revision: ContentRevisionID
        package init(name: JSONKey, revision: ContentRevisionID) { self.name = name; self.revision = revision }
    }
    public struct Target: Sendable {
        public let collectionID: ContentCollectionID
        public let definitionRevision: ContentRevisionID
        public let rootMode: ContentRootMode
        public let recordCount: UInt64?
        public let rootArtifact: ContentRevisionID
        public let schemaArtifact: ContentRevisionID
        public let authorityArtifact: ContentRevisionID
        public let semanticArtifact: ContentRevisionID
        public let identityIndex: ContentRevisionID?
        package init(collectionID: ContentCollectionID, definitionRevision: ContentRevisionID, rootMode: ContentRootMode,
                     recordCount: UInt64?, rootArtifact: ContentRevisionID, schemaArtifact: ContentRevisionID,
                     authorityArtifact: ContentRevisionID, semanticArtifact: ContentRevisionID, identityIndex: ContentRevisionID?) throws {
            guard (rootMode == .records) == (recordCount != nil), rootMode != .document || identityIndex == nil else {
                throw ContentFailure(code: .wrongRootMode, phase: .verification)
            }
            self.collectionID = collectionID; self.definitionRevision = definitionRevision; self.rootMode = rootMode
            self.recordCount = recordCount; self.rootArtifact = rootArtifact; self.schemaArtifact = schemaArtifact
            self.authorityArtifact = authorityArtifact; self.semanticArtifact = semanticArtifact; self.identityIndex = identityIndex
        }
    }
    public struct View: Sendable {
        public let viewID: ContentViewID
        public let definitionRevision: ContentRevisionID
        public let lifetimeMode: ContentViewLifetime
        public let duplicatePolicy: ContentViewDuplicatePolicy
        public let memberCount: UInt64
        public let membersArtifact: ContentRevisionID
        public let dependencyArtifact: ContentRevisionID
        package init(viewID: ContentViewID, definitionRevision: ContentRevisionID, lifetimeMode: ContentViewLifetime,
                     duplicatePolicy: ContentViewDuplicatePolicy, memberCount: UInt64,
                     membersArtifact: ContentRevisionID, dependencyArtifact: ContentRevisionID) {
            self.viewID = viewID; self.definitionRevision = definitionRevision; self.lifetimeMode = lifetimeMode
            self.duplicatePolicy = duplicatePolicy; self.memberCount = memberCount
            self.membersArtifact = membersArtifact; self.dependencyArtifact = dependencyArtifact
        }
    }
    public let storeID: ContentStoreID
    public let scopeID: ContentGenerationScopeID
    public let generationID: ContentGenerationID
    public let buildID: ContentBuildID
    public let planRevision: ContentRevisionID
    public let planArtifact: ContentRevisionID
    public let expectedActive: ContentActiveState
    public let engineProfiles: [EngineProfile]
    public let durabilityProfile: ContentDurabilityProfile
    public let targets: [Target]
    public let removedCollections: [ContentCollectionID]
    public let views: [View]
    public let productCatalog: ContentRevisionID
    public let sourceEvidence: ContentRevisionID
    public let stageEvidence: ContentRevisionID
    public let dependencyLedger: ContentRevisionID
    public let authorityTransition: ContentRevisionID
    public let acceptancePolicy: ContentRevisionID
    public let artifacts: [ContentArtifactRecord]
    fileprivate let region: _ContentResidentRegion
    /// Complete, owner-verified logical metadata. This initializer does not run
    /// the S08 acceptance gate, load artifacts, or manufacture a closure witness.
    package init(verifiedStoreID storeID: ContentStoreID, scopeID: ContentGenerationScopeID,
                 generationID: ContentGenerationID, buildID: ContentBuildID, planRevision: ContentRevisionID,
                 planArtifact: ContentRevisionID, expectedActive: ContentActiveState, engineProfiles: [EngineProfile],
                 durabilityProfile: ContentDurabilityProfile, targets: [Target], removedCollections: [ContentCollectionID],
                 views: [View], productCatalog: ContentRevisionID, sourceEvidence: ContentRevisionID,
                 stageEvidence: ContentRevisionID, dependencyLedger: ContentRevisionID,
                 authorityTransition: ContentRevisionID, acceptancePolicy: ContentRevisionID,
                 artifacts: [ContentArtifactRecord], retention: ContentBudgetLease, lifetime: _ContentLifetime,
                 budget: any ContentBudgetContext) throws {
        let region = try _ContentResidentRegion(lease: retention, lifetime: lifetime, budget: budget)
        guard storeID == expectedActive.storeID, scopeID == expectedActive.scopeID,
              generationID != expectedActive.generationID else { throw ContentFailure(code: .generationMismatch, phase: .verification) }
        func ordered<S: Sequence, Bytes: Sequence>(_ values: S, key: (S.Element) -> Bytes) throws where Bytes.Element == UInt8 {
            var previous: S.Element?
            for value in values {
                try budget.checkCancellation(); try budget.charge(.workUnits, amount: 1)
                if let previous, try _contentMetadataOrder(key(previous), key(value), budget: budget) >= 0 {
                    throw ContentFailure(code: .artifactEncodingInvalid, phase: .verification)
                }
                previous = value
            }
        }
        try ordered(engineProfiles, key: { $0.name.string.utf8 })
        try ordered(targets, key: { $0.collectionID.exact.string.utf8 })
        try ordered(removedCollections, key: { $0.exact.string.utf8 })
        try ordered(views, key: { $0.viewID.exact.string.utf8 })
        try ordered(artifacts, key: { $0.revisionID.bytes })
        var targetIndex = 0
        for removed in removedCollections {
            while targetIndex < targets.count {
                let order = try _contentMetadataOrder(targets[targetIndex].collectionID.exact.string.utf8,
                                                       removed.exact.string.utf8, budget: budget)
                if order == 0 { throw ContentFailure(code: .artifactIntegrityFailure, phase: .verification) }
                if order > 0 { break }
                targetIndex += 1
            }
        }
        self.storeID = storeID; self.scopeID = scopeID; self.generationID = generationID; self.buildID = buildID
        self.planRevision = planRevision; self.planArtifact = planArtifact; self.expectedActive = expectedActive
        self.engineProfiles = engineProfiles; self.durabilityProfile = durabilityProfile; self.targets = targets
        self.removedCollections = removedCollections; self.views = views; self.productCatalog = productCatalog
        self.sourceEvidence = sourceEvidence; self.stageEvidence = stageEvidence; self.dependencyLedger = dependencyLedger
        self.authorityTransition = authorityTransition; self.acceptancePolicy = acceptancePolicy; self.artifacts = artifacts
        // The owning preparer admits the complete metadata region before
        // loading/decoding it, exactly as for ContentValue.prepare.
        try budget.checkCancellation()
        self.region = region
    }
}
public struct ContentSealVerification: Sendable {
    public struct Layout: Sendable {
        public let revision: ContentRevisionID
        public let byteLength: UInt64
        package init(revision: ContentRevisionID, byteLength: UInt64) { self.revision = revision; self.byteLength = byteLength }
    }
    public let semanticManifestRevision: ContentRevisionID
    public let catalogLayout: Layout
    public let manifestLayout: Layout
    public let physicalRootSetRevision: ContentRevisionID
    public let physicalRootCount: UInt64
    public let verifierRevision: ContentRevisionID
    public let profileRevision: ContentRevisionID
    package init(semanticManifestRevision: ContentRevisionID, catalogLayout: Layout, manifestLayout: Layout,
                 physicalRootSetRevision: ContentRevisionID, physicalRootCount: UInt64,
                 verifierRevision: ContentRevisionID, profileRevision: ContentRevisionID) {
        self.semanticManifestRevision = semanticManifestRevision; self.catalogLayout = catalogLayout; self.manifestLayout = manifestLayout
        self.physicalRootSetRevision = physicalRootSetRevision; self.physicalRootCount = physicalRootCount
        self.verifierRevision = verifierRevision; self.profileRevision = profileRevision
    }
}
public struct SealedContentGeneration: Sendable {
    public let storeID: ContentStoreID
    public let scopeID: ContentGenerationScopeID
    public let generationID: ContentGenerationID
    public let buildID: ContentBuildID
    public let manifestRevision: ContentRevisionID
    public let manifestBlobID: ContentBlobID
    public let acceptanceRevision: ContentRevisionID
    public let durabilityProfile: ContentDurabilityProfile
    public let verification: ContentSealVerification
    public let expectedActive: ContentActiveState
    fileprivate let region: _ContentResidentRegion
    private let artifactOwners: [ContentArtifactRecord]
    // Only Compiler's completed acceptance gate / Storage's verified decoder may
    // issue this handle. A package test fixture is not an accepted generation.
    package init(verifiedManifest manifest: ContentGenerationManifest, manifestRevision: ContentRevisionID,
                 manifestBlobID: ContentBlobID, acceptanceRevision: ContentRevisionID, verification: ContentSealVerification) throws {
        guard verification.semanticManifestRevision == manifestRevision else { throw ContentFailure(code: .evidenceMismatch, phase: .sealing) }
        storeID = manifest.storeID; scopeID = manifest.scopeID; generationID = manifest.generationID; buildID = manifest.buildID
        self.manifestRevision = manifestRevision; self.manifestBlobID = manifestBlobID; self.acceptanceRevision = acceptanceRevision
        durabilityProfile = manifest.durabilityProfile; self.verification = verification; expectedActive = manifest.expectedActive
        region = manifest.region; artifactOwners = manifest.artifacts
    }
}
public struct ContentActivationReceipt: Sendable {
    public let requestID: ContentActivationRequestID
    public let storeID: ContentStoreID
    public let scopeID: ContentGenerationScopeID
    public let generationID: ContentGenerationID
    public let manifestRevision: ContentRevisionID
    public let predecessor: ContentActiveState
    public let result: ContentActiveState
    public let activationPolicyRevision: ContentRevisionID
    public let commitEvidenceRevision: ContentRevisionID
    public let durabilityProfile: ContentDurabilityProfile
    private let sealOwner: SealedContentGeneration
    package init(verifiedRequestID requestID: ContentActivationRequestID, seal: SealedContentGeneration,
                 predecessor: ContentActiveState, result: ContentActiveState,
                 activationPolicyRevision: ContentRevisionID, commitEvidenceRevision: ContentRevisionID) throws {
        let (epoch, overflow) = predecessor.selectionEpoch.addingReportingOverflow(1)
        guard !overflow else { throw ContentFailure(code: .activationEpochExhausted, phase: .activation) }
        guard predecessor == seal.expectedActive, predecessor.storeID == seal.storeID, predecessor.scopeID == seal.scopeID,
              result.storeID == seal.storeID, result.scopeID == seal.scopeID, result.generationID == seal.generationID,
              result.selectionEpoch == epoch else { throw ContentFailure(code: .invalidActivationRequest, phase: .activation) }
        self.requestID = requestID; storeID = seal.storeID; scopeID = seal.scopeID; generationID = seal.generationID
        manifestRevision = seal.manifestRevision; self.predecessor = predecessor; self.result = result
        self.activationPolicyRevision = activationPolicyRevision; self.commitEvidenceRevision = commitEvidenceRevision
        durabilityProfile = seal.durabilityProfile
        sealOwner = seal
    }
}
