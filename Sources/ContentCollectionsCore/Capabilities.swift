import JSON

/// An exact host requirement. Neither this declaration nor an evidence record is a grant.
public struct ContentCapabilityRequirement: Sendable {
    public enum Guarantee: String, Sendable, Hashable {
        case logicalBounds, hardRSS, nativePreemption, hardPhysicalDiskQuota
    }
    public let profile: JSONKey
    public let revision: [UInt8]
    public let target: JSONKey
    public let required: Bool
    public let guarantee: Guarantee
    public let minimumEvidence: ContentCapabilityEvidence.Level
    public init(profile: JSONKey, revision: [UInt8], target: JSONKey, required: Bool, guarantee: Guarantee,
                minimumEvidence: ContentCapabilityEvidence.Level = .runtimeQualified) throws {
        guard !profile.string.isEmpty, !target.string.isEmpty,
              profile.string.utf8.count <= 256, target.string.utf8.count <= 256, revision.count == 32 else {
            throw ContentFailure(code: .invalidProfileConfiguration, phase: .admission)
        }
        self.profile = profile; self.revision = revision; self.target = target; self.required = required; self.guarantee = guarantee
        self.minimumEvidence = minimumEvidence
    }
}
/// Descriptive evidence whose provenance and scope must be verified by the host.
public struct ContentCapabilityEvidence: Sendable {
    public enum Level: String, Sendable { case sourceInspected, built, runtimeQualified }
    public let profile: JSONKey
    public let revision: [UInt8]
    public let level: Level
    public let target: JSONKey
    public let buildRevision: [UInt8]
    public let pinSetDigest: [UInt8]
    public let checkEvidenceDigest: [UInt8]?
    public init(profile: JSONKey, revision: [UInt8], level: Level, target: JSONKey, buildRevision: [UInt8],
                pinSetDigest: [UInt8], checkEvidenceDigest: [UInt8]?) throws {
        guard !profile.string.isEmpty, profile.string.utf8.count <= 256, !target.string.isEmpty, target.string.utf8.count <= 256,
              revision.count == 32, buildRevision.count == 20, pinSetDigest.count == 32,
              checkEvidenceDigest.map({ $0.count == 32 }) ?? true,
              level == .sourceInspected || checkEvidenceDigest != nil else {
            throw ContentFailure(code: .invalidProfileConfiguration, phase: .admission)
        }
        self.profile = profile; self.revision = revision; self.level = level; self.target = target
        self.buildRevision = buildRevision; self.pinSetDigest = pinSetDigest; self.checkEvidenceDigest = checkEvidenceDigest
    }
}

/// Trusted host attestation ingress, distinct from the public descriptive record.
/// The owning service verifies provenance before creating this package value.
package struct _ContentVerifiedCapability: Sendable {
    package let evidence: ContentCapabilityEvidence
    package let guarantees: Set<ContentCapabilityRequirement.Guarantee>
    package init(hostVerified evidence: ContentCapabilityEvidence, guarantees: Set<ContentCapabilityRequirement.Guarantee>) {
        self.evidence = evidence; self.guarantees = guarantees
    }
}
package func _contentAdmitCapabilities(_ requirements: [ContentCapabilityRequirement],
                                       verified: [_ContentVerifiedCapability], buildRevision: [UInt8], pinSetDigest: [UInt8],
                                       budget: any ContentBudgetContext) throws {
    guard buildRevision.count == 20, pinSetDigest.count == 32 else {
        throw ContentFailure(code: .invalidProfileConfiguration, phase: .admission)
    }
    func rank(_ level: ContentCapabilityEvidence.Level) -> Int {
        switch level { case .sourceInspected: 0; case .built: 1; case .runtimeQualified: 2 }
    }
    for requirement in requirements {
        try budget.checkCancellation(); try budget.charge(.workUnits, amount: 1)
        var found = false
        for attestation in verified {
            try budget.checkCancellation(); try budget.charge(.workUnits, amount: 1)
            let evidence = attestation.evidence
            if evidence.buildRevision == buildRevision && evidence.pinSetDigest == pinSetDigest &&
                evidence.profile == requirement.profile && evidence.revision == requirement.revision && evidence.target == requirement.target &&
                rank(evidence.level) >= rank(requirement.minimumEvidence) && attestation.guarantees.contains(requirement.guarantee) { found = true }
        }
        if requirement.required && !found { throw ContentFailure(code: .unsupportedRequiredCapability, phase: .admission) }
    }
}
