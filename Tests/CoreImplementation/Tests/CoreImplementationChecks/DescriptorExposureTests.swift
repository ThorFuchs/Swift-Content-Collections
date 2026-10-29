import Testing
import JSON
@testable import ContentCollectionsCore

// Native projection fixtures only. Facts are not Schema evidence and these
// tests do not create an accepted generation, exposure or Liquid system value.
private enum DescriptorFixture {
    static func revision(_ byte: UInt8 = 2) throws -> ContentRevisionID { try .init(verifiedBytes:Array(repeating:byte,count:32)) }
    static func address(_ path: ContentValuePath = .init()) throws -> ContentValueAddress {
        .init(generationID:try .init(verifiedBytes:Array(repeating:1,count:16)),collectionID:.init(exact:"c"),path:path)
    }
    static func ledger(_ caps: [ContentBudgetMetric:UInt64] = [:]) throws -> _ContentBudgetLedger {
        var values = ContentOperationalPolicy.defaults(for:.read).caps
        for (key,value) in caps { values[key] = value }
        return .init(policy:try .init(caps:values,deadlineMilliseconds:300000),phase:.exposure)
    }
    static func limits(_ caps: [ContentExposureLimits.Metric:UInt64] = [:]) throws -> ContentExposureLimits {
        try .defaults.tightened(caps)
    }
    static func failure(_ code: ContentFailureCode, _ body: () throws -> Void) {
        do { try body(); Issue.record("expected typed refusal") }
        catch let failure as ContentFailure { #expect(failure.code == code) }
        catch { Issue.record("unexpected failure type") }
    }
    static func root(_ budget: _ContentBudgetLedger) throws -> ContentValue {
        let r = try revision(), a = try address()
        let d = ContentDescriptor(id:.init(generationID:a.generationID,ordinal:0),schemaIdentity:.init(documentRevision:r,registryRevision:r,profileRevision:r),schemaAuthority:.authored,variantRevision:r,semanticPlanRevision:r,title:"",description:"",titleOrigins:[],descriptionOrigins:[],requiredInParent:.notApplicable,allowsNull:.known(true),annotations:[:])
        return try .prepare(verifiedJSON:.null,address:a,metadata:[.init():.init(descriptor:d)],retention:budget.reserve(.retainedBytes,amount:4096),generationLifetime:.init(onRelease:{}),budget:budget)
    }
}

@Suite struct DescriptorExposureContracts {
    @Test func DESC_001_noneAndAdmittedEmptyAreDistinct() throws {
        let b = try DescriptorFixture.ledger(), limits = try DescriptorFixture.limits([.descriptorFields:0,.descriptorTextUTF8Bytes:0])
        let p = try _ContentDescriptorProjection(limits:limits,budget:b)
        var hidden = _ContentDescriptorFacts(); hidden.title = .known(String(repeating:"private",count:10000))
        let absent = try p.prepare(owner:DescriptorFixture.address(),facts:hidden,visibility:.none)
        #expect(absent.value == nil); #expect(absent.report.availability == .notAdmitted)
        #expect(absent.report.fields.isEmpty); #expect(absent.report.policyRevision == nil)
        let empty = try p.prepare(owner:DescriptorFixture.address(),facts:hidden,visibility:.publicDescriptor(fields:[],policyRevision:DescriptorFixture.revision()))
        #expect(empty.value?.fields.isEmpty == true); #expect(empty.report.availability == .admitted)
        #expect(empty.report.policyRevision == (try DescriptorFixture.revision()))
        #expect(empty.report.fields.count == 7); #expect(empty.report.fields.values.allSatisfy { $0 == .withheld })
        #expect(p.counts.text == 0 && p.counts.fields == 0 && p.counts.reports == 9)
        DescriptorFixture.failure(.invalidExposurePlan) {
            _ = try PreparedContentBinding.Descriptor(address:DescriptorFixture.address(),fields:[:],visibility:.none)
        }
    }
    @Test func DESC_002_knownFalseEmptyAndDeclaredOrderSurvive() throws {
        let b = try DescriptorFixture.ledger(), p = try _ContentDescriptorProjection(limits:.defaults,budget:b)
        var facts = _ContentDescriptorFacts(); facts.title = .known(""); facts.description = .known("e\u{301}")
        facts.types = .known([.number,.null,.number]); facts.required = .known(false); facts.nullable = .known(false); facts.deprecated = .known(true)
        let result = try p.prepare(owner:DescriptorFixture.address(),facts:facts,visibility:.publicDescriptor(fields:Set(ContentDescriptorVisibility.Field.allCases),policyRevision:DescriptorFixture.revision()))
        let view = try #require(result.value)
        if case .text(let title)? = view.fields[.title] { #expect(title.isEmpty) } else { Issue.record("empty known title lost") }
        if case .text(let description)? = view.fields[.description] { #expect(Array(description.utf8) == [101,204,129]) } else { Issue.record("exact spelling lost") }
        if case .types(let types)? = view.fields[.type] { #expect(types == [.number,.null,.number]) } else { Issue.record("declared order lost") }
        if case .constraint(.known(let required))? = view.fields[.required] { #expect(!required) } else { Issue.record("false became absent") }
        #expect(result.report.fields[.format] == .undetermined(.unsupportedSummary))
        #expect(view.fields[.format] == nil); #expect(result.report.exposedFields == 6)
        #expect(result.report.textUTF8Bytes == p.counts.text)
    }
    @Test func DESC_003_unknownAndInapplicableAreOmittedWithReasons() throws {
        let p = try _ContentDescriptorProjection(limits:.defaults,budget:DescriptorFixture.ledger())
        var facts = _ContentDescriptorFacts(); facts.nullable = .undetermined(.contextDependent)
        let r = try p.prepare(owner:DescriptorFixture.address(),facts:facts,visibility:.publicDescriptor(fields:[.required,.nullable,.title],policyRevision:DescriptorFixture.revision()))
        #expect(r.value?.fields.isEmpty == true)
        #expect(r.report.fields[.required] == .notApplicable)
        #expect(r.report.fields[.nullable] == .undetermined(.contextDependent))
        #expect(r.report.fields[.title] == .undetermined(.unsupportedSummary))
        #expect(r.report.fields[.description] == .withheld)
        #expect(p.counts.text == 0 && p.counts.fields == 0)
        #expect(ContentDescriptorVisibility.Field(rawValue:"Title") == nil)
        #expect(ContentDescriptorVisibility.Field(rawValue:"$schema") == nil)
        for fields: [ContentDescriptorVisibility.Field:PreparedContentBinding.Descriptor.Value] in [
            [.title:.constraint(.known(true))], [.nullable:.constraint(.undetermined(.contextDependent))], [.required:.constraint(.notApplicable)]] {
            DescriptorFixture.failure(.invalidExposurePlan) {
                _ = try PreparedContentBinding.Descriptor(address:DescriptorFixture.address(),fields:fields,visibility:.publicDescriptor(fields:Set(ContentDescriptorVisibility.Field.allCases),policyRevision:DescriptorFixture.revision()))
            }
        }
    }
    @Test func DESC_004_inclusiveTextFieldReportAndOccurrenceCaps() throws {
        for metric: ContentExposureLimits.Metric in [.descriptorFields,.descriptorTextUTF8Bytes,.reportEntries,.preparedNodes] {
            let exact: UInt64 = metric == .descriptorTextUTF8Bytes ? 5 : metric == .reportEntries ? 8 : 1
            for cap in [UInt64(0),exact-1,exact] {
                let b = try DescriptorFixture.ledger(), p = try _ContentDescriptorProjection(limits:DescriptorFixture.limits([metric:cap]),budget:b)
                var facts = _ContentDescriptorFacts(); facts.title = .known("")
                if cap == exact {
                    let r = try p.prepare(owner:DescriptorFixture.address(),facts:facts,visibility:.publicDescriptor(fields:[.title],policyRevision:DescriptorFixture.revision()))
                    #expect(r.report.exposedFields == 1); #expect(r.report.textUTF8Bytes == 5)
                } else {
                    DescriptorFixture.failure(.exposureLimitExceeded) { _ = try p.prepare(owner:DescriptorFixture.address(),facts:facts,visibility:.publicDescriptor(fields:[.title],policyRevision:DescriptorFixture.revision())) }
                    #expect(b.snapshot().primary?.code == .exposureLimitExceeded)
                    #expect(b.snapshot().primary?.resource == nil)
                }
            }
        }
    }
    @Test func DESC_005_repeatedAliasesPayCumulativeOccurrenceCost() throws {
        let b = try DescriptorFixture.ledger(), p = try _ContentDescriptorProjection(limits:DescriptorFixture.limits([.descriptorFields:2,.descriptorTextUTF8Bytes:10,.reportEntries:24]),budget:b)
        var facts = _ContentDescriptorFacts(); facts.title = .known("")
        let a = try p.prepare(owner:DescriptorFixture.address(),facts:facts,visibility:.publicDescriptor(fields:[.title],policyRevision:DescriptorFixture.revision()))
        let second = try p.prepare(owner:DescriptorFixture.address(),facts:facts,visibility:.publicDescriptor(fields:[.title],policyRevision:DescriptorFixture.revision()))
        #expect(p.counts.fields == 2 && p.counts.text == 10 && p.counts.occurrences == 2)
        #expect(b.snapshot().live[.retainedBytes] == 8192 + 2*p.reservedRegionBytes)
        DescriptorFixture.failure(.exposureLimitExceeded) { _ = try p.prepare(owner:DescriptorFixture.address(),facts:facts,visibility:.publicDescriptor(fields:[.title],policyRevision:DescriptorFixture.revision())) }
        #expect(b.snapshot().spent[.reportItems] == 24)
        withExtendedLifetime((a,second)) {}
    }
    @Test func DESC_006_siblingsChargeRealAncestorReportAdmission() throws {
        let b = try DescriptorFixture.ledger([.reportItems:8])
        let a = try _ContentDescriptorProjection(limits:.defaults,budget:b), c = try _ContentDescriptorProjection(limits:.defaults,budget:b)
        let r = try a.prepare(owner:DescriptorFixture.address(),facts:.init(),visibility:.publicDescriptor(fields:[],policyRevision:DescriptorFixture.revision()))
        DescriptorFixture.failure(.limitExceeded) { _ = try c.prepare(owner:DescriptorFixture.address(),facts:.init(),visibility:.none) }
        #expect(b.snapshot().spent[.reportItems] == 8); #expect(b.snapshot().primary?.resource?.metric == ContentBudgetMetric.reportItems.rawValue)
        #expect(r.report.availability == .admitted)
    }
    @Test func DESC_007_extractedViewAndReportKeepLeaseAfterClose() throws {
        let b = try DescriptorFixture.ledger()
        var p: _ContentDescriptorProjection? = try .init(limits:.defaults,budget:b)
        let bytes: UInt64
        var view: PreparedContentBinding.Descriptor?, report: ContentExposureReport.Binding.Descriptor?
        do {
            let session = try #require(p); bytes = session.reservedRegionBytes
            let r = try session.prepare(owner:DescriptorFixture.address(),facts:.init(),visibility:.publicDescriptor(fields:[],policyRevision:DescriptorFixture.revision()))
            view = r.value; report = r.report
        }
        p?.close(); b.close(); p = nil
        #expect(b.snapshot().live[.retainedBytes] == bytes+8192)
        #expect(view?.fields.isEmpty == true && report?.availability == .admitted)
        withExtendedLifetime(view) {}; view = nil
        #expect(b.snapshot().live[.retainedBytes] == bytes+8192)
        withExtendedLifetime(report) {}; report = nil
        #expect(b.snapshot().live[.retainedBytes] == 0)
    }
    @Test func DESC_008_exactRetainedBoundaryAndOneShort() throws {
        // Zero text gives the separately recorded conservative private region schedule.
        let limits = try DescriptorFixture.limits([.descriptorTextUTF8Bytes:0])
        let probe = try _ContentDescriptorProjection(limits:limits,budget:DescriptorFixture.ledger())
        let amount = probe.reservedRegionBytes+8192
        for cap in [amount-1,amount] {
            let b = try DescriptorFixture.ledger([.retainedBytes:cap]), p = try _ContentDescriptorProjection(limits:limits,budget:b)
            if cap == amount {
                let r = try p.prepare(owner:DescriptorFixture.address(),facts:.init(),visibility:.publicDescriptor(fields:[],policyRevision:DescriptorFixture.revision()))
                #expect(b.snapshot().live[.retainedBytes] == amount); withExtendedLifetime(r) {}
            } else {
                DescriptorFixture.failure(.limitExceeded) { _ = try p.prepare(owner:DescriptorFixture.address(),facts:.init(),visibility:.publicDescriptor(fields:[],policyRevision:DescriptorFixture.revision())) }
                #expect(b.snapshot().live[.retainedBytes] == 8192)
            }
        }
    }
    @Test func DESC_009_cancelDuringOwnedBytesDropsPartialResult() throws {
        let b = try DescriptorFixture.ledger(), p = try _ContentDescriptorProjection(limits:.defaults,budget:b)
        var checkpoints = 0
        p._checkpoint = { checkpoints += 1; if checkpoints == 12 { b.observe(.cancelled,phase:.exposure) } }
        var facts = _ContentDescriptorFacts(); facts.title = .known(String(repeating:"x",count:100))
        DescriptorFixture.failure(.cancelled) { _ = try p.prepare(owner:DescriptorFixture.address(),facts:facts,visibility:.publicDescriptor(fields:[.title],policyRevision:DescriptorFixture.revision())) }
        #expect(checkpoints == 12); #expect(b.snapshot().live[.retainedBytes] == 8192)
        #expect(p.counts.text < 105); #expect(b.snapshot().primary?.code == .cancelled)
    }
    @Test func DESC_010_reentryAndFirstCauseAreTerminal() throws {
        let b = try DescriptorFixture.ledger(), p = try _ContentDescriptorProjection(limits:.defaults,budget:b)
        var reached = false
        p._checkpoint = {
            guard !reached else { return }; reached = true
            DescriptorFixture.failure(.accountingFailure) { _ = try p.prepare(owner:DescriptorFixture.address(),facts:.init(),visibility:.none) }
        }
        DescriptorFixture.failure(.accountingFailure) { _ = try p.prepare(owner:DescriptorFixture.address(),facts:.init(),visibility:.none) }
        #expect(reached); #expect(b.snapshot().live[.retainedBytes] == 8192)
        let cancelled = try DescriptorFixture.ledger(), q = try _ContentDescriptorProjection(limits:.defaults,budget:cancelled)
        cancelled.observe(.cancelled,phase:.exposure)
        DescriptorFixture.failure(.cancelled) { _ = try q.prepare(owner:DescriptorFixture.address(),facts:.init(),visibility:.none) }
        #expect(cancelled.snapshot().primary?.code == .cancelled)
    }
    @Test func DESC_011_correspondenceRequiresRealOwnerAndSharedProjection() throws {
        let b = try DescriptorFixture.ledger(), root = try DescriptorFixture.root(b), p = try _ContentDescriptorProjection(limits:.defaults,budget:b)
        let r = try p.prepare(owner:root.address,facts:.init(),visibility:.publicDescriptor(fields:[],policyRevision:DescriptorFixture.revision()))
        let view = try #require(r.value)
        try _ContentDescriptorProjection.checkCorrespondence([view],reports:[r.report],selected:[root],budget:b)
        let forged = try PreparedContentBinding.Descriptor(address:root.address,fields:[:],visibility:.publicDescriptor(fields:[],policyRevision:DescriptorFixture.revision()))
        DescriptorFixture.failure(.evidenceMismatch) { try _ContentDescriptorProjection.checkCorrespondence([forged],reports:[r.report],selected:[root],budget:b) }
        DescriptorFixture.failure(.evidenceMismatch) { try _ContentDescriptorProjection.checkCorrespondence([],reports:[r.report],selected:[root],budget:b) }
        DescriptorFixture.failure(.evidenceMismatch) { try _ContentDescriptorProjection.checkCorrespondence([view],reports:[r.report],selected:[],budget:b) }
        let foreign = try p.prepare(owner:DescriptorFixture.address(.init(segments:[.property("absent")])),facts:.init(),visibility:.none)
        DescriptorFixture.failure(.wrongValueKind) { try _ContentDescriptorProjection.checkCorrespondence([],reports:[foreign.report],selected:[root],budget:b) }
    }
    @Test func DESC_012_reportCannotUnderstateProducedFactsOrDuplicateOwners() throws {
        let b = try DescriptorFixture.ledger(), p = try _ContentDescriptorProjection(limits:.defaults,budget:b), owner = try DescriptorFixture.address(), rev = try DescriptorFixture.revision()
        var facts = _ContentDescriptorFacts(); facts.title = .known("")
        let r = try p.prepare(owner:owner,facts:facts,visibility:.publicDescriptor(fields:[.title],policyRevision:rev))
        func report(_ updates: [ContentExposureLimits.Metric:UInt64], duplicate: Bool = false) throws -> ContentExposureReport {
            var counters = Dictionary(uniqueKeysWithValues:ContentExposureLimits.Metric.allCases.map { ($0,UInt64(0)) })
            counters[.bindings] = 1; counters[.descriptorFields] = 1; counters[.descriptorTextUTF8Bytes] = 5; counters[.reportEntries] = 9
            for (key,value) in updates { counters[key] = value }
            return try .init(storeID:.init(verifiedBytes:Array(repeating:3,count:16)),generationID:owner.generationID,planRevision:rev,policyRevision:rev,
                bindings:[.init(name:"item",outcome:.present,selectedAddresses:[owner],pageInfo:nil,descriptors:duplicate ? [r.report,r.report] : [r.report])],counters:counters,limitations:[.logicalAccountingOnly],limits:.defaults,budget:b)
        }
        #expect(try report([:]).bindings.count == 1)
        for (metric,cap): (ContentExposureLimits.Metric,UInt64) in [(.descriptorFields,0),(.descriptorTextUTF8Bytes,4),(.reportEntries,8)] {
            DescriptorFixture.failure(.evidenceMismatch) { _ = try report([metric:cap]) }
        }
        DescriptorFixture.failure(.evidenceMismatch) { _ = try report([:],duplicate:true) }
    }
}
