import Testing
import JSON
import Synchronization
@testable import ContentCollectionsCore

private func generation(_ byte: UInt8 = 1) throws -> ContentGenerationID { try .init(verifiedBytes: Array(repeating: byte, count: 16)) }
private func revision() throws -> ContentRevisionID { try .init(verifiedBytes: Array(repeating: 3, count: 32)) }
private func value(_ json: JSON, path: ContentValuePath = .init(), ledger: _ContentBudgetLedger? = nil,
                   lifetime: _ContentLifetime = .init(onRelease: {})) throws -> ContentValue {
    let ledger = ledger ?? _ContentBudgetLedger(policy: .defaults(for: .read), phase: .reading)
    let generation = try generation(), rev = try revision()
    let schema = ContentSchemaIdentity(documentRevision: rev, registryRevision: rev, profileRevision: rev)
    var metadata: [ContentValuePath: _ContentNodeMetadata] = [:]
    var pending: [(JSON, ContentValuePath)] = [(json, path)]
    while let (node, p) = pending.popLast() {
        let title: String
        if case .property(let key) = p.segments.last { title = key.string } else { title = "" }
        metadata[p] = .init(descriptor: .init(id: .init(generationID: generation, ordinal: UInt64(metadata.count)), schemaIdentity: schema,
            schemaAuthority: .authored, variantRevision: rev, semanticPlanRevision: rev, title: title, description: "",
            titleOrigins: [.init(kind: .displayFallback)], descriptionOrigins: [.init(kind: .absent)],
            requiredInParent: .notApplicable, allowsNull: .undetermined(.unsupportedSummary), annotations: [:]))
        switch node {
        case .object(let o): for m in o { pending.append((m.value, p.appending(.property(m.key)))) }
        case .array(let a): for i in a.indices { pending.append((a[i], p.appending(.index(UInt64(i))))) }
        default: break
        }
    }
    return try .prepare(verifiedJSON: json, address: .init(generationID: generation, collectionID: .init(exact: "catalog"), path: path),
                        metadata: metadata, retention: ledger.reserve(.retainedBytes, amount: 4096), generationLifetime: lifetime, budget: ledger)
}

