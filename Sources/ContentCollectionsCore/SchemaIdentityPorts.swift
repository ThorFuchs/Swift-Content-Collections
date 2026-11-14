import JSON

/// Declared source selection shared by the private JSON and schema profiles.
/// This is build configuration, not a runtime attestation of a linked binary.
/// A dependency migration must update this selector and independently verify
/// the actual consumer lock before issuing an engine-bound profile.
package enum _ContentJSONEngineProfile: Sendable {
    case legacy, json19
    package static let selected: Self = .json19
    package var engineRevision: String {
        switch self {
        case .legacy: "1a0306d076a08c8c43281f91412a11cd744ff3f6"
        case .json19: "f2a0d12da7028edfbcb0cb307f19a921a3a12d03"
        }
    }
    package var wireProfile: String {
        switch self {
        case .legacy: "scc.authored-atomic-root-identity.v1"
        case .json19: "scc.authored-atomic-root-identity.v2"
        }
    }
    package var sourceProfile: String {
        switch self {
        case .legacy: "json-document-v1"
        case .json19: "json-document-v2"
        }
    }
}

// Pure, package-only transport. These requests/results are observations, not
// accepted descriptors, artifact records, stage receipts or generation authority.
// Only the audited Storage adapter supplies canonical bytes/hash observations;
// Schema alone interprets the actual native compilation/evaluation evidence.
package enum _ContentSchemaCanonicalKind: String, Sendable {
    case document, emptyRegistry, profile, instance, descriptor
    package var domain: String {
        switch self {
        case .document: "scc.schema-document.v1"
        case .emptyRegistry: "scc.schema-registry.v1"
        case .profile: "scc.schema-evaluation-profile.v1"
        case .instance: "scc.schema-instance.v1"
        case .descriptor: "scc.schema-root-descriptor-evidence.v1"
        }
    }
}
package struct _ContentSchemaCallProfile: Sendable {
    package let compilation: JSONLimits
    package let inspection: JSONLimits
    package let evaluation: JSONLimits
    package init(compilation: JSONLimits, inspection: JSONLimits, evaluation: JSONLimits) {
        self.compilation = compilation; self.inspection = inspection; self.evaluation = evaluation
    }
}
package struct _ContentSchemaAnnotationLocation: Sendable {
    package let keyword: JSONKey
    package let absoluteURI: String?
    package let value: JSON
    package init(keyword: JSONKey, absoluteURI: String?, value: JSON) {
        self.keyword = keyword; self.absoluteURI = absoluteURI; self.value = value
    }
}
package struct _ContentSchemaRootDescriptor: Sendable {
    package let title: String
    package let description: String
    package let titleExplicit: Bool
    package let descriptionExplicit: Bool
    package let allowsNull: ContentConstraintKnowledge<Bool>
    package let annotations: [_ContentSchemaAnnotationLocation]
    package init(title: String, description: String, titleExplicit: Bool, descriptionExplicit: Bool,
                 allowsNull: ContentConstraintKnowledge<Bool>, annotations: [_ContentSchemaAnnotationLocation]) {
        self.title = title; self.description = description; self.titleExplicit = titleExplicit
        self.descriptionExplicit = descriptionExplicit; self.allowsNull = allowsNull; self.annotations = annotations
    }
}
package enum _ContentSchemaCanonicalInput: Sendable {
    case document(JSON), emptyRegistry, profile(_ContentSchemaCallProfile), instance(JSON)
    case descriptor(schema: ContentSchemaIdentity, instance: ContentRevisionID, facts: _ContentSchemaRootDescriptor)
    package var kind: _ContentSchemaCanonicalKind {
        switch self {
        case .document: .document
        case .emptyRegistry: .emptyRegistry
        case .profile: .profile
        case .instance: .instance
        case .descriptor: .descriptor
        }
    }
}
package final class _ContentSchemaCanonicalRequest: Sendable {
    package let input: _ContentSchemaCanonicalInput
    package init(_ input: _ContentSchemaCanonicalInput) { self.input = input }
}
package protocol _ContentSchemaCanonicalObservation: Sendable {
    var request: _ContentSchemaCanonicalRequest { get }
    var revision: ContentRevisionID { get }
    var rawBlob: ContentBlobID { get }
    var wire: [UInt8] { get }
    func check(budget: _ContentBudgetLedger) throws
}
package protocol _ContentSchemaCanonicalCodec: Sendable {
    func encode(_ request: _ContentSchemaCanonicalRequest, budget: _ContentBudgetLedger) throws -> any _ContentSchemaCanonicalObservation
}

/// Trusted package transport for a root descriptor wire observation. The
/// caller-supplied authority and local ID are not semantic or seal authority.
package final class _ContentRootDescriptorRowRequest: Sendable {
    package let facts: _ContentSchemaRootDescriptor
    package let schema: ContentSchemaIdentity
    package let authority: ContentRevisionID
    package let variant: ContentRevisionID
    package let descriptorID: UInt64
    package init(facts: _ContentSchemaRootDescriptor, schema: ContentSchemaIdentity,
                 authority: ContentRevisionID, variant: ContentRevisionID, descriptorID: UInt64) {
        self.facts = facts; self.schema = schema; self.authority = authority
        self.variant = variant; self.descriptorID = descriptorID
    }
}
package protocol _ContentRootDescriptorRowObservation: Sendable {
    var request: _ContentRootDescriptorRowRequest { get }
    var wire: [UInt8] { get }
    var rawBlob: ContentBlobID { get }
    func check(budget: _ContentBudgetLedger) throws
}
package protocol _ContentRootDescriptorRowCodec: Sendable {
    func encode(_ request: _ContentRootDescriptorRowRequest, budget: _ContentBudgetLedger) throws -> any _ContentRootDescriptorRowObservation
}
