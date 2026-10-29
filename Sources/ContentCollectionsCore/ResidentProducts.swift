import JSON

// Immutable region ownership is shared by copies. This hook is supplied by the
// actual pin owner; Core does not create or remove a durable generation pin.
package final class _ContentResidentRegion: Sendable {
    private let lease: _ContentRetainedLease
    private let lifetime: _ContentLifetime
    package init(lease: ContentBudgetLease, lifetime: _ContentLifetime,
                 minimumBytes: UInt64 = 128, budget: any ContentBudgetContext) throws {
        self.lease = try lease.transferToResident(minimumBytes: minimumBytes, budget: budget)
        self.lifetime = lifetime
    }
    package static func admit(bytes: UInt64, overhead: UInt64 = 128, lifetime: _ContentLifetime,
                              budget: any ContentBudgetContext) throws -> _ContentResidentRegion {
        let (amount, overflow) = bytes.addingReportingOverflow(overhead)
        guard !overflow, Int(exactly: amount) != nil else {
            throw ContentFailure(code: .counterOverflow, phase: .reading)
        }
        try budget.checkCancellation()
        return try .init(lease: budget.reserve(.retainedBytes, amount: amount), lifetime: lifetime,
                         minimumBytes: amount, budget: budget)
    }
    /// Share an already owned region only with its exact executing ledger.
    package func check(budget: any ContentBudgetContext) throws { try lease.check(budget: budget) }
}

/// Complete resident qualified text. Receipt verification/conversion remains the
/// producer's obligation; construction here only checks the resident binding.
public struct PreparedContentRepresentation: Sendable {
    private let storedRepresentation: ContentRepresentation
    public var representation: ContentRepresentation { storedRepresentation.retaining(region) }
    public let text: String
    private let region: _ContentResidentRegion
    public var owner: ContentValueAddress { representation.owner }
    public var context: ContentRepresentationContext { representation.context }
    package init(verified representation: ContentRepresentation, utf8: [UInt8], limit: UInt64,
                 lifetime: _ContentLifetime, budget: any ContentBudgetContext) throws {
        guard UInt64(utf8.count) == representation.byteLength else {
            throw ContentFailure(code: .artifactIntegrityFailure, phase: .reading)
        }
        guard UInt64(utf8.count) <= limit else { throw ContentFailure(code: .readLimitExceeded, phase: .reading) }
        let region = try _ContentResidentRegion.admit(bytes: UInt64(utf8.count), lifetime: lifetime, budget: budget)
        guard let text = String(validating: utf8, as: UTF8.self) else {
            throw ContentFailure(code: .artifactEncodingInvalid, phase: .reading)
        }
        try budget.checkCancellation()
        storedRepresentation = representation; self.text = text; self.region = region
    }
}

public struct ContentBody: Sendable {
    private var residentOwner: _ContentResidentRegion? = nil
    package func retaining(_ owner: _ContentResidentRegion) -> Self {
        var result = self; if result.residentOwner == nil { result.residentOwner = owner }; return result
    }
    public enum Encoding: String, Sendable { case utf8 }
    public let association: ContentBodyAssociation
    public let mediaType: String
    public let encoding: Encoding
    public let profileRevision: ContentRevisionID
    public let byteLength: UInt64
    public let provenanceRevision: ContentRevisionID
    public let dependencies: [ContentRevisionID]
    public let resources: [ContentResourceAssociation]
    public var owner: ContentValueAddress { association.owner }
    package init(association: ContentBodyAssociation, mediaType: String, encoding: Encoding,
                 profileRevision: ContentRevisionID, byteLength: UInt64, provenanceRevision: ContentRevisionID,
                 dependencies: [ContentRevisionID], resources: [ContentResourceAssociation],
                 budget: any ContentBudgetContext) throws {
        for resource in resources {
            try budget.checkCancellation(); try budget.charge(.workUnits, amount: 1)
            guard resource.owner == association.owner else {
                throw ContentFailure(code: .generationMismatch, phase: .verification)
            }
        }
        self.association = association; self.mediaType = mediaType; self.encoding = encoding
        self.profileRevision = profileRevision; self.byteLength = byteLength; self.provenanceRevision = provenanceRevision
        self.dependencies = dependencies; self.resources = resources
    }
}
public struct PreparedContentBody: Sendable {
    private let storedBody: ContentBody
    public var body: ContentBody { storedBody.retaining(region) }
    public let text: String
    private let region: _ContentResidentRegion
    package init(verified body: ContentBody, utf8: [UInt8], limit: UInt64,
                 lifetime: _ContentLifetime, budget: any ContentBudgetContext) throws {
        guard UInt64(utf8.count) == body.byteLength else {
            throw ContentFailure(code: .artifactIntegrityFailure, phase: .reading)
        }
        guard UInt64(utf8.count) <= limit else { throw ContentFailure(code: .readLimitExceeded, phase: .reading) }
        let region = try _ContentResidentRegion.admit(bytes: UInt64(utf8.count), lifetime: lifetime, budget: budget)
        guard let text = String(validating: utf8, as: UTF8.self) else {
            throw ContentFailure(code: .artifactEncodingInvalid, phase: .reading)
        }
        try budget.checkCancellation()
        storedBody = body; self.text = text; self.region = region
    }
}
public struct ContentResource: Sendable {
    private var residentOwner: _ContentResidentRegion? = nil
    package func retaining(_ owner: _ContentResidentRegion) -> Self {
        var result = self; if result.residentOwner == nil { result.residentOwner = owner }; return result
    }
    public let reference: ContentResourceReference
    public let blobID: ContentBlobID
    public let mediaType: String
    public let mediaProfileRevision: ContentRevisionID
    public let byteLength: UInt64
    public let provenanceRevision: ContentRevisionID
    public let dependencies: [ContentRevisionID]
    public var generationID: ContentGenerationID { reference.generationID }
    package init(reference: ContentResourceReference, blobID: ContentBlobID, mediaType: String,
                 mediaProfileRevision: ContentRevisionID, byteLength: UInt64,
                 provenanceRevision: ContentRevisionID, dependencies: [ContentRevisionID]) {
        self.reference = reference; self.blobID = blobID; self.mediaType = mediaType
        self.mediaProfileRevision = mediaProfileRevision; self.byteLength = byteLength
        self.provenanceRevision = provenanceRevision; self.dependencies = dependencies
    }
}
public struct PreparedContentResource: Sendable {
    private let storedResource: ContentResource
    public var resource: ContentResource { storedResource.retaining(region) }
    public let bytes: [UInt8]
    private let region: _ContentResidentRegion
    package init(verified resource: ContentResource, bytes: [UInt8], limit: UInt64,
                 lifetime: _ContentLifetime, budget: any ContentBudgetContext) throws {
        guard UInt64(bytes.count) == resource.byteLength else {
            throw ContentFailure(code: .artifactIntegrityFailure, phase: .reading)
        }
        guard UInt64(bytes.count) <= limit else { throw ContentFailure(code: .readLimitExceeded, phase: .reading) }
        region = try .admit(bytes: UInt64(bytes.count), lifetime: lifetime, budget: budget)
        try budget.checkCancellation()
        storedResource = resource; self.bytes = bytes
    }
}
