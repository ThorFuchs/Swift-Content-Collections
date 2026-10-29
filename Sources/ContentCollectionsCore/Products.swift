import JSON

public struct ContentReferenceTarget: Sendable, Hashable {
    public let collectionID: ContentCollectionID
    public let entryID: ContentEntryID
    public init(collectionID: ContentCollectionID, entryID: ContentEntryID) { self.collectionID = collectionID; self.entryID = entryID }
}
public struct ContentReference: Sendable {
    public let source: ContentValueAddress
    public let relation: JSONKey
    public let target: ContentReferenceTarget
    public let locator: ContentEntryLocator
    public let qualificationRevision: ContentRevisionID
    package init(source: ContentValueAddress, relation: JSONKey, target: ContentReferenceTarget, locator: ContentEntryLocator, qualificationRevision: ContentRevisionID) throws {
        guard source.generationID == locator.generationID, target.collectionID == locator.collectionID else {
            throw ContentFailure(code: .generationMismatch, phase: .verification)
        }
        self.source = source; self.relation = relation; self.target = target; self.locator = locator; self.qualificationRevision = qualificationRevision
    }
}
public enum ContentReferenceResolution: Sendable {
    public enum Reason: String, Sendable { case targetMissing }
    case resolved(ContentReference), nullValue, unresolved(ContentReferenceTarget, Reason)
}
public enum ContentViewLifetime: String, Sendable { case stableMembers, generationLocal }
public enum ContentViewDuplicatePolicy: String, Sendable { case reject, preserveOccurrences }
public struct ContentViewEntryReference: Sendable {
    public let locator: ContentEntryLocator
    public let stableTarget: ContentReferenceTarget?
    package init(locator: ContentEntryLocator, stableTarget: ContentReferenceTarget?) throws {
        guard stableTarget == nil || stableTarget?.collectionID == locator.collectionID else {
            throw ContentFailure(code: .artifactIntegrityFailure, phase: .verification)
        }
        self.locator = locator; self.stableTarget = stableTarget
    }
}
public struct ContentView: Sendable {
    public let generationID: ContentGenerationID
    public let id: ContentViewID
    public let definitionRevision: ContentRevisionID
    public let lifetime: ContentViewLifetime
    public let duplicatePolicy: ContentViewDuplicatePolicy
    public let populationRevision: ContentRevisionID
    public let memberCount: UInt64
    public let memberArtifact: ContentRevisionID
    package init(generationID: ContentGenerationID, id: ContentViewID, definitionRevision: ContentRevisionID, lifetime: ContentViewLifetime,
                 duplicatePolicy: ContentViewDuplicatePolicy, populationRevision: ContentRevisionID, memberCount: UInt64, memberArtifact: ContentRevisionID) {
        self.generationID = generationID; self.id = id; self.definitionRevision = definitionRevision; self.lifetime = lifetime
        self.duplicatePolicy = duplicatePolicy; self.populationRevision = populationRevision; self.memberCount = memberCount; self.memberArtifact = memberArtifact
    }
}
public struct ContentTemporalFacet: Sendable {
    public enum Kind: String, Sendable { case civilDate, localTime, localDateTime, offsetDateTime, instant }
    public let kind: Kind
    public let owner: ContentValueAddress
    public let profileRevision: ContentRevisionID
    public let year: UInt16?
    public let month: UInt8?
    public let day: UInt8?
    public let hour: UInt8?
    public let minute: UInt8?
    public let second: UInt8?
    public let nanosecond: UInt32?
    public let fractionalDigits: UInt8
    public let offsetMinutes: Int16?
    // Qualifiers, not Core, validate the exact profile's calendar and lexical laws.
    package init(kind: Kind, owner: ContentValueAddress, profileRevision: ContentRevisionID, year: UInt16?, month: UInt8?, day: UInt8?,
                 hour: UInt8?, minute: UInt8?, second: UInt8?, nanosecond: UInt32?, fractionalDigits: UInt8, offsetMinutes: Int16?) {
        self.kind = kind; self.owner = owner; self.profileRevision = profileRevision; self.year = year; self.month = month; self.day = day
        self.hour = hour; self.minute = minute; self.second = second; self.nanosecond = nanosecond
        self.fractionalDigits = fractionalDigits; self.offsetMinutes = offsetMinutes
    }
}
public struct ContentURLFacet: Sendable {
    public let owner: ContentValueAddress
    public let originalText: String
    public let serialized: String
    public let scheme: String
    public let host: String?
    public let port: UInt16?
    public let path: String
    public let query: String?
    public let fragment: String?
    public let profileRevision: ContentRevisionID
    public let basePolicyRevision: ContentRevisionID?
    package init(owner: ContentValueAddress, originalText: String, serialized: String, scheme: String, host: String?, port: UInt16?,
                 path: String, query: String?, fragment: String?, profileRevision: ContentRevisionID, basePolicyRevision: ContentRevisionID?) {
        self.owner = owner; self.originalText = originalText; self.serialized = serialized; self.scheme = scheme; self.host = host
        self.port = port; self.path = path; self.query = query; self.fragment = fragment
        self.profileRevision = profileRevision; self.basePolicyRevision = basePolicyRevision
    }
}
public struct ContentResourceReference: Sendable, Hashable {
    public let generationID: ContentGenerationID
    public let id: ContentResourceID
    public let revision: ContentResourceRevision
    package init(generationID: ContentGenerationID, id: ContentResourceID, revision: ContentResourceRevision) {
        self.generationID = generationID; self.id = id; self.revision = revision
    }
}
public struct ContentResourceAssociation: Sendable {
    public let owner: ContentValueAddress
    public let role: JSONKey
    public let resource: ContentResourceReference
    public let qualificationRevision: ContentRevisionID
    package init(owner: ContentValueAddress, role: JSONKey, resource: ContentResourceReference, qualificationRevision: ContentRevisionID) throws {
        guard owner.generationID == resource.generationID else { throw ContentFailure(code: .generationMismatch, phase: .verification) }
        self.owner = owner; self.role = role; self.resource = resource; self.qualificationRevision = qualificationRevision
    }
}
public struct ContentBodyAssociation: Sendable {
    public let owner: ContentValueAddress
    public let name: JSONKey
    public let revision: ContentRevisionID
    public let qualificationRevision: ContentRevisionID
    package init(owner: ContentValueAddress, name: JSONKey, revision: ContentRevisionID, qualificationRevision: ContentRevisionID) {
        self.owner = owner; self.name = name; self.revision = revision; self.qualificationRevision = qualificationRevision
    }
}
public struct ContentSemanticFacets: Sendable {
    private var residentOwner: _ContentResidentRegion? = nil
    package func retaining(_ owner: _ContentResidentRegion) -> Self {
        var result = self; if result.residentOwner == nil { result.residentOwner = owner }; return result
    }
    public static let version: UInt16 = 1
    public let temporal: ContentTemporalFacet?
    public let url: ContentURLFacet?
    public let bodies: [ContentBodyAssociation]
    public let references: [JSONKey: ContentReferenceResolution]
    public let resources: [ContentResourceAssociation]
    package init(temporal: ContentTemporalFacet? = nil, url: ContentURLFacet? = nil, bodies: [ContentBodyAssociation] = [],
                 references: [JSONKey: ContentReferenceResolution] = [:], resources: [ContentResourceAssociation] = []) {
        self.temporal = temporal; self.url = url; self.bodies = bodies; self.references = references; self.resources = resources
    }
}
public enum ContentRepresentationContext: Sendable, Hashable {
    case plainText, htmlText, htmlFlowFragment(profile: ContentRevisionID)
}
public struct ContentQualificationReceipt: Sendable {
    public let owner: ContentValueAddress
    public let sourceRevision: ContentRevisionID
    public let outputRevision: ContentRevisionID
    public let converterRevision: ContentRevisionID
    public let qualifierRevision: ContentRevisionID
    public let context: ContentRepresentationContext
    package init(owner: ContentValueAddress, sourceRevision: ContentRevisionID, outputRevision: ContentRevisionID,
                 converterRevision: ContentRevisionID, qualifierRevision: ContentRevisionID, context: ContentRepresentationContext) {
        self.owner = owner; self.sourceRevision = sourceRevision; self.outputRevision = outputRevision
        self.converterRevision = converterRevision; self.qualifierRevision = qualifierRevision; self.context = context
    }
}
public struct ContentRepresentation: Sendable {
    private var residentOwner: _ContentResidentRegion? = nil
    package func retaining(_ owner: _ContentResidentRegion) -> Self {
        var result = self; if result.residentOwner == nil { result.residentOwner = owner }; return result
    }
    public let name: ContentRepresentationName
    public let mediaType: String
    public let byteLength: UInt64
    public let receipt: ContentQualificationReceipt
    public var owner: ContentValueAddress { receipt.owner }
    public var context: ContentRepresentationContext { receipt.context }
    package init(name: ContentRepresentationName, mediaType: String, byteLength: UInt64, receipt: ContentQualificationReceipt) {
        self.name = name; self.mediaType = mediaType; self.byteLength = byteLength; self.receipt = receipt
    }
}
public enum ContentRepresentationAvailability: Sendable {
    public enum Reason: String, Sendable { case sourceKindInapplicable, bodyInapplicable }
    case qualified(ContentRepresentation), notRequested, unavailable(Reason), optionalFailure(ContentFailure)
}
