import JSON

/// An exact host requirement. Neither this declaration nor an evidence record is a grant.
public struct ContentCapabilityRequirement: Sendable {
    public enum Guarantee: String, Sendable {
        case logicalBounds, hardRSS, nativePreemption, hardPhysicalDiskQuota
    }
    public let profile: JSONKey
    public let revision: [UInt8]
    public let target: JSONKey
    public let required: Bool
    public let guarantee: Guarantee
    public init(profile: JSONKey, revision: [UInt8], target: JSONKey, required: Bool, guarantee: Guarantee) throws {
        guard !profile.string.isEmpty, !target.string.isEmpty,
              profile.string.utf8.count <= 256, target.string.utf8.count <= 256, revision.count == 32 else {
            throw ContentFailure(code: .invalidProfileConfiguration, phase: .admission)
        }
        self.profile = profile; self.revision = revision; self.target = target; self.required = required; self.guarantee = guarantee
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
              checkEvidenceDigest.map({ $0.count == 32 }) ?? true else {
            throw ContentFailure(code: .invalidProfileConfiguration, phase: .admission)
        }
        self.profile = profile; self.revision = revision; self.level = level; self.target = target
        self.buildRevision = buildRevision; self.pinSetDigest = pinSetDigest; self.checkEvidenceDigest = checkEvidenceDigest
    }
}
