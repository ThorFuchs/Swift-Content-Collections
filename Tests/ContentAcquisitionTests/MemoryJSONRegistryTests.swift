import Testing
import Foundation
import JSON
@testable import ContentCollectionsCore
@testable import ContentCollectionsAcquisition
@testable import ContentCollectionsFormats

private func registryBudget() throws -> _ContentBudgetLedger {
    .init(policy:try .init(caps:ContentOperationalPolicy.defaults(for:.build).caps,deadlineMilliseconds:300000,cancellationQuantum:7),phase:.admission)
}
private func hex(_ bytes: [UInt8]) -> String { bytes.map { String(format:"%02x",$0) }.joined() }
@Suite struct MemoryJSONRegistryContracts {
    @Test func MEMORY_REGISTRY_001_exactDefinitionVectorsAndActualRoute() async throws {
        let b = try registryBudget(), registry = try _ContentMemoryJSONRegistry(budget:b)
        #expect(hex(registry.providerRevision) == "a11ec837da660c43ebbe4ebe4fef8f9c30ef6ec20d284ecabd8b77980a976dd2")
        #expect(hex(registry.formatRevision) == (_ContentJSONEngineProfile.selected == .legacy ? "a97ff6a964bf40b0ddce0ce2d411fb98908e9c6e8fb0fde316ba5be8dae3c5d1" : "d3aa4fabd7e395f3f1dd4726bd9970155c2b0f77988f14ab8c3df7aeea8f3bfa"))
        let opening = try registry.open(provider:"memory-bytes-v1",providerRevision:registry.providerRevision,
            format:_ContentJSONEngineProfile.selected.sourceProfile,formatRevision:registry.formatRevision,source:.init(exact:"s"),
            bytes:Array(#"{"ok":null}"#.utf8),maxUnit:2,budget:b)
        let record = try #require(try await opening.coordinator.next())
        #expect(record.attemptID == opening.attempt.attemptID && record.providerProfile == .bytesV1 && record.formatProfile.rawValue == _ContentJSONEngineProfile.selected.sourceProfile)
        #expect(record.profileRegistration === registry && record.profileRegistration?.formatRevision == registry.formatRevision)
        #expect(try await opening.coordinator.next() == nil)
        let coverage = try await opening.coordinator.finish(); try coverage.verify(record:record,budget:b)
        #expect(coverage.sourceBytes == 11 && coverage.selectedRecords == 1)
    }
    @Test func MEMORY_REGISTRY_002_unknownOrForeignRevisionFailsBeforeInput() throws {
        for variant in 0..<5 {
            let b = try registryBudget(), registry = try _ContentMemoryJSONRegistry(budget:b)
            let before = b.snapshot().live[.retainedBytes,default:0]
            var p = registry.providerRevision, f = registry.formatRevision
            if variant == 2 { p[0] ^= 1 }; if variant == 3 { f[31] ^= 1 }; if variant == 4 { f.removeLast() }
            do {
                _ = try registry.open(provider:variant == 0 ? "memory-json-v1" : "memory-bytes-v1",providerRevision:p,
                    format:variant == 1 ? "json-array-v1" : _ContentJSONEngineProfile.selected.sourceProfile,formatRevision:f,
                    source:.init(exact:"s"),bytes:[0,1,2],maxUnit:1,budget:b)
                Issue.record("unregistered selection accepted")
            } catch let failure as ContentFailure { #expect(failure.code == .incompatibleAdapterProfile) }
            #expect(b.snapshot().live[.retainedBytes,default:0] == before)
            #expect(b.snapshot().spent[.sourceBytes,default:0] == 0)
        }
    }
    @Test func MEMORY_REGISTRY_003_foreignLedgerAndCancellationRefuse() throws {
        let first = try registryBudget(), foreign = try registryBudget(), registry = try _ContentMemoryJSONRegistry(budget:first)
        do {
            _ = try registry.open(provider:"memory-bytes-v1",providerRevision:registry.providerRevision,format:_ContentJSONEngineProfile.selected.sourceProfile,
                formatRevision:registry.formatRevision,source:.init(exact:"s"),bytes:[1],maxUnit:1,budget:foreign)
            Issue.record("foreign ledger accepted")
        } catch let failure as ContentFailure { #expect(failure.code == .evidenceMismatch) }
        _ = first.observe(.cancelled,phase:.admission,signal:.sigterm)
        do {
            _ = try registry.open(provider:"memory-bytes-v1",providerRevision:registry.providerRevision,format:_ContentJSONEngineProfile.selected.sourceProfile,
                formatRevision:registry.formatRevision,source:.init(exact:"s"),bytes:[1],maxUnit:1,budget:first)
            Issue.record("cancelled registration opened")
        } catch let failure as ContentFailure { #expect(failure.code == .cancelled && failure.signal == .sigterm) }
    }
    @Test func MEMORY_REGISTRY_004_retainedDecodedHandleSurvivesRecordAndClose() async throws {
        let b = try registryBudget()
        func obtain() async throws -> _ContentJSONDocumentValue {
            let registry = try _ContentMemoryJSONRegistry(budget:b)
            let opening = try registry.open(provider:"memory-bytes-v1",providerRevision:registry.providerRevision,
                format:_ContentJSONEngineProfile.selected.sourceProfile,formatRevision:registry.formatRevision,source:.init(exact:"s"),
                bytes:Array(#"{"a":[null,true]}"#.utf8),maxUnit:2,budget:b)
            let record = try #require(try await opening.coordinator.next()); let handle = record.retainedValue
            #expect(try await opening.coordinator.next() == nil); _ = try await opening.coordinator.finish()
            return handle
        }
        var held: _ContentJSONDocumentValue? = try await obtain()
        b.close(); #expect(b.snapshot().live[.retainedBytes,default:0] >= 33_554_432)
        if case .object(let object) = held?.value { #expect(object.first?.key.string == "a") } else { Issue.record("value changed") }
        held = nil; #expect(b.snapshot().live[.retainedBytes,default:0] == 0)
    }
    @Test func MEMORY_REGISTRY_005_actualDecoderOptionsMatchDefinition() async throws {
        let b = try registryBudget(), (input,gate,_) = try _ContentMemoryByteInputPort.operationBoundMemory(bytes:[48],maxUnit:1,budget:b)
        let decoder = try _ContentJSONDocumentDecoder(input:input,budget:b)
        let options = await decoder.nativeLimits
        #expect(options[.workUnits] == 8_000_000 && options[.numericWorkUnits] == 4096)
        #expect(options[.retainedBytes] == 33_554_432 && options[.chunkBytes] == 262_144 && options[.cancellationQuantum] == 7)
        await gate.revoke(); await decoder.abort()
    }
    @Test func MEMORY_REGISTRY_006_registrationAliasKeepsItsRegionAfterClose() async throws {
        let b = try registryBudget()
        func obtain() async throws -> _ContentMemoryJSONRegistry {
            let registry = try _ContentMemoryJSONRegistry(budget:b)
            let opening = try registry.open(provider:"memory-bytes-v1",providerRevision:registry.providerRevision,
                format:_ContentJSONEngineProfile.selected.sourceProfile,formatRevision:registry.formatRevision,source:.init(exact:"s"),
                bytes:Array("null".utf8),maxUnit:2,budget:b)
            let record = try #require(try await opening.coordinator.next())
            #expect(try await opening.coordinator.next() == nil); _ = try await opening.coordinator.finish()
            return try #require(record.profileRegistration)
        }
        var held: _ContentMemoryJSONRegistry? = try await obtain()
        b.close(); #expect(held?.formatRevision.count == 32 && b.snapshot().live[.retainedBytes,default:0] > 0)
        held = nil; #expect(b.snapshot().live[.retainedBytes,default:0] == 0)
    }
}
