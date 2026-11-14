import Foundation
import Dispatch
import Synchronization
import Testing
import JSON
@testable import ContentCollectionsCore
@testable import ContentCollectionsSchema
@testable import ContentCollectionsStorage

private func identityBudget(_ caps: [ContentBudgetMetric: UInt64] = [:], quantum: UInt64 = 1024) throws -> _ContentBudgetLedger {
    var all = ContentOperationalPolicy.defaults(for: .build).caps
    for (k, v) in caps { all[k] = v }
    return .init(policy: try .init(caps: all, deadlineMilliseconds: 300000, cancellationQuantum: quantum), phase: .schema)
}
private func identityFailure(_ code: ContentFailureCode, _ body: () throws -> Void) {
    do { try body(); Issue.record("expected closed failure") }
    catch let f as ContentFailure { #expect(f.code == code) }
    catch { Issue.record("unexpected error type") }
}
private func identityJSON(_ text: String) throws -> JSON { try JSON.parse(text) }
private func field(_ j: JSON, _ name: String) -> JSON {
    guard case .object(let o) = j else { preconditionFailure() }
    return o.first(where: { $0.key.string == name })!.value
}
private func text(_ j: JSON) -> String { guard case .string(let s) = j else { preconditionFailure() }; return s }
private func fixtureVectors() throws -> [JSON] {
    let p = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("Fixtures/schema-identity-evidence-v1.json")
    let data = try Data(contentsOf: p); #expect(data.count < 65536)
    let j = try JSON.parse(String(decoding: data, as: UTF8.self))
    guard case .array(let a) = field(j, "vectors") else { preconditionFailure() }; return Array(a)
}
private func vector(_ id: String) throws -> JSON { try fixtureVectors().first(where: { text(field($0, "id")) == id })! }
private func hex(_ bytes: [UInt8]) -> String { bytes.map { String(format: "%02x", $0) }.joined() }
private func selectedProfileVector(_ legacy: JSON) -> (wire: String, revision: String, blob: String) {
    let wire = text(field(legacy,"wireHex"))
    guard _ContentJSONEngineProfile.selected == .json19 else {
        return (wire,text(field(legacy,"revision")),text(field(legacy,"rawBlob")))
    }
    let oldEngine = hex(Array("1a0306d076a08c8c43281f91412a11cd744ff3f6".utf8))
    let newEngine = hex(Array("f2a0d12da7028edfbcb0cb307f19a921a3a12d03".utf8))
    let oldProfile = hex(Array("scc.authored-atomic-root-identity.v1".utf8))
    let newProfile = hex(Array("scc.authored-atomic-root-identity.v2".utf8))
    #expect(wire.components(separatedBy:oldEngine).count == 2 && wire.components(separatedBy:oldProfile).count == 2)
    return (wire.replacingOccurrences(of:oldEngine,with:newEngine).replacingOccurrences(of:oldProfile,with:newProfile),
            "r1-ff2c6622d31c8b51d6d10fa98b05dda3d13af1f5794606c59ac5c9c2dfad8fee",
            "sha256:5a469675a1af58367def7e805567e67b88397431af9d6c114548c8891a4416fb")
}
private struct ForeignCanonicalCodec: _ContentSchemaCanonicalCodec {
    let observation: any _ContentSchemaCanonicalObservation
    func encode(_ request: _ContentSchemaCanonicalRequest, budget: _ContentBudgetLedger) throws -> any _ContentSchemaCanonicalObservation { observation }
}
@Suite struct SchemaIdentityEvidenceContracts {
    @Test func SCH_ID_001_allIndependentDocumentRegistryInstanceAndProfileVectors() throws {
        let b = try identityBudget(), codec = _SCCSchemaCanonicalCodec()
        let compiled = try ContentSchemaCompiler().compile(.init(authored: .boolean(true)), budget: b)
        for v in try fixtureVectors() where text(field(v, "kind")) != "descriptor" {
            let input: _ContentSchemaCanonicalInput
            switch text(field(v, "kind")) {
            case "document": input = .document(try identityJSON(text(field(v, "json"))))
            case "instance": input = .instance(try identityJSON(text(field(v, "json"))))
            case "emptyRegistry": input = .emptyRegistry
            case "profile": input = .profile(compiled._requestedCallProfile)
            default: preconditionFailure()
            }
            let request = _ContentSchemaCanonicalRequest(input), result = try codec.encode(request, budget: b)
            #expect(result.request === request)
            let expected = text(field(v,"kind")) == "profile" ? selectedProfileVector(v) : (text(field(v,"wireHex")),text(field(v,"revision")),text(field(v,"rawBlob")))
            #expect(hex(result.wire) == expected.0)
            #expect(result.revision.description == expected.1)
            #expect(result.rawBlob.description == expected.2)
        }
        #expect(b.snapshot().pending[.workUnits, default: 0] == 0)
    }
    @Test func SCH_LEGACY_PROFILE_001_historicalBytesAndIdentityRemainVerifiable() throws {
        func unhex(_ text: String) throws -> [UInt8] {
            let bytes = Array(text.utf8)
            guard bytes.count.isMultiple(of: 2) else { throw ContentFailure(code:.artifactEncodingInvalid,phase:.verification) }
            return try stride(from:0,to:bytes.count,by:2).map { index in
                guard let value = UInt8(String(decoding:bytes[index..<index+2],as:UTF8.self),radix:16) else {
                    throw ContentFailure(code:.artifactEncodingInvalid,phase:.verification)
                }
                return value
            }
        }
        let fixture = try vector("PROFILE_FIXED")
        let frame = try unhex(text(field(fixture,"wireHex")))
        let revision = try ContentRevisionID(verifiedBytes:unhex(String(text(field(fixture,"revision")).dropFirst(3))))
        let blob = try ContentBlobID(verifiedBytes:unhex(String(text(field(fixture,"rawBlob")).dropFirst(7))))
        let source = try identityBudget()
        let compiled = try ContentSchemaCompiler().compile(.init(authored:.boolean(true)),budget:source)
        let profile = compiled._requestedCallProfile
        try _SCCSchemaLegacyProfileVerifier.verify(frame:frame,revision:revision,blob:blob,profile:profile,budget:source)
        var altered = frame; altered[altered.count-1] ^= 1
        identityFailure(.evidenceMismatch) {
            try _SCCSchemaLegacyProfileVerifier.verify(frame:altered,revision:revision,blob:blob,profile:profile,budget:try identityBudget())
        }
        let foreign = try ContentRevisionID(verifiedBytes:Array(repeating:0,count:32))
        identityFailure(.evidenceMismatch) {
            try _SCCSchemaLegacyProfileVerifier.verify(frame:frame,revision:foreign,blob:blob,profile:profile,budget:try identityBudget())
        }
        let foreignBlob = try ContentBlobID(verifiedBytes:Array(repeating:0,count:32))
        identityFailure(.evidenceMismatch) {
            try _SCCSchemaLegacyProfileVerifier.verify(frame:frame,revision:revision,blob:foreignBlob,profile:profile,budget:try identityBudget())
        }
        identityFailure(.limitExceeded) {
            try _SCCSchemaLegacyProfileVerifier.verify(frame:Array(repeating:0,count:65537),revision:revision,blob:blob,profile:profile,budget:try identityBudget())
        }
    }
    @Test func SCH_JSON19_PROFILE_001_mismatchedAccountingCannotIssue() throws {
        let source = try identityBudget()
        let compiled = try ContentSchemaCompiler().compile(.init(authored:.boolean(true)),budget:source)
        let budget = try identityBudget()
        let wrong: _SCCVCompositionAccounting = _ContentJSONEngineProfile.selected == .legacy ? .json19Candidate : .inherited
        let candidate = _SCCSchemaCanonicalCodec(compositionAccounting:wrong)
        let document = try candidate.encode(.init(.document(.boolean(true))),budget:budget)
        #expect(document.revision.description == text(field(try vector("DOC_TRUE"),"revision")))
        let before = budget.snapshot()
        identityFailure(.unsupportedRequiredProfile) {
            _ = try candidate.encode(.init(.profile(compiled._requestedCallProfile)),budget:budget)
        }
        #expect(budget.snapshot().spent == before.spent && budget.snapshot().pending[.workUnits,default:0] == 0)
        let boundBudget = try identityBudget()
        let other = try ContentSchemaCompiler().compile(.init(authored:.boolean(true)),budget:boundBudget)
        identityFailure(.unsupportedRequiredProfile) { _ = try other.bindIdentity(using:candidate) }
        #expect(boundBudget.snapshot().primary?.code == .unsupportedRequiredProfile)
    }
    @Test func SCH_JSON19_PROFILE_002_selectedEngineBindsActualSchemaIdentity() throws {
        let budget = try identityBudget(), codec = _SCCSchemaCanonicalCodec()
        let compiled = try ContentSchemaCompiler().compile(.init(authored:.boolean(true)),budget:budget)
        let observed = try codec.encode(.init(.profile(compiled._requestedCallProfile)),budget:budget)
        let historical = try vector("PROFILE_FIXED")
        let legacyHex = text(field(historical,"wireHex"))
        let expectedWire: String, expectedRevision: String, expectedBlob: String
        switch _ContentJSONEngineProfile.selected {
        case .legacy:
            expectedWire = legacyHex
            expectedRevision = text(field(historical,"revision"))
            expectedBlob = text(field(historical,"rawBlob"))
        case .json19:
            let oldEngine = hex(Array("1a0306d076a08c8c43281f91412a11cd744ff3f6".utf8))
            let newEngine = hex(Array("f2a0d12da7028edfbcb0cb307f19a921a3a12d03".utf8))
            let oldProfile = hex(Array("scc.authored-atomic-root-identity.v1".utf8))
            let newProfile = hex(Array("scc.authored-atomic-root-identity.v2".utf8))
            #expect(legacyHex.components(separatedBy:oldEngine).count == 2)
            #expect(legacyHex.components(separatedBy:oldProfile).count == 2)
            expectedWire = legacyHex.replacingOccurrences(of:oldEngine,with:newEngine).replacingOccurrences(of:oldProfile,with:newProfile)
            expectedRevision = "r1-ff2c6622d31c8b51d6d10fa98b05dda3d13af1f5794606c59ac5c9c2dfad8fee"
            expectedBlob = "sha256:5a469675a1af58367def7e805567e67b88397431af9d6c114548c8891a4416fb"
        }
        #expect(hex(observed.wire) == expectedWire && observed.revision.description == expectedRevision && observed.rawBlob.description == expectedBlob)
        let bound = try compiled.bindIdentity(using:codec)
        #expect(bound.identity.profileRevision == observed.revision)
    }
    @Test func SCH_ID_002_actualBoundIdentityAndCompleteTrueNullEvidenceBytes() throws {
        let b = try identityBudget(), c = try ContentSchemaCompiler().compile(.init(authored: .boolean(true)), budget: b)
        let bound = try c.bindIdentity(using: _SCCSchemaCanonicalCodec()), e = try bound.evaluateRoot(.null)
        #expect(bound.identity.documentRevision.description == text(field(try vector("DOC_TRUE"), "revision")))
        #expect(bound.identity.registryRevision.description == text(field(try vector("REGISTRY_EMPTY"), "revision")))
        let profile = selectedProfileVector(try vector("PROFILE_FIXED"))
        #expect(bound.identity.profileRevision.description == profile.revision)
        let legacyEvidence = try vector("EVIDENCE_TRUE_NULL")
        let legacyWire = text(field(legacyEvidence,"wireHex"))
        let expectedWire: String, expectedRevision: String
        if _ContentJSONEngineProfile.selected == .legacy {
            expectedWire = legacyWire; expectedRevision = text(field(legacyEvidence,"revision"))
        } else {
            let old = hex(Array(text(field(try vector("PROFILE_FIXED"),"revision")).utf8))
            let new = hex(Array(profile.revision.utf8))
            #expect(legacyWire.components(separatedBy:old).count == 2)
            expectedWire = legacyWire.replacingOccurrences(of:old,with:new)
            expectedRevision = "r1-e578de2337a31939cb9799b1645cefc71c9a9e7645b90aadb1bd006f3d5da0a8"
        }
        #expect(e.variantRevision.description == expectedRevision)
        #expect(hex(e.canonicalBytes) == expectedWire)
        #expect(e.facts.title == "" && !e.facts.titleExplicit && !e.facts.descriptionExplicit)
        #expect(e.facts.allowsNull == .known(true))
        #expect(b.snapshot().spent[.evidenceBytes, default: 0] == UInt64(e.canonicalBytes.count))
    }
    @Test func SCH_ID_003_actualOriginsExplicitEmptyAndExactAnnotationContent() throws {
        let schema = try identityJSON(#"{"title":"","description":"e\u0301","default":{"b":2,"a":1},"examples":[{"0":null}],"deprecated":true,"readOnly":false,"writeOnly":true}"#)
        let b = try identityBudget(), c = try ContentSchemaCompiler().compile(.init(authored: schema), budget: b)
        let e = try c.bindIdentity(using: _SCCSchemaCanonicalCodec()).evaluateRoot(.string("observed"))
        #expect(e.facts.title == "" && e.facts.titleExplicit && e.facts.descriptionExplicit)
        #expect(Array(e.facts.description.utf8) == [101, 204, 129])
        #expect(e.facts.annotations.count == 7 && e.facts.allowsNull == .undetermined(.unsupportedSummary))
        let title = e.facts.annotations.first(where: { $0.keyword.string == "title" })!
        #expect(title.absoluteURI == "urn:swift-json:root#/title")
        let d = e.facts.annotations.first(where: { $0.keyword.string == "default" })!
        guard case .object(let object) = d.value else { Issue.record("default content lost"); return }
        #expect(object.map { $0.key.string } == ["b", "a"])
        let decoded = try _SCCVCodec(budget: b).decode(e.canonicalBytes)
        defer { withExtendedLifetime(decoded) {} }
        let wire = decoded.value
        #expect(text(field(field(wire, "titleOrigin"), "kind")) == "schemaAnnotations")
        #expect(text(field(field(wire, "descriptionOrigin"), "kind")) == "schemaAnnotations")
        #expect(text(field(field(wire, "requiredInParent"), "tag")) == "notApplicable")
    }
    @Test func SCH_ID_004_conservativeObjectOrderUnicodeAndExactNumberIdentity() throws {
        let b = try identityBudget(), codec = _SCCSchemaCanonicalCodec()
        func digest(_ s: String) throws -> ContentRevisionID { try codec.encode(.init(.document(identityJSON(s))), budget: b).revision }
        #expect(try digest(#"{"const":1.0}"#) == digest(#"{"const":1e0}"#))
        #expect(try digest(#"{"title":"e\u0301"}"#) != digest(#"{"title":"\u00e9"}"#))
        #expect(try digest(#"{"title":"a","description":"b"}"#) != digest(#"{"description":"b","title":"a"}"#))
        #expect(try digest(#"{"const":9007199254740993}"#) != digest(#"{"const":9007199254740992}"#))
    }
    @Test func SCH_ID_005_effectiveAncestorClampsDoNotRewriteRequestedSemanticProfile() throws {
        let a = try identityBudget(), b = try identityBudget([.workUnits: 40000000, .valueDepth: 32], quantum: 7)
        let ca = try ContentSchemaCompiler().compile(.init(authored: .boolean(true)), budget: a)
        let cb = try ContentSchemaCompiler().compile(.init(authored: .boolean(true)), budget: b)
        #expect(cb.nativeLimits[.workUnits] < ca.nativeLimits[.workUnits] && cb.nativeLimits[.maxDepth] == 32)
        let ba = try ca.bindIdentity(using: _SCCSchemaCanonicalCodec()), bb = try cb.bindIdentity(using: _SCCSchemaCanonicalCodec())
        #expect(ba.identity == bb.identity)
        let ea = try ba.evaluateRoot(.null), eb = try bb.evaluateRoot(.null)
        #expect(ea.variantRevision == eb.variantRevision && eb.effectiveLimits[.cancellationQuantum] == 7)
        for (owner, role, options) in [("a", "compile", ca.nativeLimits), ("b", "compile", cb.nativeLimits), ("a", "evaluation", ea.effectiveLimits), ("b", "evaluation", eb.effectiveLimits)] {
            for metric in JSONResourceMetric.allCases { print("SCH_ID_NATIVE_OPTIONS \(owner) \(role) \(metric.rawValue) \(options[metric])") }
        }
    }
    @Test func SCH_ID_006_wrongInvocationOrForeignLedgerObservationCannotBind() throws {
        let donor = try identityBudget(), receiver = try identityBudget()
        let old = try _SCCSchemaCanonicalCodec().encode(.init(.document(.boolean(true))), budget: donor)
        let c = try ContentSchemaCompiler().compile(.init(authored: .boolean(true)), budget: receiver)
        identityFailure(.evidenceMismatch) { _ = try c.bindIdentity(using: ForeignCanonicalCodec(observation: old)) }
        #expect(receiver.snapshot().primary?.code == .evidenceMismatch)
        let another = try identityBudget(), request = _ContentSchemaCanonicalRequest(.emptyRegistry)
        let result = try _SCCSchemaCanonicalCodec().encode(request, budget: another)
        identityFailure(.evidenceMismatch) { try result.check(budget: try identityBudget()) }
    }
    @Test func SCH_ID_007_invalidVerdictSettlesAndNeverProducesDescriptorEvidence() throws {
        let b = try identityBudget(), c = try ContentSchemaCompiler().compile(.init(authored: .boolean(false)), budget: b)
        let bound = try c.bindIdentity(using: _SCCSchemaCanonicalCodec()), before = b.snapshot().spent[.workUnits, default: 0]
        identityFailure(.schemaValidationRejected) { _ = try bound.evaluateRoot(.null) }
        let used = b.snapshot().spent[.workUnits, default: 0] - before
        #expect(used > 0 && used < 8000000)
        #expect(b.snapshot().pending[.workUnits, default: 0] == 0 && b.snapshot().spent[.evidenceBytes, default: 0] == 0)
    }
    @Test func SCH_ID_008_exactControlCapZeroAndFullHashFailureDebit() throws {
        let vector = try vector("DOC_TRUE"), count = UInt64(text(field(vector, "wireHex")).count / 2)
        let exact = try identityBudget([.controlBytes: count])
        _ = try _SCCSchemaCanonicalCodec().encode(.init(.document(.boolean(true))), budget: exact)
        #expect(exact.snapshot().spent[.controlBytes, default: 0] == count)
        let zero = try identityBudget([.controlBytes: 0])
        identityFailure(.limitExceeded) { _ = try _SCCSchemaCanonicalCodec().encode(.init(.document(.boolean(true))), budget: zero) }
        #expect(zero.snapshot().live[.retainedBytes, default: 0] == 0)
        let measured = Mutex((spent: UInt64(0), pending: UInt64(0)))
        let b = try identityBudget(), codec = _SCCSchemaCanonicalCodec(_probe: { e, budget in
            if e == .hashAdmitted {
                let snapshot = budget.snapshot()
                measured.withLock { $0 = (snapshot.spent[.workUnits, default: 0], snapshot.pending[.workUnits, default: 0]) }
                throw budget.observe(.cancelled, phase: .schema, signal: .sigterm)
            }
        })
        identityFailure(.cancelled) { _ = try codec.encode(.init(.document(.boolean(true))), budget: b) }
        #expect(measured.withLock { $0.pending } > 0)
        #expect(b.snapshot().spent[.workUnits, default: 0] == measured.withLock { $0.spent + $0.pending })
        #expect(b.snapshot().pending[.workUnits, default: 0] == 0 && b.snapshot().live[.retainedBytes, default: 0] == 0)
        #expect(b.snapshot().primary?.signal == .sigterm)
    }
    @Test func SCH_ID_009_closeAtHashReturnAndDuringPublicationCannotIssue() throws {
        for phase: _SCCSchemaCanonicalEvent in [.hashResult, .result] {
            let b = try identityBudget(), c = try ContentSchemaCompiler().compile(.init(authored: .boolean(true)), budget: b)
            identityFailure(.readScopeClosed) {
                _ = try c.bindIdentity(using: _SCCSchemaCanonicalCodec(_probe: { e, budget in if e == phase { budget.close() } }))
            }
            #expect(b.snapshot().pending[.workUnits, default: 0] == 0)
        }
    }
    @Test func SCH_ID_010_aliasesRetainFullBoundAndEvidenceAncestryAfterClose() throws {
        let b = try identityBudget()
        var compiled: ContentCompiledSchema? = try ContentSchemaCompiler().compile(.init(authored: .boolean(true)), budget: b)
        var bound: _ContentBoundAuthoredSchema? = try compiled!.bindIdentity(using: _SCCSchemaCanonicalCodec())
        var evidence: _ContentRootDescriptorEvidence? = try bound!.evaluateRoot(.null)
        var alias = evidence; let live = b.snapshot().live[.retainedBytes, default: 0]
        bound!.close(); b.close(); compiled = nil; bound = nil; evidence = nil
        #expect(alias?.facts.allowsNull == .known(true) && !alias!.canonicalBytes.isEmpty)
        #expect(b.snapshot().live[.retainedBytes, default: 0] == live)
        withExtendedLifetime(alias) {}; alias = nil
        #expect(b.snapshot().live[.retainedBytes, default: 0] == 0)
    }
    @Test func SCH_ID_011_zeroReportsAndEvidenceCapsPreserveNativeFirstCause() throws {
        let zero = try identityBudget([.reportItems: 0])
        let bound = try ContentSchemaCompiler().compile(.init(authored: .boolean(true)), budget: zero).bindIdentity(using: _SCCSchemaCanonicalCodec())
        identityFailure(.limitExceeded) { _ = try bound.evaluateRoot(.null) }
        #expect(zero.snapshot().spent[.evidenceBytes, default: 0] == 0)
        let b = try identityBudget([.evidenceBytes: 0])
        let completed = try ContentSchemaCompiler().compile(.init(authored: .boolean(true)), budget: b).bindIdentity(using: _SCCSchemaCanonicalCodec())
        identityFailure(.limitExceeded) { _ = try completed.evaluateRoot(.null) }
        #expect(b.snapshot().primary?.resource?.metric == ContentBudgetMetric.evidenceBytes.rawValue)
        #expect(b.snapshot().pending[.workUnits, default: 0] == 0)
    }
    @Test func SCH_ID_012_instanceAndSchemaBindingsDifferWithoutInventedDescriptorIDs() throws {
        let b = try identityBudget(), bound = try ContentSchemaCompiler().compile(.init(authored: .boolean(true)), budget: b).bindIdentity(using: _SCCSchemaCanonicalCodec())
        let a = try bound.evaluateRoot(.null), c = try bound.evaluateRoot(.boolean(true))
        #expect(a.schemaIdentity == c.schemaIdentity && a.instanceRevision != c.instanceRevision && a.variantRevision != c.variantRevision)
        #expect(a.instanceBlob != c.instanceBlob && a.facts.allowsNull == .known(true) && c.facts.allowsNull == .undetermined(.unsupportedSummary))
    }
    @Test func SCH_ID_013_quotaCancellationAndWideInputNeverRetryOrIssuePartial() throws {
        let b = try identityBudget(), c = try ContentSchemaCompiler().compile(.init(authored: .boolean(true)), budget: b)
        let codec = _SCCSchemaCanonicalCodec(_probe: { e, budget in
            if e == .entry(.emptyRegistry) { throw budget.observe(.cancelled, phase: .schema, signal: .sigint) }
        })
        identityFailure(.cancelled) { _ = try c.bindIdentity(using: codec) }
        #expect(b.snapshot().primary?.signal == .sigint)
        identityFailure(.cancelled) { _ = try c.bindIdentity(using: _SCCSchemaCanonicalCodec()) }
        let large = try identityBudget()
        identityFailure(.limitExceeded) { _ = try _SCCSchemaCanonicalCodec().encode(.init(.document(.string(String(repeating: "x", count: 65537)))), budget: large) }
        #expect(large.snapshot().pending[.workUnits, default: 0] == 0 && large.snapshot().live[.retainedBytes, default: 0] == 0)
    }
    @Test func SCH_ID_014_actualNativeCancellationAfterAdmissionConsumesWholeCall() async throws {
        let b = try identityBudget(), gate = Mutex(false)
        let codec = _SCCSchemaCanonicalCodec(_nativeProbe: { event, _ in
            if event == .jsonEntered(.admission) {
                gate.withLock { $0 = true }
                withUnsafeCurrentTask { $0?.cancel() }
            }
        })
        let task = Task {
            do { _ = try codec.encode(.init(.document(.boolean(true))), budget: b); Issue.record("native cancellation escaped") }
            catch let f as ContentFailure { #expect(f.code == .cancelled) }
            catch { Issue.record("unexpected native exception") }
        }
        await task.value
        #expect(gate.withLock { $0 })
        #expect(b.snapshot().spent[.workUnits, default: 0] >= 65536 && b.snapshot().pending[.workUnits, default: 0] == 0)
        #expect(b.snapshot().live[.retainedBytes, default: 0] == 0)
    }
    @Test func SCH_ID_015_concurrentCanonicalOwnersRespectOneAncestorAdmission() async throws {
        let b = try identityBudget([.retainedBytes: 3500000]), opened = Mutex(false)
        let release = SchemaDigestGate()
        let codec = _SCCSchemaCanonicalCodec(_probe: { event, _ in
            if event == .hashAdmitted {
                opened.withLock { $0 = true }
                #expect(release.signal.wait(timeout: .now() + 5) == .success)
            }
        })
        let first = Task.detached {
            do { _ = try codec.encode(.init(.document(.boolean(true))), budget: b); Issue.record("first overlap escaped terminal state") }
            catch let f as ContentFailure { #expect(f.code == .limitExceeded) }
            catch { Issue.record("unexpected concurrent failure") }
        }
        defer { release.signal.signal() }
        for _ in 0..<500 {
            if opened.withLock({ $0 }) { break }
            try await Task.sleep(for: .milliseconds(10))
        }
        #expect(opened.withLock { $0 })
        #expect(b.snapshot().live[.retainedBytes, default: 0] > 2000000)
        // One complete call fits, including real native admission scratch. With
        // its actual inputs/wire retained, a second call cannot renew the root.
        identityFailure(.limitExceeded) { _ = try codec.encode(.init(.document(.boolean(true))), budget: b) }
        release.signal.signal(); await first.value
        #expect(b.snapshot().primary?.code == .limitExceeded)
        #expect(b.snapshot().pending[.workUnits, default: 0] == 0 && b.snapshot().live[.retainedBytes, default: 0] == 0)
    }
    @Test func SCH_ID_016_stockAdmitPolicySupportsPrivateIdentityWithoutOutputAuthority() throws {
        let c = try ContentSchemaCompiler().compile(.init(authored: .boolean(true)))
        let bound = try c.bindIdentity(using: _SCCSchemaCanonicalCodec()), e = try bound.evaluateRoot(.null)
        #expect(e.rootMode == .document && e.facts.allowsNull == .known(true))
        #expect(c.snapshot().caps[.outputBytes] == 0 && c.snapshot().spent[.outputBytes, default: 0] == 0)
        #expect(c.snapshot().spent[.controlBytes, default: 0] > 0 && c.snapshot().spent[.evidenceBytes, default: 0] > 0)
    }

    @Test func SCH_ID_017_privateWireCeilingHasNoForgedSharedResourceDetail() throws {
        let b = try identityBudget(), admitted = Mutex(false)
        let codec = _SCCSchemaCanonicalCodec(_nativeProbe: { event, _ in
            if event == .jsonReturned(.admission) { admitted.withLock { $0 = true } }
        })
        do {
            // The historical string frame is 65,537 bytes. JSON 1.9 charges
            // more native work for that input, so use many shorter strings to
            // reach the same SCCV ceiling within the unchanged native cap.
            let value: JSON = _ContentJSONEngineProfile.selected == .legacy
                ? .string(String(repeating: "x", count: 65522))
                : .array(Array(repeating: .string(String(repeating: "x", count: 57)), count: 1000))
            _ = try codec.encode(.init(.document(value)), budget: b)
            Issue.record("private wire ceiling bypassed")
        } catch let failure as ContentFailure {
            #expect(failure.code == .limitExceeded)
            #expect(failure.resource == nil)
        }
        #expect(admitted.withLock { $0 })
        #expect(b.snapshot().pending[.workUnits, default: 0] == 0 && b.snapshot().live[.retainedBytes, default: 0] == 0)
    }

    @Test func SCH_JSON19_PROFILE_003_largeStringKeepsNativeWorkCap() throws {
        let b = try identityBudget(), admitted = Mutex(false)
        let codec = _SCCSchemaCanonicalCodec(_nativeProbe: { event, _ in
            if event == .jsonReturned(.admission) { admitted.withLock { $0 = true } }
        })
        do {
            _ = try codec.encode(.init(.document(.string(String(repeating: "x", count: 65522)))), budget: b)
            Issue.record("JSON 1.9 native work cap bypassed")
        } catch let failure as ContentFailure {
            #expect(failure.code == .limitExceeded)
            if _ContentJSONEngineProfile.selected == .json19 {
                #expect(failure.resource?.metric == "workUnits")
                #expect(failure.resource?.limit == 65536)
            } else {
                #expect(failure.resource == nil)
            }
        }
        #expect(admitted.withLock { $0 } == (_ContentJSONEngineProfile.selected == .legacy))
        #expect(b.snapshot().pending[.workUnits, default: 0] == 0 && b.snapshot().live[.retainedBytes, default: 0] == 0)
    }

}
private final class SchemaDigestGate: @unchecked Sendable {
    // DispatchSemaphore supplies the test-only synchronization; no ledger lock
    // is held while the native boundary hook waits.
    let signal = DispatchSemaphore(value: 0)
}
