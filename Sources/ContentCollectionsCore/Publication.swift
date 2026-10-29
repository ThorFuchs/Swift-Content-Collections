import JSON

public struct ContentPublicationPolicy: Sendable {
    public let revision: ContentRevisionID
    public let baseOrigin: String
    public let pathScope: String
    public let accessPartitionRevision: ContentRevisionID
    public let deliveryProfileRevision: ContentRevisionID
    public let retentionPolicyRevision: ContentRevisionID
    /// S10 URL qualification is performed by the admitting owner using WebURL.
    /// Core never reparses URLs or treats these strings as authority.
    package init(verifiedRevision revision: ContentRevisionID, canonicalBaseOrigin: String, canonicalPathScope: String,
                 accessPartitionRevision: ContentRevisionID, deliveryProfileRevision: ContentRevisionID,
                 retentionPolicyRevision: ContentRevisionID) {
        self.revision = revision; baseOrigin = canonicalBaseOrigin; pathScope = canonicalPathScope
        self.accessPartitionRevision = accessPartitionRevision; self.deliveryProfileRevision = deliveryProfileRevision
        self.retentionPolicyRevision = retentionPolicyRevision
    }
}
public struct ContentPublicationResource: Sendable {
    public enum Media: String, Sendable {
        case png, jpeg, gif, webp, avif, utf8Text, attachment
        public var mediaType: String {
            switch self {
            case .png: "image/png"
            case .jpeg: "image/jpeg"
            case .gif: "image/gif"
            case .webp: "image/webp"
            case .avif: "image/avif"
            case .utf8Text: "text/plain; charset=utf-8"
            case .attachment: "application/octet-stream"
            }
        }
        public var fileExtension: String {
            switch self { case .png: "png"; case .jpeg: "jpg"; case .gif: "gif"; case .webp: "webp"; case .avif: "avif"; case .utf8Text: "txt"; case .attachment: "bin" }
        }
    }
    public enum Disposition: String, Sendable { case inline, attachment }
    public let reference: ContentResourceReference
    public let resourceArtifact: ContentRevisionID
    public let blobID: ContentBlobID
    public let byteLength: UInt64
    public let media: Media
    public let mediaProfileRevision: ContentRevisionID
    public let mediaReceiptArtifact: ContentRevisionID?
    public let accessPartitionRevision: ContentRevisionID
    public let publicationPolicyRevision: ContentRevisionID
    public let deliveryProfileRevision: ContentRevisionID
    public let deliveryProfile = "buffered-resource-v1"
    public let routeSuffix: String
    public var disposition: Disposition { media == .attachment ? .attachment : .inline }
    package init(verifiedResource resource: ContentResource, resourceArtifact: ContentRevisionID, media: Media,
                 mediaReceiptArtifact: ContentRevisionID?, policy: ContentPublicationPolicy, routeSuffix: String) throws {
        guard resource.mediaType == media.mediaType, media == .attachment || mediaReceiptArtifact != nil else {
            throw ContentFailure(code: .unsupportedPublicationMedia, phase: .verification)
        }
        let expected = "g/" + resource.generationID.description + "/r/" + _contentHex(resource.blobID.bytes) + "." + media.fileExtension
        guard routeSuffix == expected else { throw ContentFailure(code: .publicationCollision, phase: .verification) }
        reference = resource.reference; self.resourceArtifact = resourceArtifact; blobID = resource.blobID; byteLength = resource.byteLength
        self.media = media; mediaProfileRevision = resource.mediaProfileRevision; self.mediaReceiptArtifact = mediaReceiptArtifact
        accessPartitionRevision = policy.accessPartitionRevision; publicationPolicyRevision = policy.revision
        deliveryProfileRevision = policy.deliveryProfileRevision; self.routeSuffix = routeSuffix
    }
    package func sameDelivery(as other: Self) -> Bool {
        reference.generationID == other.reference.generationID && blobID == other.blobID && byteLength == other.byteLength &&
        media == other.media && disposition == other.disposition && accessPartitionRevision == other.accessPartitionRevision &&
        deliveryProfile == other.deliveryProfile && deliveryProfileRevision == other.deliveryProfileRevision && mediaProfileRevision == other.mediaProfileRevision
    }
}
public struct ContentPublicationMap: Sendable {
    public let revision: ContentRevisionID
    public let generationID: ContentGenerationID
    public let policy: ContentPublicationPolicy
    public let resources: [ContentPublicationResource]
    private let region: _ContentResidentRegion
    package init(verifiedRevision revision: ContentRevisionID, generationID: ContentGenerationID, policy: ContentPublicationPolicy,
                 resources: [ContentPublicationResource], limit: UInt64, retention: ContentBudgetLease,
                 lifetime: _ContentLifetime, budget: any ContentBudgetContext) throws {
        let region = try _ContentResidentRegion(lease: retention, lifetime: lifetime, budget: budget)
        guard UInt64(resources.count) <= limit else { throw ContentFailure(code: .exposureLimitExceeded, phase: .verification) }
        var previous: ContentResourceReference?
        var routes: [String: ContentPublicationResource] = [:]
        for resource in resources {
            try budget.checkCancellation(); try budget.charge(.workUnits, amount: 1)
            guard resource.reference.generationID == generationID, resource.accessPartitionRevision == policy.accessPartitionRevision else {
                throw ContentFailure(code: .generationMismatch, phase: .verification)
            }
            guard resource.publicationPolicyRevision == policy.revision, resource.deliveryProfileRevision == policy.deliveryProfileRevision else {
                throw ContentFailure(code: .publicationCollision, phase: .verification)
            }
            if let previous {
                let a = Array(previous.id.exact.string.utf8), b = Array(resource.reference.id.exact.string.utf8)
                guard a.lexicographicallyPrecedes(b) || (a == b && previous.revision.revision.bytes.lexicographicallyPrecedes(resource.reference.revision.revision.bytes)) else {
                    throw ContentFailure(code: .publicationCollision, phase: .verification)
                }
            }
            if let prior = routes[resource.routeSuffix], !prior.sameDelivery(as: resource) {
                throw ContentFailure(code: .publicationCollision, phase: .verification)
            }
            routes[resource.routeSuffix] = resource; previous = resource.reference
        }
        self.revision = revision; self.generationID = generationID; self.policy = policy; self.resources = resources
        try budget.checkCancellation()
        self.region = region
    }
}
