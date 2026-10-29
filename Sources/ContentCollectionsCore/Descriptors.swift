import JSON

public enum ContentSchemaAuthority: String, Sendable {
    case authored, declarationGenerated, initialInferredBootstrap, frozenInferred
}
public struct ContentSchemaIdentity: Sendable, Hashable {
    public let documentRevision: ContentRevisionID
    public let registryRevision: ContentRevisionID
    public let profileRevision: ContentRevisionID
    package init(documentRevision: ContentRevisionID, registryRevision: ContentRevisionID, profileRevision: ContentRevisionID) {
        self.documentRevision = documentRevision; self.registryRevision = registryRevision; self.profileRevision = profileRevision
    }
}
public enum ContentConstraintKnowledge<Value: Sendable>: Sendable {
    public enum Reason: String, Sendable { case unsupportedSummary, contextDependent }
    case known(Value), notApplicable, undetermined(Reason)
}
extension ContentConstraintKnowledge: Equatable where Value: Equatable {}

public struct ContentDescriptorOrigin: Sendable {
    public enum Kind: String, Sendable { case schemaAnnotation, semanticOverride, displayFallback, absent }
    public let kind: Kind
    public let contributorRevision: ContentRevisionID?
    public let location: ContentEvidencePath?
    package init(kind: Kind, contributorRevision: ContentRevisionID? = nil, location: ContentEvidencePath? = nil) {
        self.kind = kind; self.contributorRevision = contributorRevision; self.location = location
    }
}
public struct ContentDescriptor: Sendable {
    private var residentOwner: _ContentResidentRegion? = nil
    package func retaining(_ owner: _ContentResidentRegion) -> Self {
        var result = self; if result.residentOwner == nil { result.residentOwner = owner }; return result
    }
    public let id: ContentDescriptorID
    public let schemaIdentity: ContentSchemaIdentity
    public let schemaAuthority: ContentSchemaAuthority
    public let variantRevision: ContentRevisionID
    public let semanticPlanRevision: ContentRevisionID
    public let title: String
    public let description: String
    public let titleOrigins: [ContentDescriptorOrigin]
    public let descriptionOrigins: [ContentDescriptorOrigin]
    public let requiredInParent: ContentConstraintKnowledge<Bool>
    public let allowsNull: ContentConstraintKnowledge<Bool>
    public let annotations: [JSONKey: JSON]
    /// Effective annotation derivation belongs to Schema, not this immutable carrier.
    package init(id: ContentDescriptorID, schemaIdentity: ContentSchemaIdentity, schemaAuthority: ContentSchemaAuthority,
                 variantRevision: ContentRevisionID, semanticPlanRevision: ContentRevisionID,
                 title: String, description: String, titleOrigins: [ContentDescriptorOrigin], descriptionOrigins: [ContentDescriptorOrigin],
                 requiredInParent: ContentConstraintKnowledge<Bool>, allowsNull: ContentConstraintKnowledge<Bool>, annotations: [JSONKey: JSON]) {
        self.id = id; self.schemaIdentity = schemaIdentity; self.schemaAuthority = schemaAuthority
        self.variantRevision = variantRevision; self.semanticPlanRevision = semanticPlanRevision
        self.title = title; self.description = description; self.titleOrigins = titleOrigins; self.descriptionOrigins = descriptionOrigins
        self.requiredInParent = requiredInParent; self.allowsNull = allowsNull; self.annotations = annotations
    }
}
public struct ContentCollection: Sendable {
    public let id: ContentCollectionID
    public let definitionRevision: ContentRevisionID
    public let rootMode: ContentRootMode
    public let schemaIdentity: ContentSchemaIdentity
    public let schemaAuthority: ContentSchemaAuthority
    public let recordCount: UInt64?
    package init(id: ContentCollectionID, definitionRevision: ContentRevisionID, rootMode: ContentRootMode,
                 schemaIdentity: ContentSchemaIdentity, schemaAuthority: ContentSchemaAuthority, recordCount: UInt64?) throws {
        guard (rootMode == .records) == (recordCount != nil) else {
            throw ContentFailure(code: .wrongRootMode, phase: .verification)
        }
        self.id = id; self.definitionRevision = definitionRevision; self.rootMode = rootMode
        self.schemaIdentity = schemaIdentity; self.schemaAuthority = schemaAuthority; self.recordCount = recordCount
    }
}
