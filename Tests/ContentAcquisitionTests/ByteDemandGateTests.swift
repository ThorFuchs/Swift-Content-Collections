import Testing
import JSON
@testable import ContentCollectionsCore
@testable import ContentCollectionsAcquisition
@testable import ContentCollectionsFormats

private func gateBudget() throws -> _ContentBudgetLedger {
    .init(policy:try .init(caps:ContentOperationalPolicy.defaults(for:.build).caps,deadlineMilliseconds:300000,cancellationQuantum:7),phase:.acquisition)
}
private actor DemandGateRendezvous {
    private var entered = false
    private var arrival: CheckedContinuation<Void,Never>?
    private var release: CheckedContinuation<Void,Never>?
    func pause() async { entered = true; arrival?.resume(); arrival = nil; await withCheckedContinuation { release = $0 } }
    func wait() async { if entered { return }; await withCheckedContinuation { arrival = $0 } }
    func resume() { release?.resume(); release = nil }
}
@Suite struct ByteDemandGateContracts {
    @Test func ACQ_TOKEN_001_noDemandOutsideActiveOperation() async throws {
        let b = try gateBudget(), (input,gate,port) = try _ContentMemoryByteInputPort.operationBoundMemory(bytes:[4],maxUnit:1,budget:b)
        var iterator = input.makeAsyncIterator()
        do { _ = try await iterator.next(); Issue.record("unowned input pulled") }
        catch let f as ContentFailure { #expect(f.code == .sourceSessionAborted) }
        let token = try await gate.begin(), chunk = try #require(try await iterator.next())
        #expect(chunk.withUnsafeBytes { Array($0) } == [4])
        try await gate.end(token)
        do { _ = try await iterator.next(); Issue.record("closed operation pulled") }
        catch let f as ContentFailure { #expect(f.code == .sourceSessionAborted) }
        let next = try await gate.begin(); #expect(try await iterator.next() == nil); try await gate.end(next)
        let summary = try await port.finish(); #expect(summary.bytes == 1 && summary.units == 1)
    }
    @Test func ACQ_TOKEN_002_foreignTokenCannotEndRealOperation() async throws {
        let a = try gateBudget(), b = try gateBudget()
        let (_,gateA,_) = try _ContentMemoryByteInputPort.operationBoundMemory(bytes:[],maxUnit:1,budget:a)
        let (_,gateB,_) = try _ContentMemoryByteInputPort.operationBoundMemory(bytes:[],maxUnit:1,budget:b)
        let one = try await gateA.begin(), foreign = try await gateB.begin()
        do { try await gateA.end(foreign); Issue.record("foreign token accepted") }
        catch let f as ContentFailure { #expect(f.code == .evidenceMismatch) }
        #expect(a.snapshot().primary == nil)
        try await gateA.end(one); try await gateB.end(foreign); await gateA.revoke(); await gateB.revoke()
    }
    @Test func ACQ_TOKEN_003_activePullRejectsConcurrentEndAndDemand() async throws {
        let b = try gateBudget(), (input,gate,port) = try _ContentMemoryByteInputPort.operationBoundMemory(bytes:[8],maxUnit:1,budget:b)
        let rendezvous = DemandGateRendezvous(); await port._setAfterClaim { await rendezvous.pause() }
        let token = try await gate.begin()
        let task = Task { var iterator = input.makeAsyncIterator(); return try await iterator.next() }
        await rendezvous.wait()
        do { try await gate.end(token); Issue.record("operation ended during pull") }
        catch let f as ContentFailure { #expect(f.code == .concurrentSourceOperation) }
        do { _ = try await gate.begin(); Issue.record("overlapping operation accepted") }
        catch let f as ContentFailure { #expect(f.code == .concurrentSourceOperation) }
        await rendezvous.resume(); let result = try await task.value; #expect(result?.count == 1)
        try await gate.end(token); await gate.revoke()
    }
    @Test func ACQ_TOKEN_004_revocationPreventsLateChunk() async throws {
        let b = try gateBudget(), (input,gate,port) = try _ContentMemoryByteInputPort.operationBoundMemory(bytes:[3],maxUnit:1,budget:b)
        let rendezvous = DemandGateRendezvous(); await port._setAfterClaim { await rendezvous.pause() }
        let token = try await gate.begin()
        let task = Task { var iterator = input.makeAsyncIterator(); return try await iterator.next() }
        await rendezvous.wait(); await gate.revoke(); await rendezvous.resume()
        do { _ = try await task.value; Issue.record("revoked chunk escaped") }
        catch let f as ContentFailure { #expect(f.code == .sourceSessionAborted) }
        do { try await gate.end(token); Issue.record("revoked token accepted") }
        catch let f as ContentFailure { #expect(f.code == .sourceSessionAborted) }
        #expect(b.snapshot().spent[.sourceBytes,default:0] == 0)
    }
    @Test func ACQ_TOKEN_005_realJSONPullUsesOneActiveOperation() async throws {
        let b = try gateBudget(), (input,gate,port) = try _ContentMemoryByteInputPort.operationBoundMemory(bytes:Array(#"{"ok":true}"#.utf8),maxUnit:2,budget:b)
        let decoder = try _ContentJSONDocumentDecoder(input:input,budget:b)
        let token = try await gate.begin(), result = try #require(try await decoder.next())
        guard case .object(let object) = result.value else { Issue.record("wrong root"); return }
        #expect(object.first?.key.string == "ok" && object.first?.value == .boolean(true))
        try await gate.end(token)
        let next = try await gate.begin(); #expect(try await decoder.next() == nil); try await gate.end(next)
        let summary = try await port.finish(); #expect(summary.bytes == 11 && summary.units == 6)
    }
    @Test func ACQ_TOKEN_006_cancelBeforeRevokeKeepsFirstCause() async throws {
        let b = try gateBudget(), (input,gate,port) = try _ContentMemoryByteInputPort.operationBoundMemory(bytes:[3],maxUnit:1,budget:b)
        let rendezvous = DemandGateRendezvous(); await port._setAfterClaim { await rendezvous.pause() }
        _ = try await gate.begin()
        let task = Task { var iterator = input.makeAsyncIterator(); return try await iterator.next() }
        await rendezvous.wait(); _ = b.observe(.cancelled,phase:.acquisition,signal:.sigterm)
        await gate.revoke(); await rendezvous.resume()
        do { _ = try await task.value; Issue.record("cancelled token emitted") }
        catch let f as ContentFailure { #expect(f.code == .cancelled && f.signal == .sigterm) }
        do { _ = try await gate.begin(); Issue.record("cancelled gate reopened") }
        catch let f as ContentFailure { #expect(f.code == .cancelled && f.signal == .sigterm) }
    }
    @Test func ACQ_TOKEN_007_exactTokenRetentionAndOneBelow() async throws {
        for limit: UInt64 in [3200,3201] {
            var caps = ContentOperationalPolicy.defaults(for:.build).caps; caps[.retainedBytes] = limit
            let b = _ContentBudgetLedger(policy:try .init(caps:caps,deadlineMilliseconds:300000,cancellationQuantum:7),phase:.acquisition)
            let (_,gate,_) = try _ContentMemoryByteInputPort.operationBoundMemory(bytes:[1],maxUnit:1,budget:b)
            if limit == 3201 {
                let token = try await gate.begin(); #expect(b.snapshot().live[.retainedBytes,default:0] == limit)
                try await gate.end(token); await gate.revoke()
            } else {
                do { _ = try await gate.begin(); Issue.record("token over cap admitted") }
                catch let f as ContentFailure { #expect(f.code == .limitExceeded && f.resource?.limit == limit) }
                #expect(b.snapshot().spent[.sourceBytes,default:0] == 0)
                await gate.revoke()
            }
        }
    }
    @Test func ACQ_TOKEN_008_retainedTokenKeepsAncestryAfterClose() async throws {
        let b = try gateBudget()
        func obtain() async throws -> _ContentByteDemandToken {
            let (_,gate,_) = try _ContentMemoryByteInputPort.operationBoundMemory(bytes:[],maxUnit:1,budget:b)
            let token = try await gate.begin(); try await gate.end(token); await gate.revoke(); return token
        }
        var token: _ContentByteDemandToken? = try await obtain()
        b.close(); #expect(token != nil && b.snapshot().live[.retainedBytes,default:0] > 0)
        token = nil; #expect(b.snapshot().live[.retainedBytes,default:0] == 0)
    }
    @Test func ACQ_TOKEN_009_realParserLateFailureNeverCompletes() async throws {
        let b = try gateBudget(), (input,gate,_) = try _ContentMemoryByteInputPort.operationBoundMemory(bytes:Array(#"{"ok":true} !"#.utf8),maxUnit:2,budget:b)
        let decoder = try _ContentJSONDocumentDecoder(input:input,budget:b), token = try await gate.begin()
        do { _ = try await decoder.next(); Issue.record("invalid tail emitted") }
        catch let f as ContentFailure { #expect(f.code == .sourceDataRejected) }
        do { try await gate.end(token); Issue.record("failed operation ended successfully") }
        catch let f as ContentFailure { #expect(f.code == .sourceDataRejected) }
        await gate.revoke()
    }

}
