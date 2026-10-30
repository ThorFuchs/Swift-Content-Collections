import Testing
@testable import ContentCollectionsCore
@testable import ContentCollectionsAcquisition

private func pumpBudget() throws -> _ContentBudgetLedger {
    .init(policy:try .init(caps:ContentOperationalPolicy.defaults(for:.build).caps,deadlineMilliseconds:300000,cancellationQuantum:7),phase:.acquisition)
}
private actor PumpGate {
    private var arrived = false
    private var arrival: CheckedContinuation<Void,Never>?
    private var release: CheckedContinuation<Void,Never>?
    func pause() async {
        arrived = true; arrival?.resume(); arrival = nil
        await withCheckedContinuation { release = $0 }
    }
    func waitUntilArrived() async {
        if arrived { return }
        await withCheckedContinuation { arrival = $0 }
    }
    func resume() { release?.resume(); release = nil }
}
@Suite struct MemoryBytePumpContracts {
    @Test func ACQ_PUMP_001_demandAndFinishAreExclusiveAcrossAwait() async throws {
        let b = try pumpBudget(), pump = try _ContentMemoryBytePump(bytes:[1,2],budget:b), gate = PumpGate()
        await pump._setAfterClaim { await gate.pause() }
        let first = Task { try await pump.next(maximumUnitBytes:2) }
        await gate.waitUntilArrived()
        do { _ = try await pump.next(maximumUnitBytes:2); Issue.record("concurrent demand accepted") }
        catch let f as ContentFailure { #expect(f.code == .concurrentSourceOperation) }
        do { _ = try await pump.finish(); Issue.record("concurrent finish accepted") }
        catch let f as ContentFailure { #expect(f.code == .concurrentSourceOperation) }
        await gate.resume(); let chunk = try await first.value
        #expect(chunk?.bytes == [1,2])
        await pump._setAfterClaim(nil)
        #expect(try await pump.next(maximumUnitBytes:2) == nil)
        let summary = try await pump.finish(); #expect(summary.units == 1 && summary.bytes == 2)
    }
    @Test func ACQ_PUMP_002_abortRevokesSuspendedOutputAndKeepsLeaseTruth() async throws {
        let b = try pumpBudget(), pump = try _ContentMemoryBytePump(bytes:[1,2],budget:b), gate = PumpGate()
        await pump._setAfterClaim { await gate.pause() }
        let first = Task { try await pump.next(maximumUnitBytes:2) }
        await gate.waitUntilArrived(); await pump.abort(); await pump.abort(); await gate.resume()
        do { _ = try await first.value; Issue.record("late output escaped") }
        catch let f as ContentFailure { #expect(f.code == .sourceSessionAborted) }
        do { _ = try await pump.next(maximumUnitBytes:2); Issue.record("aborted pump resumed") }
        catch let f as ContentFailure { #expect(f.code == .sourceSessionAborted) }
        #expect(b.snapshot().spent[.sourceBytes,default:0] == 0 && b.snapshot().live[.retainedBytes,default:0] == 0)
    }
    @Test func ACQ_PUMP_003_cancellationFirstCauseSurvivesAbort() async throws {
        let b = try pumpBudget(), pump = try _ContentMemoryBytePump(bytes:[1],budget:b), gate = PumpGate()
        await pump._setAfterClaim { await gate.pause() }
        let first = Task { try await pump.next(maximumUnitBytes:1) }
        await gate.waitUntilArrived(); _ = b.observe(.cancelled,phase:.acquisition,signal:.sigterm)
        await pump.abort(); await gate.resume()
        do { _ = try await first.value; Issue.record("cancelled output escaped") }
        catch let f as ContentFailure { #expect(f.code == .cancelled && f.signal == .sigterm) }
        do { _ = try await pump.finish(); Issue.record("cancelled pump finished") }
        catch let f as ContentFailure { #expect(f.code == .cancelled && f.signal == .sigterm) }
        #expect(b.snapshot().live[.retainedBytes,default:0] == 0)
    }
    @Test func ACQ_PUMP_004_abortAfterCursorFinishPreventsPublication() async throws {
        let b = try pumpBudget(), pump = try _ContentMemoryBytePump(bytes:[],budget:b), gate = PumpGate()
        #expect(try await pump.next(maximumUnitBytes:1) == nil)
        await pump._setAfterFinish { await gate.pause() }
        let finishing = Task { try await pump.finish() }
        await gate.waitUntilArrived()
        do { _ = try await pump.next(maximumUnitBytes:1); Issue.record("concurrent demand during finish") }
        catch let f as ContentFailure { #expect(f.code == .concurrentSourceOperation) }
        await pump.abort(); await gate.resume()
        do { _ = try await finishing.value; Issue.record("aborted finish escaped") }
        catch let f as ContentFailure { #expect(f.code == .sourceSessionAborted) }
        #expect(b.snapshot().live[.retainedBytes,default:0] == 0)
    }

}
