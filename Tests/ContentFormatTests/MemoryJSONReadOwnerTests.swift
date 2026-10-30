import Testing
import JSON
@testable import ContentCollectionsCore
@testable import ContentCollectionsAcquisition
@testable import ContentCollectionsFormats

private func readBudget() throws -> _ContentBudgetLedger {
    .init(policy:try .init(caps:ContentOperationalPolicy.defaults(for:.build).caps,deadlineMilliseconds:300000,cancellationQuantum:7),phase:.acquisition)
}
private actor ReadGate {
    private var entered = false
    private var arrival: CheckedContinuation<Void,Never>?
    private var release: CheckedContinuation<Void,Never>?
    func pause() async { entered = true; arrival?.resume(); arrival = nil; await withCheckedContinuation { release = $0 } }
    func wait() async { if entered { return }; await withCheckedContinuation { arrival = $0 } }
    func resume() { release?.resume(); release = nil }
}
@Suite struct MemoryJSONReadOwnerContracts {
    @Test func JSON_OWNER_001_realRootAndProviderFinalization() async throws {
        let b = try readBudget(), owner = try _ContentMemoryJSONReadOwner(bytes:Array(#"{"b":2,"a":null}"#.utf8),maxUnit:3,budget:b)
        let value = try #require(try await owner.next())
        guard case .object(let object) = value.value else { Issue.record("wrong root"); return }
        #expect(object.map { $0.key.string } == ["b","a"] && object.last?.value == .null)
        do { _ = try await owner.finish(); Issue.record("finish before decoder EOF") }
        catch let f as ContentFailure { #expect(f.code == .sourceNotExhausted) }
        #expect(try await owner.next() == nil)
        let summary = try await owner.finish(); #expect(summary.bytes == 16 && summary.units == 6)
        do { _ = try await owner.finish(); Issue.record("double finish") }
        catch let f as ContentFailure { #expect(f.code == .sourceSessionFinished) }
    }
    @Test func JSON_OWNER_002_badTailNeverYieldsOrFinishes() async throws {
        let b = try readBudget(), owner = try _ContentMemoryJSONReadOwner(bytes:Array(#"{"ok":true} !"#.utf8),maxUnit:2,budget:b)
        do { _ = try await owner.next(); Issue.record("bad tail yielded") }
        catch let f as ContentFailure { #expect(f.code == .sourceDataRejected) }
        do { _ = try await owner.finish(); Issue.record("bad source finished") }
        catch let f as ContentFailure { #expect(f.code == .sourceDataRejected) }
        #expect(b.snapshot().spent[.workUnits,default:0] >= 8_000_000)
    }
    @Test func JSON_OWNER_003_abortRevokesPostDecoderOutput() async throws {
        let b = try readBudget(), owner = try _ContentMemoryJSONReadOwner(bytes:Array("true".utf8),maxUnit:2,budget:b), gate = ReadGate()
        await owner._setAfterDecode { await gate.pause() }
        let operation = Task { try await owner.next() }
        await gate.wait()
        do { _ = try await owner.next(); Issue.record("concurrent demand accepted") }
        catch let f as ContentFailure { #expect(f.code == .concurrentSourceOperation) }
        do { _ = try await owner.finish(); Issue.record("concurrent finish accepted") }
        catch let f as ContentFailure { #expect(f.code == .concurrentSourceOperation) }
        await owner.abort(); await gate.resume()
        do { _ = try await operation.value; Issue.record("late value escaped") }
        catch let f as ContentFailure { #expect(f.code == .sourceSessionAborted) }
        do { _ = try await owner.next(); Issue.record("aborted owner resumed") }
        catch let f as ContentFailure { #expect(f.code == .sourceSessionAborted) }
    }
    @Test func JSON_OWNER_004_cancelFirstCauseAndOutputLease() async throws {
        let b = try readBudget(), owner = try _ContentMemoryJSONReadOwner(bytes:Array("null".utf8),maxUnit:1,budget:b)
        let value = try #require(try await owner.next()); #expect(value.value == .null)
        _ = b.observe(.cancelled,phase:.acquisition,signal:.sigterm); await owner.abort()
        do { _ = try await owner.next(); Issue.record("cancelled owner resumed") }
        catch let f as ContentFailure { #expect(f.code == .cancelled && f.signal == .sigterm) }
        b.close(); #expect(value.value == .null && b.snapshot().live[.retainedBytes,default:0] >= 33_554_432)
    }
    @Test func JSON_OWNER_005_abortAfterProviderFinishSuppressesCounts() async throws {
        let b = try readBudget(), owner = try _ContentMemoryJSONReadOwner(bytes:Array("true".utf8),maxUnit:4,budget:b), gate = ReadGate()
        _ = try await owner.next(); #expect(try await owner.next() == nil)
        await owner._setAfterProviderFinish { await gate.pause() }
        let operation = Task { try await owner.finish() }
        await gate.wait()
        do { _ = try await owner.next(); Issue.record("next raced finish") }
        catch let f as ContentFailure { #expect(f.code == .concurrentSourceOperation) }
        await owner.abort(); await gate.resume()
        do { _ = try await operation.value; Issue.record("post-abort counts escaped") }
        catch let f as ContentFailure { #expect(f.code == .sourceSessionAborted) }
    }
    @Test func JSON_OWNER_006_finalOutputRetainsAndReleasesAncestry() async throws {
        let b = try readBudget()
        func obtain() async throws -> _ContentJSONDocumentValue {
            let owner = try _ContentMemoryJSONReadOwner(bytes:Array("null".utf8),maxUnit:1,budget:b)
            let value = try #require(try await owner.next()); #expect(try await owner.next() == nil)
            _ = try await owner.finish(); return value
        }
        var value: _ContentJSONDocumentValue? = try await obtain()
        b.close(); #expect(value?.value == .null && b.snapshot().live[.retainedBytes,default:0] >= 33_554_432)
        value = nil; #expect(b.snapshot().live[.retainedBytes,default:0] == 0)
    }
    @Test func JSON_OWNER_007_underfundedAdmissionNeverConsumesInput() async throws {
        var caps = ContentOperationalPolicy.defaults(for:.build).caps; caps[.workUnits] = 7_999_999
        let b = _ContentBudgetLedger(policy:try .init(caps:caps,deadlineMilliseconds:300000,cancellationQuantum:7),phase:.acquisition)
        do { _ = try _ContentMemoryJSONReadOwner(bytes:Array("true".utf8),maxUnit:1,budget:b); Issue.record("underfunded owner admitted") }
        catch let f as ContentFailure { #expect(f.code == .limitExceeded) }
        #expect(b.snapshot().spent[.sourceBytes,default:0] == 0)
    }

}
