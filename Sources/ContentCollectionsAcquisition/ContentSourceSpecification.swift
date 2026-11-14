import ContentCollectionsCore

/// Host configuration for the finite registered memory/JSON source profile.
/// A specification contains no input bytes, credentials, grant or completion
/// evidence. Source names and registrations are admitted against the actual
/// operation before the host is asked to authorize a particular attempt.
public struct ContentSourceSpecification: Sendable {
    /// A host decision for the exact specification and attempt supplied to it.
    /// This is not an independently usable source grant or completion report.
    public enum AuthorizationDecision: Sendable { case allow, deny }
    /// The finite memory profile observes one immutable captured input. It
    /// does not claim a repeatable external read or a cross-source snapshot.
    public enum ConsistencyRequirement: Sendable, Equatable { case singleCapturedInput }
    public let sourceID: ContentSourceID
    public let registration: ContentSourceRegistry.Registration
    public let maximumInputBytes: UInt64
    public let maximumUnitBytes: UInt64
    public let hashesInput: Bool
    public let consistency: ConsistencyRequirement

    /// The currently implemented memory profile accepts at most 8 MiB. Zero
    /// input bytes are allowed by admission; the JSON decoder still requires a
    /// complete JSON document. Maximum unit size is a hard, nonzero ceiling.
    public init(sourceID: ContentSourceID, registration: ContentSourceRegistry.Registration,
                maximumInputBytes: UInt64, maximumUnitBytes: UInt64, hashesInput: Bool = false,
                consistency: ConsistencyRequirement = .singleCapturedInput) throws {
        guard maximumInputBytes <= _ContentMemoryByteCursor.maximumInputBytes, maximumUnitBytes > 0 else {
            throw ContentFailure(code:.invalidProfileConfiguration,phase:.admission)
        }
        self.sourceID = sourceID; self.registration = registration
        self.maximumInputBytes = maximumInputBytes; self.maximumUnitBytes = maximumUnitBytes; self.hashesInput = hashesInput
        self.consistency = consistency
    }
}
