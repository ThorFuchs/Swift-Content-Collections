import Testing
import JSON
@testable import ContentCollectionsCore
@testable import ContentCollectionsAcquisition
@testable import ContentCollectionsFormats

private func rootBudget(_ caps: [ContentBudgetMetric:UInt64] = [:]) throws -> _ContentBudgetLedger {
    var values = ContentOperationalPolicy.defaults(for:.build).caps
    for (key,value) in caps { values[key] = value }
    return .init(policy:try .init(caps:values,deadlineMilliseconds:300000,cancellationQuantum:7),phase:.acquisition)
}
private actor RootRendezvous {
    private var entered = false
    private var arrival: CheckedContinuation<Void,Never>?
    private var release: CheckedContinuation<Void,Never>?
    func pause() async { entered = true; arrival?.resume(); arrival = nil; await withCheckedContinuation { release = $0 } }
    func wait() async { if entered { return }; await withCheckedContinuation { arrival = $0 } }
    func resume() { release?.resume(); release = nil }
}
@Suite struct MemoryJSONRootExtractorContracts {
    @Test func ROOT_EXTRACT_001_actualRootAndFinalization() async throws {
        for bytes in ["null", "[]", "{}", "\"\""] {
            let b = try rootBudget(), attempt = try _ContentMemorySourceAttempt.open(source:.init(exact:"root"),bytes:Array(bytes.utf8),maxUnit:2,budget:b)
            let extractor = try _ContentMemoryJSONRootExtractor(attempt:attempt,budget:b)
            do { _ = try await extractor.finish(); Issue.record("early finish") }
            catch let f as ContentFailure { #expect(f.code == .sourceNotExhausted) }
            let record = try #require(try await extractor.next())
            #expect(record.sequence == 0 && record.belongs(to:attempt))
            switch bytes {
            case "null": #expect(record.value == .null)
            case "[]": if case .array(let array) = record.value { #expect(array.isEmpty) } else { Issue.record("empty array changed kind") }
            case "{}": if case .object(let object) = record.value { #expect(object.isEmpty) } else { Issue.record("empty object changed kind") }
            default: if case .string(let string) = record.value { #expect(string.isEmpty) } else { Issue.record("empty string changed kind") }
            }
            do { _ = try await extractor.finish(); Issue.record("undrained finish") }
            catch let f as ContentFailure { #expect(f.code == .sourceNotExhausted) }
            #expect(try await extractor.next() == nil)
            let summary = try await extractor.finish(); #expect(summary.bytes == UInt64(bytes.utf8.count))
        }
    }
    @Test func ROOT_EXTRACT_002_lateInvalidInputDoesNotReturnRecord() async throws {
        let b = try rootBudget(), attempt = try _ContentMemorySourceAttempt.open(source:.init(exact:"root"),bytes:Array("null !".utf8),maxUnit:1,budget:b)
        let extractor = try _ContentMemoryJSONRootExtractor(attempt:attempt,budget:b)
        do { _ = try await extractor.next(); Issue.record("invalid tail returned") }
        catch let f as ContentFailure { #expect(f.code == .sourceDataRejected) }
        do { _ = try await extractor.finish(); Issue.record("failed source finished") }
        catch let f as ContentFailure { #expect(f.code == .sourceDataRejected) }
    }
    @Test func ROOT_EXTRACT_003_concurrencyAndAbortAfterRead() async throws {
        let b = try rootBudget(), attempt = try _ContentMemorySourceAttempt.open(source:.init(exact:"root"),bytes:Array("null".utf8),maxUnit:2,budget:b)
        let extractor = try _ContentMemoryJSONRootExtractor(attempt:attempt,budget:b), r = RootRendezvous()
        await extractor._setAfterRead { await r.pause() }
        let task = Task { try await extractor.next() }; await r.wait()
        do { _ = try await extractor.next(); Issue.record("concurrent read") }
        catch let f as ContentFailure { #expect(f.code == .concurrentSourceOperation) }
        do { _ = try await extractor.finish(); Issue.record("concurrent finish") }
        catch let f as ContentFailure { #expect(f.code == .concurrentSourceOperation) }
        await extractor.abort(); await r.resume()
        do { _ = try await task.value; Issue.record("aborted record escaped") }
        catch let f as ContentFailure { #expect(f.code == .sourceSessionAborted) }
    }
    @Test func ROOT_EXTRACT_004_cancelFirstCauseAfterRead() async throws {
        let b = try rootBudget(), attempt = try _ContentMemorySourceAttempt.open(source:.init(exact:"root"),bytes:Array("null".utf8),maxUnit:2,budget:b)
        let extractor = try _ContentMemoryJSONRootExtractor(attempt:attempt,budget:b), r = RootRendezvous()
        await extractor._setAfterRead { await r.pause() }
        let task = Task { try await extractor.next() }; await r.wait()
        _ = b.observe(.cancelled,phase:.acquisition,signal:.sigterm); await extractor.abort(); await r.resume()
        do { _ = try await task.value; Issue.record("cancelled record escaped") }
        catch let f as ContentFailure { #expect(f.code == .cancelled && f.signal == .sigterm) }
    }
    @Test func ROOT_EXTRACT_005_foreignAttemptAndRetainedRecord() async throws {
        let b = try rootBudget()
        func obtain() async throws -> _ContentMemoryJSONRootRecord {
            let a = try _ContentMemorySourceAttempt.open(source:.init(exact:"root"),bytes:Array("null".utf8),maxUnit:4,budget:b)
            let foreign = try _ContentMemorySourceAttempt.open(source:.init(exact:"root"),bytes:[],maxUnit:1,budget:b)
            let extractor = try _ContentMemoryJSONRootExtractor(attempt:a,budget:b)
            let record = try #require(try await extractor.next())
            #expect(record.belongs(to:a) && !record.belongs(to:foreign))
            await extractor.abort(); return record
        }
        var record: _ContentMemoryJSONRootRecord? = try await obtain()
        b.close(); #expect(record?.value == .null && b.snapshot().live[.retainedBytes,default:0] > 0)
        record = nil; #expect(b.snapshot().live[.retainedBytes,default:0] == 0)
    }
    @Test func ROOT_EXTRACT_006_abortAfterProviderFinalizationSuppressesSummary() async throws {
        let b = try rootBudget(), attempt = try _ContentMemorySourceAttempt.open(source:.init(exact:"root"),bytes:Array("null".utf8),maxUnit:4,budget:b)
        let extractor = try _ContentMemoryJSONRootExtractor(attempt:attempt,budget:b), r = RootRendezvous()
        _ = try #require(try await extractor.next()); #expect(try await extractor.next() == nil)
        await extractor._setAfterFinish { await r.pause() }
        let task = Task { try await extractor.finish() }; await r.wait(); await extractor.abort(); await r.resume()
        do { _ = try await task.value; Issue.record("aborted summary escaped") }
        catch let f as ContentFailure { #expect(f.code == .sourceSessionAborted) }
    }
    @Test func ROOT_EXTRACT_007_foreignLedgerIsRejected() throws {
        let first = try rootBudget(), foreign = try rootBudget()
        let attempt = try _ContentMemorySourceAttempt.open(source:.init(exact:"root"),bytes:[1],maxUnit:1,budget:first)
        do { _ = try _ContentMemoryJSONRootExtractor(attempt:attempt,budget:foreign); Issue.record("foreign ledger accepted") }
        catch let f as ContentFailure { #expect(f.code == .evidenceMismatch) }
        #expect(first.snapshot().primary == nil)
    }
}
