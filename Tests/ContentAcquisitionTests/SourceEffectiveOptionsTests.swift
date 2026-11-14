import Testing
import Foundation
import JSON
@testable import ContentCollectionsCore
@testable import ContentCollectionsAcquisition
@testable import ContentCollectionsFormats

private func optionsBudget(quantum: UInt64 = 7, numeric: UInt64 = 31) throws -> _ContentBudgetLedger {
    var caps = ContentOperationalPolicy.defaults(for:.build).caps
    caps[.numericWorkUnits] = numeric
    return .init(policy:try .init(caps:caps,deadlineMilliseconds:300000,cancellationQuantum:quantum),phase:.acquisition)
}
private func optionsHex(_ value:[UInt8]) -> String { value.map { String(format:"%02x",$0) }.joined() }
private actor OptionsRendezvous {
    private var entered = false
    private var arrival: CheckedContinuation<Void,Never>?
    private var release: CheckedContinuation<Void,Never>?
    func pause() async { entered = true; arrival?.resume(); arrival = nil; await withCheckedContinuation { release = $0 } }
    func wait() async { if entered { return }; await withCheckedContinuation { arrival = $0 } }
    func resume() { release?.resume(); release = nil }
}
@Suite struct SourceEffectiveOptionsContracts {
    @Test func SOURCE_OPTIONS_001_actualClampBindsRecordAndRegistration() async throws {
        let b = try optionsBudget(), host = try ContentSourceRegistry(registrations:[ContentJSONDecoder.memoryDocumentRegistration])
        let registry = try _ContentMemoryJSONRegistry(budget:b,hostRegistry:host)
        let opening = try registry.open(provider:"memory-bytes-v1",providerRevision:registry.providerRevision,
            format:_ContentJSONEngineProfile.selected.sourceProfile,formatRevision:registry.completeFormatRevision,source:.init(exact:"s"),
            bytes:Array("null".utf8),maxUnit:1,budget:b)
        let record = try #require(try await opening.coordinator.next())
        #expect(record.profileRegistration === registry && record.attemptID == opening.attempt.attemptID)
        #expect(record.retainedValue.effectiveLimits[.numericWorkUnits] == 31)
        #expect(record.retainedValue.effectiveLimits[.cancellationQuantum] == 7)
        #expect(optionsHex(try #require(record.effectiveOptionsRevision)) == (_ContentJSONEngineProfile.selected == .legacy ? "473362d546c43bbe41712ac2d66fcf9b90c85da0c10064e95908e8c5dcb91594" : "ee00caf1298bc4b9d35729b63e9bd248ace850561dd85369f4d8b2740e369878"))
        #expect(record.effectiveOptionsRevision != registry.completeFormatRevision)
        #expect(b.snapshot().spent[.numericWorkUnits,default:0] == 31)
        #expect(try await opening.coordinator.next() == nil)
        let coverage = try await opening.coordinator.finish(); try coverage.verify(record:record,budget:b)
    }
    @Test func SOURCE_OPTIONS_002_distinctEffectiveQuantumProducesDistinctObservation() async throws {
        let b = try optionsBudget(quantum:13), host = try ContentSourceRegistry(registrations:[ContentJSONDecoder.memoryDocumentRegistration])
        let registry = try _ContentMemoryJSONRegistry(budget:b,hostRegistry:host)
        let opening = try registry.open(provider:"memory-bytes-v1",providerRevision:registry.providerRevision,
            format:_ContentJSONEngineProfile.selected.sourceProfile,formatRevision:registry.completeFormatRevision,source:.init(exact:"s"),
            bytes:Array("null".utf8),maxUnit:2,budget:b)
        let record = try #require(try await opening.coordinator.next())
        #expect(record.retainedValue.effectiveLimits[.cancellationQuantum] == 13)
        #expect(optionsHex(try #require(record.effectiveOptionsRevision)) == (_ContentJSONEngineProfile.selected == .legacy ? "86ef5bef803009704eea0964440cf509381bf98340c0c5d52083f081c191c8ff" : "737388f0c18dd633fe4bea52546109a31483243c96bdf91cca26f964750a1372"))
        #expect(try await opening.coordinator.next() == nil); _ = try await opening.coordinator.finish()
    }
    @Test func SOURCE_OPTIONS_003_unregisteredLegacyPathIssuesNoObservation() async throws {
        let b = try optionsBudget(), attempt = try _ContentMemorySourceAttempt.open(source:.init(exact:"s"),bytes:Array("null".utf8),maxUnit:2,budget:b)
        let extractor = try _ContentMemoryJSONRootExtractor(attempt:attempt,budget:b)
        let record = try #require(try await extractor.next())
        #expect(record.profileRegistration == nil && record.effectiveOptionsRevision == nil)
        await extractor.abort()
    }
    @Test func SOURCE_OPTIONS_004_fingerprintFollowsRetainedRecordAfterClose() async throws {
        let b = try optionsBudget()
        func obtain() async throws -> _ContentMemoryJSONRootRecord {
            let host = try ContentSourceRegistry(registrations:[ContentJSONDecoder.memoryDocumentRegistration])
            let registry = try _ContentMemoryJSONRegistry(budget:b,hostRegistry:host)
            let opening = try registry.open(provider:"memory-bytes-v1",providerRevision:registry.providerRevision,
                format:_ContentJSONEngineProfile.selected.sourceProfile,formatRevision:registry.completeFormatRevision,source:.init(exact:"s"),
                bytes:Array("null".utf8),maxUnit:2,budget:b)
            let record = try #require(try await opening.coordinator.next())
            #expect(try await opening.coordinator.next() == nil); _ = try await opening.coordinator.finish(); return record
        }
        var retained: _ContentMemoryJSONRootRecord? = try await obtain()
        b.close(); #expect(retained?.effectiveOptionsRevision?.count == 32 && b.snapshot().live[.retainedBytes,default:0] >= 33_554_432)
        retained = nil; #expect(b.snapshot().live[.retainedBytes,default:0] == 0)
    }
    @Test func SOURCE_OPTIONS_005_cancellationAfterDecodePreventsPublication() async throws {
        let b = try optionsBudget(), host = try ContentSourceRegistry(registrations:[ContentJSONDecoder.memoryDocumentRegistration])
        let registry = try _ContentMemoryJSONRegistry(budget:b,hostRegistry:host)
        let attempt = try _ContentMemorySourceAttempt.open(source:.init(exact:"s"),bytes:Array("null".utf8),maxUnit:1,budget:b)
        let extractor = try _ContentMemoryJSONRootExtractor(attempt:attempt,budget:b,registration:registry)
        let rendezvous = OptionsRendezvous(); await extractor._setAfterRead { await rendezvous.pause() }
        let task = Task { try await extractor.next() }
        await rendezvous.wait(); _ = b.observe(.cancelled,phase:.acquisition,signal:.sigterm); await rendezvous.resume()
        do { _ = try await task.value; Issue.record("record published after cancellation") }
        catch let failure as ContentFailure { #expect(failure.code == .cancelled && failure.signal == .sigterm) }
        #expect(b.snapshot().primary?.code == .cancelled && b.snapshot().primary?.signal == .sigterm)
    }
}
