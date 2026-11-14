import Testing
import JSON
@testable import ContentCollectionsCore
@testable import ContentCollectionsAcquisition
@testable import ContentCollectionsFormats

private func bridgeBudget() throws -> _ContentBudgetLedger {
    .init(policy:try .init(caps:ContentOperationalPolicy.defaults(for:.build).caps,
                          deadlineMilliseconds:300000,cancellationQuantum:7),phase:.admission)
}
private struct BridgeAllow: ContentSourceAuthorizer {
    func authorize(specification: ContentSourceSpecification, attemptID: ContentSourceAttemptID) async throws -> ContentSourceSpecification.AuthorizationDecision { .allow }
}
private actor BridgePause {
    private var entered = false
    private var arrival: CheckedContinuation<Void,Never>?
    private var release: CheckedContinuation<Void,Never>?
    func waitForCall() async { if entered { return }; await withCheckedContinuation { arrival = $0 } }
    func pause() async { entered = true; arrival?.resume(); arrival = nil; await withCheckedContinuation { release = $0 } }
    func resume() { release?.resume(); release = nil }
}
private func authorizedOpening(_ bytes: [UInt8], budget: _ContentBudgetLedger) async throws -> _ContentRegisteredMemoryJSONOpening {
    let registration = ContentJSONDecoder.memoryDocumentRegistration
    let registry = try _ContentMemoryJSONRegistry(budget:budget,hostRegistry:.init(registrations:[registration]))
    let specification = try ContentSourceSpecification(sourceID:.init(exact:"source"),registration:registration,maximumInputBytes:UInt64(bytes.count),maximumUnitBytes:2)
    let admission = try registry.prepareAuthorization(specification:specification,budget:budget)
    let grant = try await admission.authorize(using:BridgeAllow())
    return try registry.openAuthorized(grant:grant,bytes:bytes,budget:budget)
}

