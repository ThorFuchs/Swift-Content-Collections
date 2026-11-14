import Foundation
import Testing
import JSON
@testable import ContentCollectionsCore
@testable import ContentCollectionsAcquisition
@testable import ContentCollectionsFormats

private func sourceProfileBudget() throws -> _ContentBudgetLedger {
    .init(policy:try .init(caps:ContentOperationalPolicy.defaults(for:.build).caps,
                           deadlineMilliseconds:300000,cancellationQuantum:7),phase:.admission)
}
private func sourceProfileHex(_ bytes:[UInt8]) -> String { bytes.map { String(format:"%02x",$0) }.joined() }

@Suite struct JSONEngineSourceProfileContracts {
    @Test func JSON_SOURCE_PROFILE_001_selectedRegistrationAndRealCompletion() async throws {
        let budget = try sourceProfileBudget(), registration = ContentJSONDecoder.memoryDocumentRegistration
        let host = try ContentSourceRegistry(registrations:[registration])
        let registry = try _ContentMemoryJSONRegistry(budget:budget,hostRegistry:host)
        let expectedProfile: String, expectedDefinition: String, expectedEffective: String
        switch _ContentJSONEngineProfile.selected {
        case .legacy:
            expectedProfile = "json-document-v1"
            expectedDefinition = "d8fbaf39a53b3f9714f2af3efe71ae882107c33946ac50d0711a69c81aaa0f01"
            expectedEffective = "4f22311590d0022350e9277574a112f9fdaed0cea3708647b3bae1b76e8b02b9"
        case .json19:
            expectedProfile = "json-document-v2"
            expectedDefinition = "7a88b76020b31c5d7cfccb61b2e07dcbddd3e666d0f8b1677b93abcf67fb3ea9"
            expectedEffective = "8f89421c3cf00ca7a02964b3d6086825b1d97048e061631304262962a89052c6"
        }
        #expect(registration.formatProfile == expectedProfile)
        #expect(sourceProfileHex(registration.formatDefinitionFingerprint) == expectedDefinition)
        #expect(sourceProfileHex(registry.completeFormatRevision) == expectedDefinition)
        let opening = try registry.open(provider:"memory-bytes-v1",providerRevision:registry.providerRevision,
            format:expectedProfile,formatRevision:registry.completeFormatRevision,source:.init(exact:"source"),
            bytes:Array("null".utf8),maxUnit:2,budget:budget,hashBytes:true)
        let record = try #require(try await opening.coordinator.next())
        #expect(record.value == .null && record.formatProfile.rawValue == expectedProfile)
        #expect(sourceProfileHex(try #require(record.effectiveOptionsRevision)) == expectedEffective)
        #expect(try await opening.coordinator.next() == nil)
        let coverage = try await opening.coordinator.finish()
        try coverage.verify(record:record,budget:budget)
        #expect(coverage.observedBlob?.description == "sha256:74234e98afe7498fb5daf1f36ac2d78acc339464f950703b8c019892f982b90b")
    }
    @Test func JSON_SOURCE_PROFILE_002_otherEngineProfileRefusedBeforeInput() throws {
        let budget = try sourceProfileBudget(), host = try ContentSourceRegistry(registrations:[ContentJSONDecoder.memoryDocumentRegistration])
        let registry = try _ContentMemoryJSONRegistry(budget:budget,hostRegistry:host)
        let foreign = _ContentJSONEngineProfile.selected == .legacy ? "json-document-v2" : "json-document-v1"
        do {
            _ = try registry.open(provider:"memory-bytes-v1",providerRevision:registry.providerRevision,
                format:foreign,formatRevision:registry.completeFormatRevision,source:.init(exact:"source"),
                bytes:Array("null".utf8),maxUnit:2,budget:budget)
            Issue.record("foreign engine profile admitted")
        } catch let failure as ContentFailure { #expect(failure.code == .incompatibleAdapterProfile) }
        #expect(budget.snapshot().spent[.sourceBytes,default:0] == 0)
    }
}
