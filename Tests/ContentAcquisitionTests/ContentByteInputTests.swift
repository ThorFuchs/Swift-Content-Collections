import Testing
@testable import ContentCollectionsCore
@testable import ContentCollectionsAcquisition

private func inputBudget(_ restrictions: [ContentBudgetMetric: UInt64] = [:]) throws -> _ContentBudgetLedger {
    var caps = ContentOperationalPolicy.defaults(for:.build).caps
    for (key,value) in restrictions { caps[key] = value }
    return .init(policy:try .init(caps:caps,deadlineMilliseconds:300000,cancellationQuantum:7),phase:.acquisition)
}
private func readBytes(_ chunk: ContentByteChunk) -> [UInt8] { chunk.withUnsafeBytes { Array($0) } }
private actor InputGate {
    private var entered = false
    private var arrival: CheckedContinuation<Void,Never>?
    private var released: CheckedContinuation<Void,Never>?
    func pause() async { entered = true; arrival?.resume(); arrival = nil; await withCheckedContinuation { released = $0 } }
    func wait() async { if entered { return }; await withCheckedContinuation { arrival = $0 } }
    func resume() { released?.resume(); released = nil }
}
@Suite struct ContentByteInputContracts {
    @Test func ACQ_INPUT_001_singleIteratorRetainsChunksAndRequiresEOF() async throws {
        let budget = try inputBudget()
        let (input,port) = try _ContentMemoryByteInputPort.memory(bytes:[1,2,3],maxUnit:2,budget:budget)
        var one = input.makeAsyncIterator(), two = input.makeAsyncIterator()
        do { _ = try await two.next(); Issue.record("second iterator accepted") }
        catch let f as ContentFailure { #expect(f.code == .concurrentSourceOperation) }
        let a = try #require(try await one.next())
        do { _ = try await port.finish(); Issue.record("unread tail accepted") }
        catch let f as ContentFailure { #expect(f.code == .sourceNotExhausted) }
        let b = try #require(try await one.next())
        #expect(a.sequence == 0 && readBytes(a) == [1,2] && b.sequence == 1 && readBytes(b) == [3])
        #expect(try await one.next() == nil)
        let summary = try await port.finish(); #expect(summary.units == 2 && summary.bytes == 3)
        budget.close(); #expect(readBytes(a) == [1,2] && budget.snapshot().live[.retainedBytes,default:0] > 0)
    }
    @Test func ACQ_INPUT_002_reentrantNextAndFinishAreRefused() async throws {
        let budget = try inputBudget(), gate = InputGate()
        let (input,port) = try _ContentMemoryByteInputPort.memory(bytes:[7],maxUnit:1,budget:budget)
        await port._setAfterClaim { await gate.pause() }
        let first = Task { var iterator = input.makeAsyncIterator(); return try await iterator.next() }
        await gate.wait()
        do { _ = try await port._testNext(); Issue.record("concurrent next accepted") }
        catch let f as ContentFailure { #expect(f.code == .concurrentSourceOperation) }
        do { _ = try await port.finish(); Issue.record("concurrent finish accepted") }
        catch let f as ContentFailure { #expect(f.code == .concurrentSourceOperation) }
        await gate.resume(); let value = try await first.value; #expect(value.map(readBytes) == [7])
        await port._setAfterClaim(nil); #expect(try await port._testNext() == nil)
        _ = try await port.finish()
    }
    @Test func ACQ_INPUT_003_abortRevokesSuspendedAndKeepsCause() async throws {
        let budget = try inputBudget(), gate = InputGate()
        let (input,port) = try _ContentMemoryByteInputPort.memory(bytes:[1],maxUnit:1,budget:budget)
        await port._setAfterClaim { await gate.pause() }
        let task = Task { var iterator = input.makeAsyncIterator(); return try await iterator.next() }
        await gate.wait(); _ = budget.observe(.cancelled,phase:.acquisition,signal:.sigterm)
        await port.abort(); await port.abort(); await gate.resume()
        do { _ = try await task.value; Issue.record("cancelled output escaped") }
        catch let f as ContentFailure { #expect(f.code == .cancelled && f.signal == .sigterm) }
        do { _ = try await port.finish(); Issue.record("failed operation finished") }
        catch let f as ContentFailure { #expect(f.code == .cancelled && f.signal == .sigterm) }
        #expect(budget.snapshot().spent[.sourceBytes,default:0] == 0)
    }
    @Test func ACQ_INPUT_004_capacityAndCancellationNeverLookLikeEOF() async throws {
        let b = try inputBudget([.sourceBytes:0]), (input,port) = try _ContentMemoryByteInputPort.memory(bytes:[9],maxUnit:1,budget:b)
        var iterator = input.makeAsyncIterator()
        do { _ = try await iterator.next(); Issue.record("quota became EOF") }
        catch let f as ContentFailure { #expect(f.code == .limitExceeded && f.resource?.limit == 0) }
        await port.abort()
        do { _ = try await port.finish(); Issue.record("failed source finished") }
        catch let f as ContentFailure { #expect(f.code == .limitExceeded) }
    }
    @Test func ACQ_INPUT_005_emptyEOFAndZeroUnitAdmission() async throws {
        let b = try inputBudget(), (input,port) = try _ContentMemoryByteInputPort.memory(bytes:[],maxUnit:1,budget:b)
        var iterator = input.makeAsyncIterator(); #expect(try await iterator.next() == nil)
        let result = try await port.finish(); #expect(result.units == 0 && result.bytes == 0)
        let other = try inputBudget()
        do { _ = try _ContentMemoryByteInputPort.memory(bytes:[],maxUnit:0,budget:other); Issue.record("zero configured maximum") }
        catch let f as ContentFailure { #expect(f.code == .invalidProfileConfiguration) }
    }
    @Test func ACQ_INPUT_006_lastChunkOwnerReleasesAfterAbort() async throws {
        let budget = try inputBudget()
        func receive() async throws -> ContentByteChunk {
            let (input,port) = try _ContentMemoryByteInputPort.memory(bytes:[8,9],maxUnit:2,budget:budget)
            var iterator = input.makeAsyncIterator()
            let chunk = try #require(try await iterator.next())
            await port.abort(); return chunk
        }
        var result: ContentByteChunk? = try await receive()
        budget.close()
        #expect(result.map(readBytes) == [8,9] && budget.snapshot().live[.retainedBytes,default:0] > 0)
        result = nil
        #expect(budget.snapshot().live[.retainedBytes,default:0] == 0)
    }

}
