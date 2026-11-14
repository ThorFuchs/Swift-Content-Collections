import Testing
import Foundation
import JSON
@testable import ContentCollectionsCore
@testable import ContentCollectionsAcquisition
@testable import ContentCollectionsFormats

private func publicRegistryBudget() throws -> _ContentBudgetLedger {
    .init(policy:try .init(caps:ContentOperationalPolicy.defaults(for:.build).caps,deadlineMilliseconds:300000,cancellationQuantum:7),phase:.admission)
}
private func profileHex(_ bytes:[UInt8]) -> String { bytes.map { String(format:"%02x",$0) }.joined() }
@Suite struct PublicSourceRegistryContracts {
    @Test func PUBLIC_REGISTRY_001_frozenSelectionAndDuplicateRejection() throws {
        let registration = ContentJSONDecoder.memoryDocumentRegistration
        let empty = try ContentSourceRegistry(registrations:[])
        let host = try ContentSourceRegistry(registrations:[registration])
        #expect(!empty.contains(registration) && host.contains(registration))
        #expect(registration.providerProfile == "memory-bytes-v1" && registration.formatProfile == _ContentJSONEngineProfile.selected.sourceProfile)
        do { _ = try ContentSourceRegistry(registrations:[registration,registration]); Issue.record("duplicate accepted") }
        catch let f as ContentFailure { #expect(f.code == .invalidProfileConfiguration) }
    }
    @Test func PUBLIC_REGISTRY_002_realRouteUsesHostSelectionAndFullRevision() async throws {
        let b = try publicRegistryBudget(), host = try ContentSourceRegistry(registrations:[ContentJSONDecoder.memoryDocumentRegistration])
        let selected = try _ContentMemoryJSONRegistry(budget:b,hostRegistry:host)
        #expect(profileHex(selected.completeFormatRevision) == (_ContentJSONEngineProfile.selected == .legacy ? "d8fbaf39a53b3f9714f2af3efe71ae882107c33946ac50d0711a69c81aaa0f01" : "7a88b76020b31c5d7cfccb61b2e07dcbddd3e666d0f8b1677b93abcf67fb3ea9"))
        #expect(selected.completeFormatRevision != selected.formatRevision)
        #expect(selected.providerRevision == ContentJSONDecoder.memoryDocumentRegistration.providerDefinitionFingerprint)
        #expect(selected.completeFormatRevision == ContentJSONDecoder.memoryDocumentRegistration.formatDefinitionFingerprint)
        let opening = try selected.open(provider:"memory-bytes-v1",providerRevision:selected.providerRevision,
            format:_ContentJSONEngineProfile.selected.sourceProfile,formatRevision:selected.completeFormatRevision,
            source:.init(exact:"s"),bytes:Array("null".utf8),maxUnit:2,budget:b)
        let record = try #require(try await opening.coordinator.next())
        #expect(record.profileRegistration === selected && record.value == .null)
        #expect(try await opening.coordinator.next() == nil)
        let coverage = try await opening.coordinator.finish(); try coverage.verify(record:record,budget:b)
    }
    @Test func PUBLIC_REGISTRY_003_emptyAndOldRevisionCannotOpen() throws {
        let b = try publicRegistryBudget(), empty = try ContentSourceRegistry(registrations:[])
        do { _ = try _ContentMemoryJSONRegistry(budget:b,hostRegistry:empty); Issue.record("unselected profile admitted") }
        catch let f as ContentFailure { #expect(f.code == .incompatibleAdapterProfile) }
        #expect(b.snapshot().spent[.sourceBytes,default:0] == 0)
        let c = try publicRegistryBudget(), host = try ContentSourceRegistry(registrations:[ContentJSONDecoder.memoryDocumentRegistration])
        let selected = try _ContentMemoryJSONRegistry(budget:c,hostRegistry:host)
        let before = c.snapshot().live[.retainedBytes,default:0]
        do {
            _ = try selected.open(provider:"memory-bytes-v1",providerRevision:selected.providerRevision,
                format:_ContentJSONEngineProfile.selected.sourceProfile,formatRevision:selected.formatRevision,source:.init(exact:"s"),bytes:[48],maxUnit:1,budget:c)
            Issue.record("partial revision accepted by host route")
        } catch let f as ContentFailure { #expect(f.code == .incompatibleAdapterProfile) }
        #expect(c.snapshot().live[.retainedBytes,default:0] == before && c.snapshot().spent[.sourceBytes,default:0] == 0)
    }
    @Test func PUBLIC_REGISTRY_004_everyPublicLimitAffectsDefinition() throws {
        let b = try publicRegistryBudget()
        let defaults = _ContentJSONDocumentDefinition.limits(work:8_000_000,numeric:4096,live:33_554_432,quantum:1024)
        let original = try _ContentJSONDocumentProfile.revision(limits:defaults,budget:b)
        #expect(JSONResourceMetric.allCases.count == 49)
        for metric in JSONResourceMetric.allCases {
            var changed = defaults; changed[metric] = defaults[metric] + 1
            #expect(try _ContentJSONDocumentProfile.revision(limits:changed,budget:b) != original)
        }
    }
    @Test func PUBLIC_REGISTRY_005_effectiveDecoderLimitsUseSameDefinition() async throws {
        let b = try publicRegistryBudget(), (input,gate,_) = try _ContentMemoryByteInputPort.operationBoundMemory(bytes:[48],maxUnit:1,budget:b)
        let decoder = try _ContentJSONDocumentDecoder(input:input,budget:b), actual = await decoder.nativeLimits
        let expected = _ContentJSONDocumentDefinition.limits(work:8_000_000,numeric:4096,live:33_554_432,quantum:7)
        for metric in JSONResourceMetric.allCases { #expect(actual[metric] == expected[metric]) }
        await gate.revoke(); await decoder.abort()
    }
}
