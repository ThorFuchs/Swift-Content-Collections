import Testing
import JSON
@testable import ContentCollectionsCore
@testable import ContentCollectionsStorage

private enum ExposureRequestFixture {
    static func ledger(_ caps: [ContentBudgetMetric:UInt64] = [:]) throws -> _ContentBudgetLedger {
        var values = ContentOperationalPolicy.defaults(for:.hostRequest).caps
        for (k,v) in caps { values[k] = v }
        return .init(policy:try .init(caps:values,deadlineMilliseconds:300000),phase:.admission)
    }
    static func revision() throws -> ContentRevisionID { try .init(verifiedBytes:Array(repeating:1,count:32)) }
    static func plan(_ bindings: [ContentExposureBindingRequest], limits: ContentExposureLimits = .defaults) throws -> ContentExposurePlan {
        .init(bindings:bindings,hostPolicyRevision:try revision(),limits:limits)
    }
    static func binding(_ name: JSONKey = "a", _ selection: ContentExposureSelection = .value(collection:.init(exact:"c"),path:.init()), representations:[ContentExposureBindingRequest.Representation] = []) -> ContentExposureBindingRequest {
        .init(name:name,selection:selection,representations:representations)
    }
    static func failure(_ code: ContentFailureCode, _ body: () throws -> Void) {
        do { try body(); Issue.record("expected typed refusal") }
        catch let failure as ContentFailure { #expect(failure.code == code) }
        catch { Issue.record("unexpected failure type") }
    }
}
@Suite struct ExposureRequestContracts {
    @Test func EXP_REQ_001_allSixConcreteSelectorsAndZeroFullMembership() throws {
        let b = try ExposureRequestFixture.ledger()
        let selections: [ContentExposureSelection] = [.value(collection:.init(exact:"c"),path:.init(segments:[.property(""),.property("0"),.index(0)])),.entry(collection:.init(exact:"c"),id:.init(exact:"exact")),.completeRecords(collection:.init(exact:"c"),maximumRecords:0),.completeView(view:.init(exact:"v"),maximumRecords:0),.recordPage(collection:.init(exact:"c"),count:1,continuation:nil),.viewPage(view:.init(exact:"v"),count:1,continuation:nil)]
        let requests = selections.enumerated().map { ExposureRequestFixture.binding(JSONKey("b\($0.offset)"),$0.element) }
        let admitted = try _ContentExposureRequestAdmission.admit(ExposureRequestFixture.plan(requests),budget:b)
        #expect(admitted.plan.bindings.map(\.name) == requests.map(\.name))
        if case .none = admitted.plan.descriptorVisibility {} else { Issue.record("descriptor default changed") }
        #expect(b.snapshot().spent[.operations] == 1) // Only descendant metadata admission; no read operations.
        #expect(b.snapshot().spent[.deliveredBytes,default:0] == 0)
    }
    @Test func EXP_REQ_002_exactUnicodeNamesAndDuplicateRefusal() throws {
        let b = try ExposureRequestFixture.ledger()
        let r = try _ContentExposureRequestAdmission.admit(ExposureRequestFixture.plan([ExposureRequestFixture.binding("é"),ExposureRequestFixture.binding("e\u{301}")]),budget:b)
        #expect(r.plan.bindings.count == 2)
        let duplicate = try ExposureRequestFixture.ledger()
        ExposureRequestFixture.failure(.invalidExposurePlan) { _ = try _ContentExposureRequestAdmission.admit(ExposureRequestFixture.plan([ExposureRequestFixture.binding("a"),ExposureRequestFixture.binding("a")]),budget:duplicate) }
        #expect(duplicate.snapshot().live[.retainedBytes,default:0] == 0)
    }
    @Test func EXP_REQ_003_bindingNameInclusiveBytesAndNoLiquidIdentifierPolicy() throws {
        for n in [0,128,129] {
            let b = try ExposureRequestFixture.ledger(), p = try ExposureRequestFixture.plan([ExposureRequestFixture.binding(JSONKey(String(repeating:"x",count:n)))])
            if n == 128 { let r = try _ContentExposureRequestAdmission.admit(p,budget:b); #expect(r.plan.bindings.count == 1) }
            else { ExposureRequestFixture.failure(n == 0 ? .invalidExposurePlan : .exposureLimitExceeded) { _ = try _ContentExposureRequestAdmission.admit(p,budget:b) } }
        }
        let r = try _ContentExposureRequestAdmission.admit(ExposureRequestFixture.plan([ExposureRequestFixture.binding("not a Liquid root.$descriptor")]),budget:ExposureRequestFixture.ledger())
        #expect(r.plan.bindings.count == 1)
    }
    @Test func EXP_REQ_004_zeroEmptyAndOverBindingCapsFailBeforeRetention() throws {
        for requests in [[],[ExposureRequestFixture.binding(),ExposureRequestFixture.binding("b")]] {
            let b = try ExposureRequestFixture.ledger()
            ExposureRequestFixture.failure(requests.isEmpty ? .invalidExposurePlan : .exposureLimitExceeded) { _ = try _ContentExposureRequestAdmission.admit(ExposureRequestFixture.plan(requests,limits:.defaults.tightened([.bindings:1])),budget:b) }
            #expect(b.snapshot().live[.retainedBytes,default:0] == 0)
        }
    }
    @Test func EXP_REQ_005_representationOrderDispositionAndDuplicateExactName() throws {
        let a = ContentExposureBindingRequest.Representation(name:.init(exact:"é"),context:.plainText,disposition:.omitWhenUnavailable)
        let c = ContentExposureBindingRequest.Representation(name:.init(exact:"e\u{301}"),context:.htmlText)
        let r = try _ContentExposureRequestAdmission.admit(ExposureRequestFixture.plan([ExposureRequestFixture.binding(representations:[a,c])]),budget:ExposureRequestFixture.ledger())
        #expect(r.plan.bindings[0].representations.map(\.name) == [a.name,c.name])
        ExposureRequestFixture.failure(.invalidExposurePlan) { _ = try _ContentExposureRequestAdmission.admit(ExposureRequestFixture.plan([ExposureRequestFixture.binding(representations:[a,a])]),budget:ExposureRequestFixture.ledger()) }
        ExposureRequestFixture.failure(.exposureLimitExceeded) { _ = try _ContentExposureRequestAdmission.admit(ExposureRequestFixture.plan([ExposureRequestFixture.binding(representations:[a])],limits:.defaults.tightened([.representationSlots:0])),budget:ExposureRequestFixture.ledger()) }
    }
    @Test func EXP_REQ_006_pagePositiveCountFullZeroAndOverflow() throws {
        for selection: ContentExposureSelection in [.recordPage(collection:.init(exact:"c"),count:0,continuation:nil),.completeRecords(collection:.init(exact:"c"),maximumRecords:UInt64.max),.value(collection:.init(exact:"c"),path:.init(segments:[.index(UInt64.max)]))] {
            ExposureRequestFixture.failure(.invalidExposurePlan) { _ = try _ContentExposureRequestAdmission.admit(ExposureRequestFixture.plan([ExposureRequestFixture.binding("x",selection)]),budget:ExposureRequestFixture.ledger()) }
        }
        ExposureRequestFixture.failure(.exposureLimitExceeded) { _ = try _ContentExposureRequestAdmission.admit(ExposureRequestFixture.plan([ExposureRequestFixture.binding("x",.completeView(view:.init(exact:"v"),maximumRecords:1001))]),budget:ExposureRequestFixture.ledger()) }
    }
    @Test func EXP_REQ_007_pathAndIdentifierActualAncestorClamp() throws {
        for n in [18,19] {
            let b = try ExposureRequestFixture.ledger([.typedPathEncodedBytes:UInt64(n)])
            let p = try ExposureRequestFixture.plan([ExposureRequestFixture.binding("x",.value(collection:.init(exact:"c"),path:.init(segments:[.property("ab")])) )])
            if n == 19 { let a = try _ContentExposureRequestAdmission.admit(p,budget:b); #expect(a.plan.bindings.count == 1) }
            else { ExposureRequestFixture.failure(.exposureLimitExceeded) { _ = try _ContentExposureRequestAdmission.admit(p,budget:b) }; #expect(b.snapshot().primary?.resource == nil) }
        }
        ExposureRequestFixture.failure(.exposureLimitExceeded) { _ = try _ContentExposureRequestAdmission.admit(ExposureRequestFixture.plan([ExposureRequestFixture.binding()]),budget:ExposureRequestFixture.ledger([.logicalIdentifierUTF8Bytes:0])) }
    }
    @Test func EXP_REQ_008_residentAdmissionInclusiveAndLeaseAfterClose() throws {
        let p = try ExposureRequestFixture.plan([ExposureRequestFixture.binding()])
        let probe = try _ContentExposureRequestAdmission.admit(p,budget:ExposureRequestFixture.ledger())
        let amount = probe.reservedBytes+8192
        let b = try ExposureRequestFixture.ledger([.retainedBytes:amount])
        var admitted: _ContentExposureRequestAdmission? = try .admit(p,budget:b)
        #expect(b.snapshot().live[.retainedBytes] == amount)
        admitted?.close(); b.close()
        #expect(admitted?.plan.bindings.count == 1)
        #expect(b.snapshot().live[.retainedBytes] == amount)
        withExtendedLifetime(admitted) {}; admitted = nil
        #expect(b.snapshot().live[.retainedBytes] == 0)
        let small = try ExposureRequestFixture.ledger([.retainedBytes:amount-1])
        ExposureRequestFixture.failure(.limitExceeded) { _ = try _ContentExposureRequestAdmission.admit(p,budget:small) }
        #expect(small.snapshot().live[.retainedBytes] == 0)
    }
    @Test func EXP_REQ_009_siblingsAndCancelBeforeReturnHaveNoPartialOutput() throws {
        let p = try ExposureRequestFixture.plan([ExposureRequestFixture.binding()])
        let probe = try _ContentExposureRequestAdmission.admit(p,budget:ExposureRequestFixture.ledger())
        let b = try ExposureRequestFixture.ledger([.retainedBytes:probe.reservedBytes+16384])
        let a = try _ContentExposureRequestAdmission.admit(p,budget:b)
        ExposureRequestFixture.failure(.limitExceeded) { _ = try _ContentExposureRequestAdmission.admit(p,budget:b) }
        #expect(b.snapshot().live[.retainedBytes] == a.reservedBytes+8192)
        let cancelled = try ExposureRequestFixture.ledger(); var reached = 0
        ExposureRequestFixture.failure(.cancelled) { _ = try _ContentExposureRequestAdmission.admit(p,budget:cancelled,checkpoint:{ reached += 1; if reached == 5 { cancelled.observe(.cancelled,phase:.admission) } }) }
        #expect(reached == 5); #expect(cancelled.snapshot().live[.retainedBytes] == 0)
        #expect(cancelled.snapshot().spent[.workUnits,default:0] > 0)
    }
    @Test func EXP_REQ_010_missingPolicyAndVisibilityStayExplicitNoPlanRevisionMinted() throws {
        let request = ContentExposureBindingRequest(name:"x",selection:.value(collection:.init(exact:"c"),path:.init()),missing:.omitIfMissing)
        let revision = try ExposureRequestFixture.revision()
        let p = ContentExposurePlan(bindings:[request],hostPolicyRevision:revision,descriptorVisibility:.publicDescriptor(fields:[],policyRevision:revision))
        let a = try _ContentExposureRequestAdmission.admit(p,budget:ExposureRequestFixture.ledger())
        if case .omitIfMissing = a.plan.bindings[0].missing {} else { Issue.record("missing policy lost") }
        if case .publicDescriptor(let fields,let r) = a.plan.descriptorVisibility { #expect(fields.isEmpty && r == revision) } else { Issue.record("admitted empty became none") }
    }
    @Test func EXP_REQ_011_headerShapedContinuationCannotBypassMissingSCCC() throws {
        let rev = try ExposureRequestFixture.revision()
        let binding = _ContentPageBinding(storeID:try .init(verifiedBytes:Array(repeating:1,count:16)),generationID:try .init(verifiedBytes:Array(repeating:2,count:16)),scopeID:.init(exact:"s"),selection:.records(.init(exact:"c")),definitionRevision:rev,orderRevision:rev,readProfileRevision:rev)
        let b = try ExposureRequestFixture.ledger()
        let token = try ContentPageContinuation(verifiedBytes:[83,67,67,67,0,1],binding:binding,nextPosition:0,population:1,retention:b.reserve(.retainedBytes,amount:1024),budget:b)
        ExposureRequestFixture.failure(.dependencyUnavailable) { _ = try _ContentExposureRequestAdmission.admit(ExposureRequestFixture.plan([ExposureRequestFixture.binding("x",.recordPage(collection:.init(exact:"c"),count:1,continuation:token))]),budget:b) }
        #expect(b.snapshot().live[.retainedBytes] == 1024)
        #expect(b.snapshot().spent[.deliveredBytes,default:0] == 0)
    }
}
