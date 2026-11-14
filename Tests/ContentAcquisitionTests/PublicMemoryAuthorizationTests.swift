import Testing
@testable import ContentCollectionsCore
@testable import ContentCollectionsAcquisition
@testable import ContentCollectionsFormats

private func publicAuthBudget(_ caps: [ContentBudgetMetric:UInt64] = [:]) throws -> _ContentBudgetLedger {
    var policy = ContentOperationalPolicy.defaults(for:.build).caps
    for (metric,value) in caps { policy[metric] = value }
    return .init(policy:try .init(caps:policy,deadlineMilliseconds:300000,cancellationQuantum:7),phase:.admission)
}
private actor PublicAuthRecorder {
    var request: (ContentSourceSpecification, ContentSourceAttemptID)?
    func accept(_ specification: ContentSourceSpecification, _ attemptID: ContentSourceAttemptID) { request = (specification,attemptID) }
}
private struct PublicAllow: ContentSourceAuthorizer {
    let recorder: PublicAuthRecorder
    func authorize(specification: ContentSourceSpecification, attemptID: ContentSourceAttemptID) async throws -> ContentSourceSpecification.AuthorizationDecision {
        await recorder.accept(specification,attemptID)
        return .allow
    }
}
private struct PublicDeny: ContentSourceAuthorizer {
    func authorize(specification: ContentSourceSpecification, attemptID: ContentSourceAttemptID) async throws -> ContentSourceSpecification.AuthorizationDecision {
        .deny
    }
}
private actor PublicAuthPause {
    private var entered = false
    private var arrival: CheckedContinuation<Void,Never>?
    private var release: CheckedContinuation<Void,Never>?
    func waitForCall() async { if entered { return }; await withCheckedContinuation { arrival = $0 } }
    func pause() async { entered = true; arrival?.resume(); arrival = nil; await withCheckedContinuation { release = $0 } }
    func resume() { release?.resume(); release = nil }
}
private struct PublicSuspend: ContentSourceAuthorizer {
    let pause: PublicAuthPause
    func authorize(specification: ContentSourceSpecification, attemptID: ContentSourceAttemptID) async throws -> ContentSourceSpecification.AuthorizationDecision { await pause.pause(); return .allow }
}

@Suite struct PublicMemoryAuthorizationContracts {
    @Test func PUBLIC_AUTH_001_admittedPublicPortBindsRealSessionAndCoverage() async throws {
        let budget = try publicAuthBudget(), registration = try ContentJSONDecoder.memoryDocumentRegistration(name:"configured",configurationRevision:Array(repeating:8,count:32))
        let host = try ContentSourceRegistry(registrations:[registration])
        let registry = try _ContentMemoryJSONRegistry(budget:budget,hostRegistry:host,selectedRegistration:registration)
        let spec = try ContentSourceSpecification(sourceID:.init(exact:"é"),registration:registration,maximumInputBytes:4,maximumUnitBytes:2,hashesInput:true)
        let admission = try registry.prepareAuthorization(specification:spec,budget:budget)
        let recorder = PublicAuthRecorder()
        let permit = try await admission.authorize(using:PublicAllow(recorder:recorder))
        let (observed,attemptID) = try #require(await recorder.request)
        #expect(permit.attemptID == attemptID)
        #expect(observed.sourceID == spec.sourceID && observed.registration == registration)
        #expect(observed.maximumInputBytes == 4 && observed.maximumUnitBytes == 2 && observed.hashesInput)
        #expect(observed.consistency == .singleCapturedInput)
        #expect(budget.snapshot().spent[.sources,default:0] == 1 && budget.snapshot().spent[.attempts,default:0] == 1)
        let opening = try registry.openAuthorized(grant:permit,bytes:Array("null".utf8),budget:budget)
        #expect(opening.header?.attemptID == attemptID)
        #expect(budget.snapshot().spent[.stages,default:0] == 3)
        let record = try #require(try await opening.coordinator.next())
        #expect(budget.snapshot().spent[.records,default:0] == 1)
        #expect(record.attemptID == attemptID)
        #expect(try await opening.coordinator.next() == nil)
        let coverage = try await opening.coordinator.finish()
        try coverage.verify(record:record,budget:budget)
        #expect(coverage.attemptID == attemptID && coverage.sourceBytes == 4 && coverage.selectedRecords == 1 && coverage.observedBlob != nil)
        #expect(coverage.hasTerminalStageEvidence)
    }

