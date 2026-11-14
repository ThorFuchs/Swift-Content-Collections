import Testing
@testable import ContentCollectionsCore
@testable import ContentCollectionsAcquisition
@testable import ContentCollectionsFormats

private func authorizationBudget() throws -> _ContentBudgetLedger {
    .init(policy:try .init(caps:ContentOperationalPolicy.defaults(for:.build).caps,
                          deadlineMilliseconds:300000,cancellationQuantum:7),phase:.admission)
}
private func authorizationRegistry(_ budget: _ContentBudgetLedger) throws -> _ContentMemoryJSONRegistry {
    let registration = ContentJSONDecoder.memoryDocumentRegistration
    return try .init(budget:budget,hostRegistry:.init(registrations:[registration]))
}
private actor AuthorizationRendezvous {
    private var entered = false
    private var arrival: CheckedContinuation<Void,Never>?
    private var release: CheckedContinuation<Void,Never>?
    func pause() async { entered = true; arrival?.resume(); arrival = nil; await withCheckedContinuation { release = $0 } }
    func wait() async { if entered { return }; await withCheckedContinuation { arrival = $0 } }
    func resume() { release?.resume(); release = nil }
}
private actor SeenRequest {
    var value: _ContentMemoryAuthorizationRequest?
    func put(_ request: _ContentMemoryAuthorizationRequest) { value = request }
}
private struct HostError: Error {}