@Suite struct MemoryJSONRecordBridgeContracts {
    @Test func RECORD_BRIDGE_001_realAuthorizedRootAndPrivateCoverage() async throws {
        let budget = try bridgeBudget(), opening = try await authorizedOpening(Array("null".utf8),budget:budget)
        let bridge = try _ContentMemoryJSONRecordBridge(opening:opening,budget:budget)
        do { _ = try await bridge.finish(); Issue.record("finished before EOF") }
        catch let f as ContentFailure { #expect(f.code == .sourceNotExhausted) }
        let record = try #require(try await bridge.next())
        #expect(record.sourceID == .init(exact:"source") && record.attemptID == opening.attempt.attemptID)
        #expect(record.sequence == 0 && record.locator == .documentRoot)
        #expect(try record.jsonPayload() == .null)
        do { _ = try await bridge.finish(); Issue.record("record was mistaken for terminal EOF") }
        catch let f as ContentFailure { #expect(f.code == .sourceNotExhausted) }
        #expect(try await bridge.next() == nil)
        #expect(try await bridge.next() == nil)
        let coverage = try await bridge.finish()
        #expect(coverage.attemptID == record.attemptID && coverage.sourceBytes == 4 && coverage.selectedRecords == 1)
        #expect(coverage.hasTerminalStageEvidence)
        do { _ = try await bridge.next(); Issue.record("read after finish") }
        catch let f as ContentFailure { #expect(f.code == .sourceSessionFinished) }
    }

    @Test func RECORD_BRIDGE_002_unregisteredAuthorizationAndDuplicateBridgeRefused() async throws {
        let budget = try bridgeBudget(), opening = try await authorizedOpening([48],budget:budget)
        let bridge = try _ContentMemoryJSONRecordBridge(opening:opening,budget:budget)
        do { _ = try _ContentMemoryJSONRecordBridge(opening:opening,budget:budget); Issue.record("second bridge claimed opening") }
        catch let f as ContentFailure { #expect(f.code == .concurrentSourceOperation) }
        #expect(budget.snapshot().primary == nil)
        _ = await bridge.abort()
        let other = try bridgeBudget(), registration = ContentJSONDecoder.memoryDocumentRegistration
        let registry = try _ContentMemoryJSONRegistry(budget:other,hostRegistry:.init(registrations:[registration]))
        let unpermitted = try registry.open(provider:"memory-bytes-v1",providerRevision:registry.providerRevision,
            format:registration.formatProfile,formatRevision:registry.completeFormatRevision,
            source:.init(exact:"s"),bytes:[48],maxUnit:1,budget:other)
        do { _ = try _ContentMemoryJSONRecordBridge(opening:unpermitted,budget:other); Issue.record("unpermitted opening claimed") }
        catch let f as ContentFailure { #expect(f.code == .sourcePermissionDenied) }
        _ = await unpermitted.coordinator.abort()
    }

    @Test func RECORD_BRIDGE_003_cancelAfterReadSuppressesRecordAndPreservesCause() async throws {
        let budget = try bridgeBudget(), opening = try await authorizedOpening(Array("null".utf8),budget:budget), pause = BridgePause()
        let bridge = try _ContentMemoryJSONRecordBridge(opening:opening,budget:budget)
        await bridge._setAfterNext { await pause.pause() }
        let pending = Task { try await bridge.next() }
        await pause.waitForCall()
        do { _ = try await bridge.next(); Issue.record("concurrent read accepted") }
        catch let f as ContentFailure { #expect(f.code == .concurrentSourceOperation) }
        _ = budget.observe(.cancelled,phase:.acquisition,signal:.sigterm)
        _ = await bridge.abort(); await pause.resume()
        do { _ = try await pending.value; Issue.record("cancelled record published") }
        catch let f as ContentFailure { #expect(f.code == .cancelled && f.signal == .sigterm) }
    }

    @Test func RECORD_BRIDGE_004_recordRetainsActualDecodedRegionAfterClose() async throws {
        let budget = try bridgeBudget()
        func obtain() async throws -> ContentSourceRecord {
            let opening = try await authorizedOpening(Array("null".utf8),budget:budget)
            let bridge = try _ContentMemoryJSONRecordBridge(opening:opening,budget:budget)
            let record = try #require(try await bridge.next())
            #expect(try await bridge.next() == nil)
            _ = try await bridge.finish()
            return record
        }
        var record: ContentSourceRecord? = try await obtain()
        budget.close()
        #expect(try record?.jsonPayload() == .null && budget.snapshot().live[.retainedBytes,default:0] > 0)
        record = nil
        #expect(budget.snapshot().live[.retainedBytes,default:0] == 0)
    }

    @Test func RECORD_BRIDGE_005_malformedTailCannotPublishRecordOrCoverage() async throws {
        let budget = try bridgeBudget(), opening = try await authorizedOpening(Array("null x".utf8),budget:budget)
        let bridge = try _ContentMemoryJSONRecordBridge(opening:opening,budget:budget)
        var cause: ContentFailure?
        do { _ = try await bridge.next(); Issue.record("malformed tail accepted") }
        catch let f as ContentFailure { cause = f; #expect(f.code == .sourceDataRejected) }
        do { _ = try await bridge.finish(); Issue.record("malformed source completed") }
        catch let f as ContentFailure { #expect(f.code == cause?.code && f.sequence == cause?.sequence) }
        _ = await bridge.abort()
    }

    @Test func RECORD_BRIDGE_006_foreignAttemptHeaderCannotIssueRecord() async throws {
        let budget = try bridgeBudget(), first = try await authorizedOpening(Array("null".utf8),budget:budget)
        let second = try await authorizedOpening(Array("null".utf8),budget:budget)
        let actual = try #require(try await first.coordinator.next())
        let foreign = try #require(second.header)
        do {
            _ = try ContentSourceRecord.registeredMemory(header:foreign,attempt:first.attempt,owner:actual,budget:budget)
            Issue.record("foreign attempt header issued a public record")
        } catch let f as ContentFailure { #expect(f.code == .evidenceMismatch) }
        _ = await first.coordinator.abort(); _ = await second.coordinator.abort()
    }
}