    @Test func PUBLIC_AUTH_002_denialIsTerminalAndConsumesAdmission() async throws {
        let budget = try publicAuthBudget(), registration = ContentJSONDecoder.memoryDocumentRegistration
        let registry = try _ContentMemoryJSONRegistry(budget:budget,hostRegistry:.init(registrations:[registration]))
        let spec = try ContentSourceSpecification(sourceID:.init(exact:"s"),registration:registration,maximumInputBytes:4,maximumUnitBytes:1)
        let admission = try registry.prepareAuthorization(specification:spec,budget:budget)
        do { _ = try await admission.authorize(using:PublicDeny()); Issue.record("denial issued permit") }
        catch let f as ContentFailure { #expect(f.code == .sourcePermissionDenied) }
        #expect(budget.snapshot().spent[.sources,default:0] == 1 && budget.snapshot().spent[.attempts,default:0] == 1)
        #expect(budget.snapshot().spent[.sourceBytes,default:0] == 0)
    }

    @Test func PUBLIC_AUTH_003_foreignSelectionRefusedBeforeAttempt() throws {
        let budget = try publicAuthBudget()
        let first = try ContentJSONDecoder.memoryDocumentRegistration(name:"first",configurationRevision:Array(repeating:1,count:32))
        let other = try ContentJSONDecoder.memoryDocumentRegistration(name:"second",configurationRevision:Array(repeating:2,count:32))
        let registry = try _ContentMemoryJSONRegistry(budget:budget,hostRegistry:.init(registrations:[first,other]),selectedRegistration:first)
        let spec = try ContentSourceSpecification(sourceID:.init(exact:"s"),registration:other,maximumInputBytes:4,maximumUnitBytes:1)
        do { _ = try registry.prepareAuthorization(specification:spec,budget:budget); Issue.record("foreign selection accepted") }
        catch let f as ContentFailure { #expect(f.code == .incompatibleAdapterProfile) }
        #expect(budget.snapshot().spent[.sources,default:0] == 0 && budget.snapshot().spent[.attempts,default:0] == 0)
    }

    @Test func PUBLIC_AUTH_004_ancestorAdmissionCapsBeforeCallback() throws {
        for metric: ContentBudgetMetric in [.sources,.attempts] {
            let parent = try publicAuthBudget([metric:0]), child = try parent.child([:])
            let registration = ContentJSONDecoder.memoryDocumentRegistration
            let registry = try _ContentMemoryJSONRegistry(budget:child,hostRegistry:.init(registrations:[registration]))
            let spec = try ContentSourceSpecification(sourceID:.init(exact:"s"),registration:registration,maximumInputBytes:4,maximumUnitBytes:1)
            do { _ = try registry.prepareAuthorization(specification:spec,budget:child); Issue.record("zero ancestor cap admitted") }
            catch let f as ContentFailure { #expect(f.code == .limitExceeded && f.resource?.metric == metric.rawValue) }
            #expect(parent.snapshot().spent[.sourceBytes,default:0] == 0)
            #expect(parent.snapshot().spent[metric,default:0] == 0)
        }
    }

    @Test func PUBLIC_AUTH_005_latePublicHostReturnPreservesCancellation() async throws {
        let budget = try publicAuthBudget(), registration = ContentJSONDecoder.memoryDocumentRegistration, pause = PublicAuthPause()
        let registry = try _ContentMemoryJSONRegistry(budget:budget,hostRegistry:.init(registrations:[registration]))
        let spec = try ContentSourceSpecification(sourceID:.init(exact:"s"),registration:registration,maximumInputBytes:4,maximumUnitBytes:1)
        let admission = try registry.prepareAuthorization(specification:spec,budget:budget)
        let pending = Task { try await admission.authorize(using:PublicSuspend(pause:pause)) }
        await pause.waitForCall(); _ = budget.observe(.cancelled,phase:.acquisition,signal:.sigterm); await pause.resume()
        do { _ = try await pending.value; Issue.record("cancelled host return issued permit") }
        catch let f as ContentFailure { #expect(f.code == .cancelled && f.signal == .sigterm) }
        #expect(budget.snapshot().spent[.sourceBytes,default:0] == 0)
    }

    @Test func PUBLIC_AUTH_006_configurationBoundariesAndZeroAreExplicit() throws {
        let registration = ContentJSONDecoder.memoryDocumentRegistration
        #expect(try ContentSourceSpecification(sourceID:.init(exact:"s"),registration:registration,maximumInputBytes:0,maximumUnitBytes:1).maximumInputBytes == 0)
        #expect(try ContentSourceSpecification(sourceID:.init(exact:"s"),registration:registration,maximumInputBytes:8_388_608,maximumUnitBytes:1).maximumInputBytes == 8_388_608)
        for (bytes,unit): (UInt64,UInt64) in [(8_388_609,1),(1,0)] {
            do { _ = try ContentSourceSpecification(sourceID:.init(exact:"s"),registration:registration,maximumInputBytes:bytes,maximumUnitBytes:unit); Issue.record("invalid public configuration accepted") }
            catch let f as ContentFailure { #expect(f.code == .invalidProfileConfiguration) }
        }
    }

    @Test func PUBLIC_AUTH_007_hostRetainedSpecificationOwnsAdmittedAliases() async throws {
        let budget = try publicAuthBudget()
        func obtain() async throws -> ContentSourceSpecification {
            let registration = ContentJSONDecoder.memoryDocumentRegistration
            let registry = try _ContentMemoryJSONRegistry(budget:budget,hostRegistry:.init(registrations:[registration]))
            let spec = try ContentSourceSpecification(sourceID:.init(exact:"owned"),registration:registration,maximumInputBytes:4,maximumUnitBytes:1)
            let admission = try registry.prepareAuthorization(specification:spec,budget:budget), recorder = PublicAuthRecorder()
            _ = try await admission.authorize(using:PublicAllow(recorder:recorder))
            return try #require(await recorder.request).0
        }
        var retained: ContentSourceSpecification? = try await obtain()
        budget.close()
        #expect(retained?.sourceID.exact == "owned" && budget.snapshot().live[.retainedBytes,default:0] > 0)
        retained = nil
        #expect(budget.snapshot().live[.retainedBytes,default:0] == 0)
    }

    @Test func PUBLIC_AUTH_008_stageAndRecordAncestorsDenyBeforePublication() async throws {
        for metric: ContentBudgetMetric in [.stages,.records] {
            let parent = try publicAuthBudget([metric:metric == .stages ? 2 : 0]), child = try parent.child([:])
            let registration = ContentJSONDecoder.memoryDocumentRegistration
            let registry = try _ContentMemoryJSONRegistry(budget:child,hostRegistry:.init(registrations:[registration]))
            let spec = try ContentSourceSpecification(sourceID:.init(exact:"s"),registration:registration,maximumInputBytes:4,maximumUnitBytes:2)
            let auth = try registry.prepareAuthorization(specification:spec,budget:child)
            let permit = try await auth.authorize(using:PublicAllow(recorder:PublicAuthRecorder()))
            do {
                let opening = try registry.openAuthorized(grant:permit,bytes:Array("null".utf8),budget:child)
                _ = try await opening.coordinator.next()
                Issue.record("ancestor stage or record cap bypassed")
            } catch let f as ContentFailure { #expect(f.code == .limitExceeded && f.resource?.metric == metric.rawValue) }
            #expect(parent.snapshot().primary?.code == .limitExceeded)
            if metric == .records { #expect(parent.snapshot().spent[.records,default:0] == 0) }
            else { #expect(parent.snapshot().spent[.stages,default:0] == 2 && parent.snapshot().spent[.sourceBytes,default:0] == 0) }
        }
    }

    @Test func PUBLIC_AUTH_009_publicGrantCopiesShareOneConsumption() async throws {
        let budget = try publicAuthBudget(), registration = ContentJSONDecoder.memoryDocumentRegistration
        let registry = try _ContentMemoryJSONRegistry(budget:budget,hostRegistry:.init(registrations:[registration]))
        let spec = try ContentSourceSpecification(sourceID:.init(exact:"s"),registration:registration,maximumInputBytes:1,maximumUnitBytes:1)
        let auth = try registry.prepareAuthorization(specification:spec,budget:budget)
        let grant = try await auth.authorize(using:PublicAllow(recorder:PublicAuthRecorder())), alias = grant
        let opening = try registry.openAuthorized(grant:grant,bytes:[48],budget:budget)
        #expect(grant.attemptID == alias.attemptID && opening.header?.attemptID == grant.attemptID)
        do { _ = try registry.openAuthorized(grant:alias,bytes:[48],budget:budget); Issue.record("copied public grant issued another opening") }
        catch let f as ContentFailure { #expect(f.code == .concurrentSourceOperation) }
        #expect(budget.snapshot().primary == nil)
        _ = await opening.coordinator.abort()
    }

    @Test func PUBLIC_AUTH_010_grantRetainsItsAttemptAndAuthorityUntilLastAlias() async throws {
        let budget = try publicAuthBudget()
        func obtain() async throws -> ContentSourceGrant {
            let registration = ContentJSONDecoder.memoryDocumentRegistration
            let registry = try _ContentMemoryJSONRegistry(budget:budget,hostRegistry:.init(registrations:[registration]))
            let spec = try ContentSourceSpecification(sourceID:.init(exact:"s"),registration:registration,maximumInputBytes:4,maximumUnitBytes:1)
            let auth = try registry.prepareAuthorization(specification:spec,budget:budget)
            return try await auth.authorize(using:PublicAllow(recorder:PublicAuthRecorder()))
        }
        var grant: ContentSourceGrant? = try await obtain()
        var alias = grant
        budget.close()
        #expect(grant?.attemptID == alias?.attemptID && budget.snapshot().live[.retainedBytes,default:0] > 0)
        grant = nil
        #expect(alias != nil && budget.snapshot().live[.retainedBytes,default:0] > 0)
        alias = nil
        #expect(budget.snapshot().live[.retainedBytes,default:0] == 0)
    }

    @Test func PUBLIC_AUTH_011_cancelAfterPrivatePermitPreventsPublicGrant() async throws {
        let budget = try publicAuthBudget(), registration = ContentJSONDecoder.memoryDocumentRegistration, pause = PublicAuthPause()
        let registry = try _ContentMemoryJSONRegistry(budget:budget,hostRegistry:.init(registrations:[registration]))
        let spec = try ContentSourceSpecification(sourceID:.init(exact:"s"),registration:registration,maximumInputBytes:4,maximumUnitBytes:1)
        let admission = try registry.prepareAuthorization(specification:spec,budget:budget)
        await admission._setAfterAuthorization { await pause.pause() }
        let pending = Task { try await admission.authorize(using:PublicAllow(recorder:PublicAuthRecorder())) }
        await pause.waitForCall()
        _ = budget.observe(.cancelled,phase:.acquisition,signal:.sigterm)
        await pause.resume()
        do { _ = try await pending.value; Issue.record("cancelled boundary issued public grant") }
        catch let failure as ContentFailure { #expect(failure.code == .cancelled && failure.signal == .sigterm) }
        #expect(budget.snapshot().spent[.sourceBytes,default:0] == 0)
    }
}
