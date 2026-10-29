import JSON
import ContentCollectionsCore

enum ConsumerFailure: Error { case assertion }

// These functions compile the accepted read surface without inventing a public issuer.
func checkPreparedSurface(_ value: ContentValue, descriptor: ContentDescriptor, entry: ContentEntry,
                          collection: ContentCollection, reference: ContentReference, representation: ContentRepresentation) throws {
    let _: JSON = value.json
    let _: ContentValueAddress = value.address
    let _: ContentPresence<ContentValue> = try value.member(JSONKey("name"))
    let _: ContentPresence<ContentField> = try value.field(JSONKey("name"))
    let _: ContentPresence<ContentValue> = try value.element(at: UInt64(0))
    let _: JSONNumber = try value.numberValue()
    let _: Bool = try value.booleanValue()
    let _: String = try value.stringValue()
    let _: Bool = try value.equalsJSON(value, limits: .balanced)
    let _: ContentRepresentationAvailability = try value.representation(named: JSONKey("html"))
    let _: ContentSchemaIdentity = descriptor.schemaIdentity
    let _: ContentConstraintKnowledge<Bool> = descriptor.allowsNull
    let _: ContentSemanticFacets = value.semanticFacets
    let _: ContentEntryLocator = entry.locator
    let _: ContentSchemaAuthority = collection.schemaAuthority
    let _: ContentReferenceTarget = reference.target
    let _: ContentRepresentationContext = representation.context
}
func checkBudgetPort(_ context: any ContentBudgetContext) throws {
    try context.charge(.workUnits, amount: 1)
    let lease = try context.reserve(.retainedBytes, amount: 1)
    try context.checkCancellation()
    let _: any ContentBudgetContext = try context.scoped([.workUnits: 1])
    let allowance = try context.beginAllowance([.workUnits: 1]); allowance.consumeRemaining(); allowance.close()
    let snapshot = context.snapshot()
    let _: String = snapshot.accountingProfile
    let _: UInt64 = snapshot.cancellationQuantum
    lease.release()
}
@main struct PublicCoreConsumer {
    static func main() throws {
        let missing: ContentPresence<JSON> = .missing
        let present: ContentPresence<JSON> = .present(.null)
        guard case .missing = missing, case .present(.null) = present else { throw ConsumerFailure.assertion }
        print("EXT_CORE_001 missing and present null")
        let a = ContentCollectionID(exact: JSONKey("é")), b = ContentCollectionID(exact: JSONKey("e\u{301}"))
        guard a != b, Set([a, b]).count == 2 else { throw ConsumerFailure.assertion }
        guard ContentEntryID(exact: "a") == ContentEntryID(exact: JSONKey("a")) else { throw ConsumerFailure.assertion }
        print("EXT_CORE_002 exact scalar identities")
        let path = ContentValuePath(segments: [.property("*"), .index(UInt64.max)])
        let pattern = ContentEvidencePath(segments: [.arrayItems])
        guard path.segments.count == 2, pattern != .init(segments: [.property("*")]) else { throw ConsumerFailure.assertion }
        print("EXT_CORE_003 typed concrete and evidence paths")
        for root in ContentOperationalPolicy.Root.allCases {
            let policy = ContentOperationalPolicy.defaults(for: root)
            guard policy.caps.count == ContentBudgetMetric.allCases.count, policy.cancellationQuantum <= 1024 else { throw ConsumerFailure.assertion }
        }
        do { _ = try ContentOperationalPolicy(caps: [:], deadlineMilliseconds: 1); throw ConsumerFailure.assertion }
        catch let failure as ContentFailure { guard failure.code == .invalidOperationalPolicy, failure.category == .configuration else { throw ConsumerFailure.assertion } }
        print("EXT_CORE_004 complete finite policies and typed failure")
        guard ContentBudgetMetric.retainedBytes.kind == .live, ContentBudgetMetric.workUnits.kind == .cumulative,
              ContentBudgetMetric.valueDepth.kind == .capacity else { throw ConsumerFailure.assertion }
        print("EXT_CORE_005 metric kinds")
        guard supportedCoreOwnerTypes.count == 95 else { throw ConsumerFailure.assertion }
        print("EXT_CORE_006 all 95 public owner names compiled; accepted handle behavior deferred")
        let limits = ContentExposureLimits.defaults
        guard limits.caps.count == ContentExposureLimits.Metric.allCases.count,
              try limits.tightened([.bindings: 1000]).caps[.bindings] == 64 else { throw ConsumerFailure.assertion }
        let column = try ContentTabularColumn(header: "exact", path: .init(segments: [.property("a.b")]), kind: .string, missing: .literalText("M"), null: .literalText("N"))
        let policy = try ContentTabularExportPolicy(columns: [column], formula: .rejectRiskyText, maximumColumns: 1, maximumFieldUTF8Bytes: 8)
        guard policy.columns.count == 1, policy.columns[0].path.segments == [.property("a.b")] else { throw ConsumerFailure.assertion }
        print("EXT_CORE_007 finite exposure and explicit tabular declaration runtime")
        let revision = Array(repeating: UInt8(1), count: 32)
        do {
            _ = try ContentCapabilityEvidence(profile: "p", revision: revision, level: .runtimeQualified, target: "mac", buildRevision: Array(repeating: 1,count: 20), pinSetDigest: revision, checkEvidenceDigest: nil)
            throw ConsumerFailure.assertion
        } catch let failure as ContentFailure { guard failure.code == .invalidProfileConfiguration else { throw ConsumerFailure.assertion } }
        guard try ContentOperationalPolicy.defaults(for: .read).tightened(deadlineMilliseconds: 5).deadlineMilliseconds == 5 else { throw ConsumerFailure.assertion }
        print("EXT_CORE_008 evidence completeness and policy tightening runtime")
    }
}
