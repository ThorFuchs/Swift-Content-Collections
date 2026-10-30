import Testing
@testable import ContentCollectionsCore
@testable import ContentCollectionsAcquisition

private func cursorBudget(_ caps: [ContentBudgetMetric: UInt64] = [:]) throws -> _ContentBudgetLedger {
    var all = ContentOperationalPolicy.defaults(for: .build).caps
    for (metric, value) in caps { all[metric] = value }
    return .init(policy: try .init(caps: all, deadlineMilliseconds: 300000, cancellationQuantum: 7), phase: .acquisition)
}
@Suite struct MemoryByteCursorContracts {
    @Test func ACQ_MEM_001_demandExhaustionAndRetainedChunks() async throws {
        let budget = try cursorBudget(), cursor = try _ContentMemoryByteCursor(bytes: [0,1,2,3,4], budget: budget)
        do { _ = try await cursor.finish(); Issue.record("early finish accepted") }
        catch let f as ContentFailure { #expect(f.code == .sourceNotExhausted) }
        var a: _ContentMemoryByteChunk? = try await cursor.next(maximumUnitBytes: 2)
        let b = try #require(try await cursor.next(maximumUnitBytes: 2))
        let c = try #require(try await cursor.next(maximumUnitBytes: 2))
        #expect(a?.bytes == [0,1] && b.bytes == [2,3] && c.bytes == [4])
        #expect(a?.sequence == 0 && b.sequence == 1 && c.sequence == 2)
        #expect(try await cursor.next(maximumUnitBytes: 0) == nil)
        let summary = try await cursor.finish()
        #expect(summary.units == 3 && summary.bytes == 5 && budget.snapshot().spent[.sourceBytes,default:0] == 5)
        budget.close(); let retained = budget.snapshot().live[.retainedBytes,default:0]
        #expect(retained > 0); a = nil
        #expect(budget.snapshot().live[.retainedBytes,default:0] < retained && b.bytes == [2,3])
        do { _ = try await cursor.finish(); Issue.record("double finish") }
        catch let f as ContentFailure { #expect(f.code == .sourceSessionFinished) }
    }
    @Test func ACQ_MEM_002_emptyAndZeroUnitCapAreDistinct() async throws {
        let emptyBudget = try cursorBudget(), empty = try _ContentMemoryByteCursor(bytes: [], budget: emptyBudget)
        #expect(try await empty.next(maximumUnitBytes: 0) == nil)
        let summary = try await empty.finish(); #expect(summary.units == 0 && summary.bytes == 0)
        let b = try cursorBudget(), cursor = try _ContentMemoryByteCursor(bytes: [8], budget: b)
        do { _ = try await cursor.next(maximumUnitBytes: 0); Issue.record("zero capacity produced a unit") }
        catch let f as ContentFailure { #expect(f.code == .sourceLimitExceeded) }
        await cursor.abort()
        do { _ = try await cursor.finish(); Issue.record("failed source finished") }
        catch let f as ContentFailure { #expect(f.code == .sourceLimitExceeded) }
    }
    @Test func ACQ_MEM_003_sharedAncestorCapAndFullDebit() async throws {
        let b = try cursorBudget([.sourceBytes: 3]), a = try _ContentMemoryByteCursor(bytes: [1,2], budget: b), c = try _ContentMemoryByteCursor(bytes: [3,4], budget: b)
        #expect(try await a.next(maximumUnitBytes: 2)?.bytes == [1,2])
        do { _ = try await c.next(maximumUnitBytes: 2); Issue.record("ancestor limit bypassed") }
        catch let f as ContentFailure { #expect(f.code == .limitExceeded && f.resource?.limit == 3) }
        #expect(b.snapshot().spent[.sourceBytes,default:0] == 2)
        await a.abort(); await c.abort()
    }
    @Test func ACQ_MEM_004_lateCancellationNoOutputAndFirstCause() async throws {
        let b = try cursorBudget(), cursor = try _ContentMemoryByteCursor(bytes: [1,2,3], budget: b)
        await cursor._setBeforePublication { _ = b.observe(.cancelled, phase: .acquisition, signal: .sigterm) }
        do { _ = try await cursor.next(maximumUnitBytes: 3); Issue.record("cancelled chunk escaped") }
        catch let f as ContentFailure { #expect(f.code == .cancelled && f.signal == .sigterm) }
        #expect(b.snapshot().spent[.sourceBytes,default:0] == 3)
        await cursor.abort(); await cursor.abort()
        do { _ = try await cursor.next(maximumUnitBytes: 3); Issue.record("failure forgotten") }
        catch let f as ContentFailure { #expect(f.code == .cancelled && f.signal == .sigterm) }
        #expect(b.snapshot().live[.retainedBytes,default:0] == 0)
    }
    @Test func ACQ_MEM_005_abortPreservesPreviouslyReturnedLease() async throws {
        let b = try cursorBudget(), cursor = try _ContentMemoryByteCursor(bytes: [4,5,6], budget: b)
        var chunk: _ContentMemoryByteChunk? = try await cursor.next(maximumUnitBytes: 2)
        await cursor.abort(); await cursor.abort(); b.close()
        #expect(chunk?.bytes == [4,5] && b.snapshot().live[.retainedBytes,default:0] > 0)
        do { _ = try await cursor.next(maximumUnitBytes: 2); Issue.record("aborted source returned data") }
        catch let f as ContentFailure { #expect(f.code == .sourceSessionAborted) }
        chunk = nil; #expect(b.snapshot().live[.retainedBytes,default:0] == 0)
    }
    @Test func ACQ_MEM_006_exactRetentionAndOneBelowFailBeforeDebit() async throws {
        for limit: UInt64 in [1029, 1030] {
            let b = try cursorBudget([.retainedBytes:limit]), cursor = try _ContentMemoryByteCursor(bytes:[1,2,3],budget:b)
            if limit == 1030 {
                var chunk: _ContentMemoryByteChunk? = try await cursor.next(maximumUnitBytes:3)
                #expect(chunk?.bytes == [1,2,3] && b.snapshot().spent[.sourceBytes,default:0] == 3)
                await cursor.abort(); chunk = nil
                #expect(b.snapshot().live[.retainedBytes,default:0] == 0)
            } else {
                do { _ = try await cursor.next(maximumUnitBytes:3); Issue.record("over-cap chunk issued") }
                catch let f as ContentFailure { #expect(f.code == .limitExceeded && f.resource?.limit == limit) }
                #expect(b.snapshot().spent[.sourceBytes,default:0] == 0 && b.snapshot().live[.retainedBytes,default:0] == 0)
            }
        }
    }
    @Test func ACQ_MEM_007_privateChunkCeilingAndConcurrentDemand() async throws {
        let b = try cursorBudget(), input = Array(repeating:UInt8(42),count:262145)
        let cursor = try _ContentMemoryByteCursor(bytes:input,budget:b)
        async let first = cursor.next(maximumUnitBytes:UInt64.max)
        async let second = cursor.next(maximumUnitBytes:UInt64.max)
        let chunks = try await [first,second].compactMap { $0 }
        #expect(chunks.count == 2 && chunks.map(\.sequence).sorted() == [0,1])
        #expect(chunks.map { $0.bytes.count }.sorted() == [1,262144])
        #expect(try await cursor.next(maximumUnitBytes:1) == nil)
        let summary = try await cursor.finish(); #expect(summary.bytes == 262145 && summary.units == 2)
    }
    @Test func ACQ_MEM_008_cancelAfterEOFDoesNotBecomeSuccessfulFinish() async throws {
        let b = try cursorBudget(), cursor = try _ContentMemoryByteCursor(bytes:[],budget:b)
        #expect(try await cursor.next(maximumUnitBytes:1) == nil)
        _ = b.observe(.cancelled,phase:.acquisition,signal:.sigterm)
        do { _ = try await cursor.next(maximumUnitBytes:1); Issue.record("cancelled EOF returned") }
        catch let f as ContentFailure { #expect(f.code == .cancelled && f.signal == .sigterm) }
        do { _ = try await cursor.finish(); Issue.record("cancelled source finished") }
        catch let f as ContentFailure { #expect(f.code == .cancelled && f.signal == .sigterm) }
    }

}