@Suite struct MemoryHostAuthorizationContracts {
    @Test func MEMORY_HOST_AUTH_001_actualDecisionBindsAttemptAndRealJSONRoute() async throws {
        let budget = try authorizationBudget(), registry = try authorizationRegistry(budget)
        let authorization = try registry.prepareAuthorization(source:.init(exact:"source"),maximumInputBytes:4,maximumUnitBytes:2,hashBytes:true,budget:budget)
        let seen = SeenRequest()
        let permit = try await authorization.authorize { await seen.put($0) }
        let request = try #require(await seen.value)
        #expect(request.sourceID.exact == "source" && request.maximumInputBytes == 4 && request.maximumUnitBytes == 2 && request.hashesInput)
        #expect(request.registration == ContentJSONDecoder.memoryDocumentRegistration)
        let opening = try registry.openAuthorized(permit:permit,bytes:Array("null".utf8),budget:budget)
        let header = try #require(opening.header)
        #expect(header.attemptID == request.attemptID && opening.attempt.attemptID == request.attemptID)
        let record = try #require(try await opening.coordinator.next())
        #expect(record.attemptID == request.attemptID)
        #expect(try await opening.coordinator.next() == nil)
        let coverage = try await opening.coordinator.finish()
        try coverage.verify(record:record,budget:budget)
        do { _ = try registry.openAuthorized(permit:permit,bytes:[48],budget:budget); Issue.record("permit used twice") }
        catch let f as ContentFailure { #expect(f.code == .concurrentSourceOperation) }
    }

    @Test func MEMORY_HOST_AUTH_002_denialAndUnknownErrorNeverOpenInput() async throws {
        for deny in [true,false] {
            let budget = try authorizationBudget(), registry = try authorizationRegistry(budget)
            let auth = try registry.prepareAuthorization(source:.init(exact:"s"),maximumInputBytes:20,maximumUnitBytes:1,budget:budget)
            let before = budget.snapshot().spent[.sourceBytes,default:0]
            do {
                _ = try await auth.authorize { _ in
                    if deny { throw ContentFailure(code:.sourcePermissionDenied,phase:.admission) }
                    throw HostError()
                }
                Issue.record("denied host decision issued a permit")
            } catch let f as ContentFailure { #expect(f.code == (deny ? .sourcePermissionDenied : .upstreamFailure)) }
            #expect(budget.snapshot().spent[.sourceBytes,default:0] == before)
            do { _ = try await auth.authorize { _ in }; Issue.record("failed decision retried") }
            catch let f as ContentFailure { #expect(f.code == .concurrentSourceOperation) }
        }
    }

    @Test func MEMORY_HOST_AUTH_003_reentryAndLateCancellationCannotIssue() async throws {
        let budget = try authorizationBudget(), registry = try authorizationRegistry(budget), pause = AuthorizationRendezvous()
        let auth = try registry.prepareAuthorization(source:.init(exact:"s"),maximumInputBytes:4,maximumUnitBytes:1,budget:budget)
        let pending = Task { try await auth.authorize { _ in await pause.pause() } }
        await pause.wait()
        do { _ = try await auth.authorize { _ in }; Issue.record("concurrent decision issued") }
        catch let f as ContentFailure { #expect(f.code == .concurrentSourceOperation) }
        _ = budget.observe(.cancelled,phase:.acquisition,signal:.sigterm)
        await pause.resume()
        do { _ = try await pending.value; Issue.record("late host return issued") }
        catch let f as ContentFailure { #expect(f.code == .cancelled && f.signal == .sigterm) }
        #expect(budget.snapshot().primary?.signal == .sigterm)
        #expect(budget.snapshot().spent[.sourceBytes,default:0] == 0)
    }

    @Test func MEMORY_HOST_AUTH_004_foreignSelectionAndLedgerCannotConsume() async throws {
        let budget = try authorizationBudget(), registry = try authorizationRegistry(budget)
        let other = try authorizationRegistry(budget), foreign = try authorizationBudget()
        let auth = try registry.prepareAuthorization(source:.init(exact:"s"),maximumInputBytes:4,maximumUnitBytes:1,budget:budget)
        let permit = try await auth.authorize { _ in }
        do { _ = try other.openAuthorized(permit:permit,bytes:[48],budget:budget); Issue.record("foreign selection accepted") }
        catch let f as ContentFailure { #expect(f.code == .evidenceMismatch) }
        #expect(budget.snapshot().spent[.sourceBytes,default:0] == 0)
        let independent = try authorizationRegistry(foreign)
        do { _ = try independent.openAuthorized(permit:permit,bytes:[48],budget:foreign); Issue.record("foreign ledger accepted") }
        catch let f as ContentFailure { #expect(f.code == .evidenceMismatch) }
    }

    @Test func MEMORY_HOST_AUTH_005_zeroExactOverflowAndOneShot() async throws {
        for limit: UInt64 in [0,1] {
            let budget = try authorizationBudget(), registry = try authorizationRegistry(budget)
            let auth = try registry.prepareAuthorization(source:.init(exact:"s"),maximumInputBytes:limit,maximumUnitBytes:1,budget:budget)
            let permit = try await auth.authorize { _ in }
            let opening = try registry.openAuthorized(permit:permit,bytes:Array(repeating:48,count:Int(limit)),budget:budget)
            #expect(opening.attempt.memoryByteCount == limit)
            _ = await opening.coordinator.abort()
        }
        let budget = try authorizationBudget(), registry = try authorizationRegistry(budget)
        let auth = try registry.prepareAuthorization(source:.init(exact:"s"),maximumInputBytes:0,maximumUnitBytes:1,budget:budget)
        let permit = try await auth.authorize { _ in }
        let before = budget.snapshot().live[.retainedBytes,default:0]
        do { _ = try registry.openAuthorized(permit:permit,bytes:[48],budget:budget); Issue.record("cap exceeded") }
        catch let f as ContentFailure { #expect(f.code == .sourceLimitExceeded) }
        #expect(budget.snapshot().spent[.sourceBytes,default:0] == 0)
        #expect(budget.snapshot().live[.retainedBytes,default:0] == before)
    }

    @Test func MEMORY_HOST_AUTH_006_escapedRequestAndPermitRetainRegionsAfterClose() async throws {
        let budget = try authorizationBudget()
        func obtain() async throws -> (_ContentMemoryHostPermit, _ContentMemoryAuthorizationRequest) {
            let registry = try authorizationRegistry(budget), seen = SeenRequest()
            let auth = try registry.prepareAuthorization(source:.init(exact:"owned"),maximumInputBytes:4,maximumUnitBytes:2,budget:budget)
            let permit = try await auth.authorize { await seen.put($0) }
            return (permit,try #require(await seen.value))
        }
        var pair: (_ContentMemoryHostPermit, _ContentMemoryAuthorizationRequest)? = try await obtain()
        budget.close()
        #expect(pair?.1.sourceID.exact == "owned" && budget.snapshot().live[.retainedBytes,default:0] > 0)
        pair = nil
        #expect(budget.snapshot().live[.retainedBytes,default:0] == 0)
    }

    @Test func MEMORY_HOST_AUTH_007_simultaneousOpenConsumesPermitOnce() async throws {
        let budget = try authorizationBudget(), registry = try authorizationRegistry(budget)
        let auth = try registry.prepareAuthorization(source:.init(exact:"s"),maximumInputBytes:1,maximumUnitBytes:1,budget:budget)
        let permit = try await auth.authorize { _ in }
        let outcomes = await withTaskGroup(of: Bool.self,returning: [Bool].self) { group in
            for _ in 0..<2 {
                group.addTask {
                    do {
                        let opening = try registry.openAuthorized(permit:permit,bytes:[48],budget:budget)
                        _ = await opening.coordinator.abort()
                        return true
                    } catch { return false }
                }
            }
            var result: [Bool] = []
            for await value in group { result.append(value) }
            return result
        }
        #expect(outcomes.filter { $0 }.count == 1 && outcomes.count == 2)
        #expect(budget.snapshot().primary == nil)
    }

    @Test func MEMORY_HOST_AUTH_008_ancestorClampsAndInvalidCapsPrecedeHost() async throws {
        let parent = try authorizationBudget(), child = try parent.child([.logicalIdentifierUTF8Bytes:64])
        let registry = try authorizationRegistry(child)
        do {
            _ = try registry.prepareAuthorization(source:.init(exact:String(repeating:"a",count:65)),maximumInputBytes:4,maximumUnitBytes:1,budget:child)
            Issue.record("ancestor identifier cap bypassed")
        } catch let f as ContentFailure { #expect(f.code == .limitExceeded && f.resource?.limit == 64) }
        #expect(parent.snapshot().primary?.code == .limitExceeded && parent.snapshot().spent[.sourceBytes,default:0] == 0)
        for (input,unit): (UInt64,UInt64) in [(8_388_609,1),(1,0)] {
            let budget = try authorizationBudget(), registry = try authorizationRegistry(budget)
            do { _ = try registry.prepareAuthorization(source:.init(exact:"s"),maximumInputBytes:input,maximumUnitBytes:unit,budget:budget); Issue.record("invalid cap admitted") }
            catch let f as ContentFailure { #expect(f.code == .invalidProfileConfiguration) }
            #expect(budget.snapshot().spent[.sourceBytes,default:0] == 0)
        }
    }
}
