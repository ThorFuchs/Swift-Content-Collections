import ContentCollectionsCore
import ContentCollectionsAcquisition
import ContentCollectionsFormats

struct HostAuthorizer: ContentSourceAuthorizer {
    func authorize(specification: ContentSourceSpecification, attemptID: ContentSourceAttemptID) async throws -> ContentSourceSpecification.AuthorizationDecision {
        specification.sourceID.exact == "external" ? .allow : .deny
    }
}

/// Compiles the public record projection without manufacturing a record.
func inspectRecord(_ record: ContentSourceRecord) throws {
    _ = record.sourceID; _ = record.attemptID; _ = record.sequence; _ = record.locator
    _ = try record.jsonPayload()
}
func inspectSession(_ session: ContentSourceSession) async throws {
    _ = session.header
    _ = try await session.next()
}

@main struct Main {
    static func main() throws {
        let registration = try ContentJSONDecoder.memoryDocumentRegistration(name:"host",configurationRevision:Array(repeating:7,count:32))
        let spec = try ContentSourceSpecification(sourceID:.init(exact:"external"),registration:registration,
                                                   maximumInputBytes:4,maximumUnitBytes:2,hashesInput:true)
        precondition(spec.sourceID.exact == "external" && spec.registration == registration)
        precondition(spec.maximumInputBytes == 4 && spec.maximumUnitBytes == 2 && spec.hashesInput)
        precondition(spec.consistency == .singleCapturedInput)
        let authorizer: any ContentSourceAuthorizer = HostAuthorizer()
        withExtendedLifetime(authorizer) {}
        let inspect: (ContentSourceRecord) throws -> Void = inspectRecord
        withExtendedLifetime(inspect) {}
        print("EXT_RECORD_001 public provisional record projection typechecked")
        let inspectSessionAPI: (ContentSourceSession) async throws -> Void = inspectSession
        withExtendedLifetime(inspectSessionAPI) {}
        print("EXT_SESSION_001 public actor signatures typechecked")
        print("EXT_PUBLIC_AUTH_001 host conformer and finite configuration")
        do {
            _ = try ContentSourceSpecification(sourceID:.init(exact:"external"),registration:registration,maximumInputBytes:8_388_609,maximumUnitBytes:1)
            fatalError("over-limit configuration accepted")
        } catch let failure as ContentFailure {
            precondition(failure.code == .invalidProfileConfiguration)
        }
        print("EXT_PUBLIC_AUTH_002 invalid configuration refused")
    }
}
