import Testing
import JSON
@testable import ContentCollectionsCore
@testable import ContentCollectionsAcquisition
@testable import ContentCollectionsFormats

private func digestBudget(_ caps: [ContentBudgetMetric:UInt64] = [:]) throws -> _ContentBudgetLedger {
    var values = ContentOperationalPolicy.defaults(for:.build).caps
    for (key,value) in caps { values[key] = value }
    return .init(policy:try .init(caps:values,deadlineMilliseconds:300000,cancellationQuantum:7),phase:.acquisition)
}
@Suite struct MemorySourceDigestContracts {
    @Test func SOURCE_DIGEST_001_actualJSONAndScope() async throws {
        for (text,hash) in [("null","74234e98afe7498fb5daf1f36ac2d78acc339464f950703b8c019892f982b90b"),(" [] ","7e58d2487a2aaa36b6c1f57dbe1b513f1637fce9b58bb771797daa980dcdb3eb")] {
            for unit: UInt64 in [1,2,7] {
                let b = try digestBudget(), attempt = try _ContentMemorySourceAttempt.open(source:.init(exact:"source"),bytes:Array(text.utf8),maxUnit:unit,budget:b,hashBytes:true)
                let extractor = try _ContentMemoryJSONRootExtractor(attempt:attempt,budget:b)
                let record = try #require(try await extractor.next()); #expect(try await extractor.next() == nil)
                let completed = try await extractor.finish()
                let coverage = try _ContentMemoryJSONRootCoverage.validate(completion:completed,record:record,budget:b)
                #expect(completed.observedBlob?.description == "sha256:" + hash)
                #expect(coverage.observedBlob?.description == "sha256:" + hash && coverage.sourceBytes == UInt64(text.utf8.count))
            }
        }
    }
    @Test func SOURCE_DIGEST_002_emptyProviderAndNoImplicitHash() async throws {
        let b = try digestBudget(), cursor = try _ContentMemoryByteCursor(bytes:[],budget:b,hashBytes:true)
        #expect(try await cursor.next(maximumUnitBytes:1) == nil)
        let summary = try await cursor.finish()
        #expect(summary.bytes == 0 && summary.units == 0 && summary.observedBlob?.description == "sha256:e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855")
        let plain = try _ContentMemoryByteCursor(bytes:[],budget:try digestBudget())
        #expect(try await plain.next(maximumUnitBytes:1) == nil)
        let noHash = try await plain.finish(); #expect(noHash.observedBlob == nil)
    }
    @Test func SOURCE_DIGEST_003_ownedSnapshotSurvivesCallerMutation() async throws {
        let b = try digestBudget(); var original = Array("null".utf8)
        let attempt = try _ContentMemorySourceAttempt.open(source:.init(exact:"source"),bytes:original,maxUnit:2,budget:b,hashBytes:true)
        original[0] = 0x21
        let extractor = try _ContentMemoryJSONRootExtractor(attempt:attempt,budget:b)
        let record = try #require(try await extractor.next()); #expect(record.value == .null)
        #expect(try await extractor.next() == nil)
        let completed = try await extractor.finish()
        #expect(completed.observedBlob?.description == "sha256:74234e98afe7498fb5daf1f36ac2d78acc339464f950703b8c019892f982b90b")
    }
    @Test func SOURCE_DIGEST_004_exactAdmissionCap() async throws {
        for remaining: UInt64 in [5791,5792] {
            let b = try digestBudget(), cursor = try _ContentMemoryByteCursor(bytes:Array("null".utf8),budget:b,hashBytes:true)
            while try await cursor.next(maximumUnitBytes:2) != nil {}
            let snapshot = b.snapshot(), cap = try #require(snapshot.caps[.retainedBytes])
            let held = try b.reserve(.retainedBytes,amount:cap-snapshot.live[.retainedBytes,default:0]-remaining)
            if remaining == 5791 {
                do { _ = try await cursor.finish(); Issue.record("digest scratch over cap admitted") }
                catch let f as ContentFailure { #expect(f.code == .limitExceeded && f.resource?.metric == "retainedBytes") }
            } else {
                let summary = try await cursor.finish()
                #expect(summary.observedBlob?.description == "sha256:74234e98afe7498fb5daf1f36ac2d78acc339464f950703b8c019892f982b90b")
            }
            held.release()
        }
    }
    @Test func SOURCE_DIGEST_005_failedReadNeverIssuesHash() async throws {
        let b = try digestBudget(), cursor = try _ContentMemoryByteCursor(bytes:Array("null".utf8),budget:b,hashBytes:true)
        await cursor._setBeforePublication { throw ContentFailure(code:.cancelled,phase:.acquisition,signal:.sigterm) }
        do { _ = try await cursor.next(maximumUnitBytes:2); Issue.record("failed read yielded") }
        catch let f as ContentFailure { #expect(f.code == .cancelled && f.signal == .sigterm) }
        do { _ = try await cursor.finish(); Issue.record("failed read produced digest") }
        catch let f as ContentFailure { #expect(f.code == .cancelled && f.signal == .sigterm) }
        #expect(b.snapshot().spent[.sourceBytes,default:0] == 2)
    }
    @Test func SOURCE_DIGEST_006_ownedDigestSurvivesClose() async throws {
        let b = try digestBudget()
        func obtain() async throws -> _ContentMemoryByteSummary {
            let cursor = try _ContentMemoryByteCursor(bytes:[],budget:b,hashBytes:true)
            #expect(try await cursor.next(maximumUnitBytes:1) == nil)
            return try await cursor.finish()
        }
        var summary: _ContentMemoryByteSummary? = try await obtain()
        b.close(); #expect(summary?.observedBlob != nil && b.snapshot().live[.retainedBytes,default:0] > 0)
        summary = nil; #expect(b.snapshot().live[.retainedBytes,default:0] == 0)
    }
    @Test func SOURCE_DIGEST_007_failedNativeCallConsumesEscrow() async throws {
        let b = try digestBudget(), cursor = try _ContentMemoryByteCursor(bytes:Array("null".utf8),budget:b,hashBytes:true)
        while try await cursor.next(maximumUnitBytes:2) != nil {}
        let before = b.snapshot().spent[.workUnits,default:0]
        await cursor._setAfterDigestUpdate { throw b.observe(.cancelled,phase:.acquisition,signal:.sigterm) }
        do { _ = try await cursor.finish(); Issue.record("failed native digest produced a result") }
        catch let f as ContentFailure { #expect(f.code == .cancelled && f.signal == .sigterm) }
        let after = b.snapshot()
        #expect(after.spent[.workUnits,default:0] - before == 388)
        #expect(after.pending[.workUnits,default:0] == 0)
        do { _ = try await cursor.finish(); Issue.record("failed digest retried") }
        catch let f as ContentFailure { #expect(f.code == .cancelled && f.signal == .sigterm) }
    }
    @Test func SOURCE_DIGEST_008_invalidTailCannotIssueDigest() async throws {
        let b = try digestBudget(), attempt = try _ContentMemorySourceAttempt.open(source:.init(exact:"source"),bytes:Array("null !".utf8),maxUnit:2,budget:b,hashBytes:true)
        let extractor = try _ContentMemoryJSONRootExtractor(attempt:attempt,budget:b)
        do { _ = try await extractor.next(); Issue.record("invalid tail produced root") }
        catch let f as ContentFailure { #expect(f.code == .sourceDataRejected) }
        do { _ = try await attempt.port.finish(); Issue.record("invalid source produced digest") }
        catch let f as ContentFailure { #expect(f.code == .sourceDataRejected) }
    }
    @Test func SOURCE_DIGEST_009_crossQuantumExactVector() async throws {
        let b = try digestBudget(), text = "\"" + String(repeating:"a",count:2050) + "\""
        let attempt = try _ContentMemorySourceAttempt.open(source:.init(exact:"source"),bytes:Array(text.utf8),maxUnit:256,budget:b,hashBytes:true)
        let extractor = try _ContentMemoryJSONRootExtractor(attempt:attempt,budget:b)
        _ = try #require(try await extractor.next()); #expect(try await extractor.next() == nil)
        let result = try await extractor.finish()
        #expect(result.bytes == 2052 && result.observedBlob?.description == "sha256:8d6d10477adc2facfb5e69e2505d56958f42d7b133fbd89dca32b7e651638097")
    }
}