@Suite struct CoreSemanticTests {
    @Test func CORE_001_missingNullAndEmptyAreDistinct() throws {
        let root = try value(JSON.parse(#"{"null":null,"s":"","a":[],"o":{}}"#))
        guard case .missing = try root.member("absent") else { Issue.record("absence collapsed"); return }
        guard case .present(let null) = try root.member("null"), case .present(let text) = try root.member("s"),
              case .present(let array) = try root.member("a"), case .present(let object) = try root.member("o") else {
            Issue.record("present value lost"); return
        }
        #expect(null.kind == .null); #expect(try text.stringValue().isEmpty)
        #expect(array.kind == .array); #expect(object.kind == .object)
        guard case .missing = try array.element(at: 0) else { Issue.record("empty array not empty"); return }
    }
    @Test func CORE_002_scalarSpellingAndEscapedKeyIdentity() throws {
        let composed = ContentCollectionID(exact: JSONKey("é")), decomposed = ContentCollectionID(exact: JSONKey("e\u{301}"))
        #expect(composed != decomposed); #expect(Set([composed, decomposed]).count == 2)
        let root = try value(JSON.parse(#"{"é":1,"e\u0301":2,"\u0061":true}"#))
        guard case .present(let a) = try root.member("a"), case .present(let c) = try root.member(composed.exact),
              case .present(let d) = try root.member(decomposed.exact) else { Issue.record("exact key lost"); return }
        #expect(try a.booleanValue()); #expect(try c.numberValue() != d.numberValue())
    }
    @Test func CORE_003_wrongKindNeverBecomesMissing() throws {
        let null = try value(.null), array = try value(.array([])), text = try value(.string("true"))
        for attempt: () throws -> Void in [{ _ = try null.member("x") }, { _ = try array.field("x") },
            { _ = try text.booleanValue() }, { _ = try null.numberValue() }, { _ = try text.element(at: 0) }] {
            do { try attempt(); Issue.record("wrong-kind access succeeded") }
            catch let f as ContentFailure { #expect(f.code == .wrongValueKind) }
        }
    }
    @Test func CORE_004_typedPathsAndEvidencePatterns() throws {
        #expect(ContentValuePath(segments: [.property("0")]) != ContentValuePath(segments: [.index(0)]))
        #expect(ContentEvidencePath(segments: [.property("*")]) != ContentEvidencePath(segments: [.arrayItems]))
        #expect(ContentEvidencePath(segments: [.index(0)]) != ContentEvidencePath(segments: [.arrayItems]))
        let root = try value(JSON.parse(#"[{"*":null}]"#))
        guard case .present(let element) = try root.element(at: 0), case .present(let field) = try element.field("*") else {
            Issue.record("child absent"); return
        }
        #expect(field.address.path.segments == [.index(0), .property("*")])
        #expect(field.descriptor.title == "*"); #expect(field.descriptor.description.isEmpty)
        #expect(field.descriptor.titleOrigins.first?.kind == .displayFallback)
        #expect(field.descriptor.descriptionOrigins.first?.kind == .absent)
    }
    @Test func CORE_005_exactNumbersAndBoundedEquality() throws {
        let a = try value(JSON.number(parsing: "1.0000000000000000001")), b = try value(JSON.number(parsing: "1"))
        #expect(try !a.equalsJSON(b, limits: .balanced)); #expect(try a.numberValue().originalLexeme == "1.0000000000000000001")
        let c = try value(JSON.number(parsing: "1.0"))
        #expect(try b.equalsJSON(c, limits: .balanced))
        var zero = JSONLimits.balanced; zero[.workUnits] = 0
        #expect(throws: JSONFailure.self) { try a.equalsJSON(a, limits: zero) }
    }
    @Test func CORE_006_checkedIndexConversion() throws {
        let root = try value(.array([]))
        #expect(throws: ContentFailure.self) { try root.element(at: UInt64.max) }
        guard case .missing = try root.element(at: UInt64(Int.max)) else { Issue.record("valid absent index changed"); return }
    }
    @Test func CORE_007_ordinalIsNotStableIdentity() throws {
        let record = try value(JSON.parse(#"{"id":"not-inferred"}"#), path: .init(segments: [.index(19)]))
        let locator = ContentEntryLocator(generationID: record.address.generationID, collectionID: record.address.collectionID, ordinal: 19)
        let entry = try ContentEntry(locator: locator, stableID: nil, value: record)
        #expect(entry.stableID == nil); #expect(entry.locator.ordinal == 19)
        #expect(throws: ContentFailure.self) { try ContentEntry(locator: .init(generationID: generation(2), collectionID: locator.collectionID, ordinal: 19), stableID: nil, value: record) }
    }
    @Test func CORE_008_childRetainsRegionAfterScopeClose() throws {
        let ledger = _ContentBudgetLedger(policy: .defaults(for: .read), phase: .reading)
        let releases = Mutex(0)
        var child: ContentValue?
        do {
            let root = try value(JSON.parse(#"{"v":true}"#), ledger: ledger, lifetime: .init { releases.withLock { $0 += 1 } })
            guard case .present(let v) = try root.member("v") else { Issue.record("missing child"); return }
            child = v; ledger.close()
        }
        #expect(try child?.booleanValue() == true); #expect(releases.withLock { $0 } == 0)
        #expect(ledger.snapshot().live[.retainedBytes] == 4096)
        withExtendedLifetime(child) {}
        child = nil
        #expect(releases.withLock { $0 } == 1); #expect(ledger.snapshot().live[.retainedBytes] == 0)
    }
    @Test func CORE_009_incompleteMetadataRejected() throws {
        let ledger = _ContentBudgetLedger(policy: .defaults(for: .read), phase: .reading)
        do {
            _=try ContentValue.prepare(verifiedJSON: .null, address: .init(generationID: generation(), collectionID: .init(exact: "c"), path: .init()),
                metadata: [:], retention: ledger.reserve(.retainedBytes, amount: 4096), generationLifetime: .init(onRelease: {}), budget: ledger)
            Issue.record("missing metadata accepted")
        } catch let failure as ContentFailure { #expect(failure.code == .artifactIntegrityFailure) }
        #expect(ledger.snapshot().live[.retainedBytes] == 0)
        #expect(ledger.snapshot().spent[.workUnits,default:0] > 0)
    }
    @Test func CORE_010_unknownRepresentationThrows() throws {
        let root = try value(.null)
        do { _ = try root.representation(named: "html"); Issue.record("unknown representation accepted") }
        catch let f as ContentFailure { #expect(f.code == .unknownRepresentation) }
    }
    @Test func CORE_011_opaqueIdentityValidationAndDomains() throws {
        #expect(throws: ContentFailure.self) { try ContentGenerationID(verifiedBytes: [0]) }
        #expect(throws: ContentFailure.self) { try ContentGenerationID(verifiedBytes: Array(repeating: 0, count: 16)) }
        #expect(try generation().description == "g1-" + String(repeating: "01", count: 16))
        #expect(try revision().description == "r1-" + String(repeating: "03", count: 32))
        #expect(try generation() != generation(2))
    }
}
