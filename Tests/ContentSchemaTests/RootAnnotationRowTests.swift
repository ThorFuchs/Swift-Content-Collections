import Testing
import JSON
@testable import ContentCollectionsCore
@testable import ContentCollectionsSchema
@testable import ContentCollectionsStorage

@Suite struct RootAnnotationRowContracts {
    private func budget() throws -> _ContentBudgetLedger {
        .init(policy:try .init(caps:ContentOperationalPolicy.defaults(for:.build).caps,deadlineMilliseconds:300000,cancellationQuantum:7),phase:.schema)
    }
    @Test func ROOT_ROW_001_actualNativeAnnotationEvidenceAndExactOrigins() throws {
        let b = try budget(), schema = try JSON.parse(#"{"title":"","description":"e\u0301"}"#)
        let compiled = try ContentSchemaCompiler().compile(.init(authored:schema),budget:b)
        let bound = try compiled.bindIdentity(using:_SCCSchemaCanonicalCodec()), evidence = try bound.evaluateRoot(.null)
        let owner = try _SCCTOwner(budget:b), codec = try _SCCSemanticRowCodec(owner:owner), key = owner.physical.u64(3)
        // An operational test revision is deliberately not authority evidence.
        let bytes = try codec.encodeRootAnnotatedDescriptor(facts:evidence.facts,schema:evidence.schemaIdentity,
            authority:evidence.schemaIdentity.profileRevision,variant:evidence.variantRevision,descriptorID:3,key:key)
        let row = try codec.decodeRootAnnotatedDescriptor(bytes.wire.bytes,key:key)
        #expect(row.title.isEmpty && Array(row.description.utf8) == [101,204,129])
        #expect(row.schemaRevision == evidence.schemaIdentity.documentRevision && row.variantRevision == evidence.variantRevision)
        #expect(row.allowsNull == .known(true))
        if case .annotation(let uri) = row.titleOrigin { #expect(uri == "urn:swift-json:root#/title") } else { Issue.record("explicit empty lost annotation origin") }
        if case .annotation(let uri) = row.descriptionOrigin { #expect(uri == "urn:swift-json:root#/description") } else { Issue.record("description origin lost") }
    }
    @Test func ROOT_ROW_002_fallbackAndUnsupportedOtherAnnotations() throws {
        let a = try budget(), compiled = try ContentSchemaCompiler().compile(.init(authored:.boolean(true)),budget:a)
        let evidence = try compiled.bindIdentity(using:_SCCSchemaCanonicalCodec()).evaluateRoot(.null)
        let owner = try _SCCTOwner(budget:a), codec = try _SCCSemanticRowCodec(owner:owner), key = owner.physical.u64(0)
        let bytes = try codec.encodeRootAnnotatedDescriptor(facts:evidence.facts,schema:evidence.schemaIdentity,
            authority:evidence.schemaIdentity.profileRevision,variant:evidence.variantRevision,descriptorID:0,key:key)
        let row = try codec.decodeRootAnnotatedDescriptor(bytes.wire.bytes,key:key)
        if case .fallback = row.titleOrigin {} else { Issue.record("root fallback lost") }
        if case .absent = row.descriptionOrigin {} else { Issue.record("absent description lost") }
        let b = try budget(), c = try ContentSchemaCompiler().compile(.init(authored:JSON.parse(#"{"default":3}"#)),budget:b)
        let e = try c.bindIdentity(using:_SCCSchemaCanonicalCodec()).evaluateRoot(.null), o = try _SCCTOwner(budget:b)
        do { _ = try _SCCSemanticRowCodec(owner:o).encodeRootAnnotatedDescriptor(facts:e.facts,schema:e.schemaIdentity,
            authority:e.schemaIdentity.profileRevision,variant:e.variantRevision,descriptorID:0,key:o.physical.u64(0)); Issue.record("nonempty annotation artifacts omitted") }
        catch let f as ContentFailure { #expect(f.code == .unsupportedRequiredProfile) }
    }
    @Test func ROOT_ROW_003_hostileContributorsAndKeysAreRejected() throws {
        let b = try budget(), compiled = try ContentSchemaCompiler().compile(.init(authored:JSON.parse(#"{"title":"Name"}"#)),budget:b)
        let evidence = try compiled.bindIdentity(using:_SCCSchemaCanonicalCodec()).evaluateRoot(.null)
        let owner = try _SCCTOwner(budget:b), codec = try _SCCSemanticRowCodec(owner:owner), key = owner.physical.u64(0)
        let bytes = try codec.encodeRootAnnotatedDescriptor(facts:evidence.facts,schema:evidence.schemaIdentity,
            authority:evidence.schemaIdentity.profileRevision,variant:evidence.variantRevision,descriptorID:0,key:key).wire.bytes
        func reject(_ mutated: [UInt8], _ inputKey: [UInt8], _ expected: ContentFailureCode) throws {
            let ledger = try budget(), test = try _SCCSemanticRowCodec(owner:_SCCTOwner(budget:ledger))
            do { _ = try test.decodeRootAnnotatedDescriptor(mutated,key:inputKey); Issue.record("hostile descriptor accepted") }
            catch let failure as ContentFailure { #expect(failure.code == expected) }
        }
        try reject(bytes,owner.physical.u64(1),.artifactEncodingInvalid)
        let needle = Array("schemaAnnotations".utf8)
        let position = try #require((0...(bytes.count-needle.count)).first { Array(bytes[$0..<$0+needle.count]) == needle })
        var wrongKind = bytes; wrongKind[position] = 0x58
        try reject(wrongKind,key,.unsupportedRequiredProfile)
        let property = Array("property".utf8)
        let p = try #require((0...(bytes.count-property.count)).first { Array(bytes[$0..<$0+property.count]) == property })
        var wrongPath = bytes; wrongPath[p] = 0x58
        try reject(wrongPath,key,.artifactEncodingInvalid)
        try reject(Array(bytes.dropLast()),key,.artifactEncodingInvalid)
    }
    @Test func ROOT_ROW_004_retainedObservationAndCancellation() throws {
        let b = try budget(), compiled = try ContentSchemaCompiler().compile(.init(authored:JSON.parse(#"{"title":"Name"}"#)),budget:b)
        let evidence = try compiled.bindIdentity(using:_SCCSchemaCanonicalCodec()).evaluateRoot(.null)
        let owner = try _SCCTOwner(budget:b), codec = try _SCCSemanticRowCodec(owner:owner), key = owner.physical.u64(0)
        let bytes = try codec.encodeRootAnnotatedDescriptor(facts:evidence.facts,schema:evidence.schemaIdentity,
            authority:evidence.schemaIdentity.profileRevision,variant:evidence.variantRevision,descriptorID:0,key:key)
        var row: _SCCRootAnnotatedDescriptorRow? = try codec.decodeRootAnnotatedDescriptor(bytes.wire.bytes,key:key)
        b.close()
        #expect(row?.title == "Name" && b.snapshot().live[.retainedBytes,default:0] > 0)
        row = nil
        let cancelled = try budget(); _ = cancelled.observe(.cancelled,phase:.verification,signal:.sigterm)
        do { _ = try _SCCSemanticRowCodec(owner:_SCCTOwner(budget:cancelled)).decodeRootAnnotatedDescriptor(bytes.wire.bytes,key:key); Issue.record("cancelled decode accepted") }
        catch let failure as ContentFailure { #expect(failure.code == .cancelled) }
        #expect(cancelled.snapshot().primary?.signal == .sigterm)
    }

}

private struct RootRowReplay: _ContentRootDescriptorRowCodec {
    let observation: any _ContentRootDescriptorRowObservation
    func encode(_ request: _ContentRootDescriptorRowRequest, budget: _ContentBudgetLedger) throws -> any _ContentRootDescriptorRowObservation { observation }
}
private final class RootRowForeignLedgerObservation: _ContentRootDescriptorRowObservation {
    let request: _ContentRootDescriptorRowRequest
    let wrapped: any _ContentRootDescriptorRowObservation
    init(request: _ContentRootDescriptorRowRequest, wrapped: any _ContentRootDescriptorRowObservation) { self.request = request; self.wrapped = wrapped }
    var wire: [UInt8] { wrapped.wire }
    var rawBlob: ContentBlobID { wrapped.rawBlob }
    func check(budget: _ContentBudgetLedger) throws { try wrapped.check(budget: budget) }
}
private struct RootRowForeignLedger: _ContentRootDescriptorRowCodec {
    let foreign: _ContentBudgetLedger
    func encode(_ request: _ContentRootDescriptorRowRequest, budget: _ContentBudgetLedger) throws -> any _ContentRootDescriptorRowObservation {
        RootRowForeignLedgerObservation(request: request, wrapped: try _SCCRootDescriptorRowCodec().encode(request, budget: foreign))
    }
}
@Suite struct RootDescriptorWireEvidenceContracts {
    private func budget() throws -> _ContentBudgetLedger {
        .init(policy:try .init(caps:ContentOperationalPolicy.defaults(for:.build).caps,deadlineMilliseconds:300000,cancellationQuantum:7),phase:.schema)
    }
    @Test func ROOT_WIRE_001_realOwnerBindsNativeFactsAndRetainsAfterClose() throws {
        let root = try budget()
        func make() throws -> _ContentRootDescriptorWireEvidence {
            let compiled = try ContentSchemaCompiler().compile(.init(authored: JSON.parse(#"{"title":"","description":"e\u0301"}"#)), budget:root)
            let evidence = try compiled.bindIdentity(using:_SCCSchemaCanonicalCodec()).evaluateRoot(.null)
            let wire = try evidence.encodeDescriptorRow(authority:evidence.schemaIdentity.profileRevision,descriptorID:7,using:_SCCRootDescriptorRowCodec())
            let owner = try _SCCTOwner(budget:root)
            let decoded = try _SCCSemanticRowCodec(owner:owner).decodeRootAnnotatedDescriptor(wire.wire,key:owner.physical.u64(7))
            #expect(decoded.schemaRevision == evidence.schemaIdentity.documentRevision && decoded.variantRevision == evidence.variantRevision)
            #expect(decoded.title.isEmpty && Array(decoded.description.utf8) == [101,204,129])
            if case .annotation(let uri) = decoded.titleOrigin { #expect(uri == "urn:swift-json:root#/title") } else { Issue.record("missing origin") }
            compiled.close(); return wire
        }
        var result: _ContentRootDescriptorWireEvidence? = try make()
        root.close()
        #expect(result!.wire.count > 6 && root.snapshot().live[.retainedBytes,default:0] > 0)
        result = nil
        #expect(root.snapshot().live[.retainedBytes,default:0] == 0)
    }
    @Test func ROOT_WIRE_002_replayAndForeignLedgerAreRejected() throws {
        let b = try budget(), c = try ContentSchemaCompiler().compile(.init(authored:.boolean(true)),budget:b)
        let evidence = try c.bindIdentity(using:_SCCSchemaCanonicalCodec()).evaluateRoot(.null)
        let request = _ContentRootDescriptorRowRequest(facts:evidence.facts,schema:evidence.schemaIdentity,
            authority:evidence.schemaIdentity.profileRevision,variant:evidence.variantRevision,descriptorID:0)
        let old = try _SCCRootDescriptorRowCodec().encode(request,budget:b)
        do { _ = try evidence.encodeDescriptorRow(authority:evidence.schemaIdentity.profileRevision,descriptorID:0,using:RootRowReplay(observation:old)); Issue.record("replay accepted") }
        catch let failure as ContentFailure { #expect(failure.code == .evidenceMismatch) }
        let q = try budget(), d = try ContentSchemaCompiler().compile(.init(authored:.boolean(true)),budget:q)
        let e = try d.bindIdentity(using:_SCCSchemaCanonicalCodec()).evaluateRoot(.null), foreign = try budget()
        do { _ = try e.encodeDescriptorRow(authority:e.schemaIdentity.profileRevision,descriptorID:0,using:RootRowForeignLedger(foreign:foreign)); Issue.record("foreign ledger accepted") }
        catch let failure as ContentFailure { #expect(failure.code == .evidenceMismatch) }
    }
    @Test func ROOT_WIRE_003_unsupportedAnnotationsAndClosedLedgerFail() throws {
        let b = try budget(), c = try ContentSchemaCompiler().compile(.init(authored:JSON.parse(#"{"default":3}"#)),budget:b)
        let e = try c.bindIdentity(using:_SCCSchemaCanonicalCodec()).evaluateRoot(.null)
        do { _ = try e.encodeDescriptorRow(authority:e.schemaIdentity.profileRevision,descriptorID:0,using:_SCCRootDescriptorRowCodec()); Issue.record("annotation discarded") }
        catch let failure as ContentFailure { #expect(failure.code == .unsupportedRequiredProfile) }
        let q = try budget(), d = try ContentSchemaCompiler().compile(.init(authored:.boolean(true)),budget:q)
        let f = try d.bindIdentity(using:_SCCSchemaCanonicalCodec()).evaluateRoot(.null)
        d.close()
        do { _ = try f.encodeDescriptorRow(authority:f.schemaIdentity.profileRevision,descriptorID:0,using:_SCCRootDescriptorRowCodec()); Issue.record("closed ledger issued") }
        catch let failure as ContentFailure { #expect(failure.code == .readScopeClosed) }
    }
    @Test func ROOT_WIRE_004_cancellationKeepsFirstCause() throws {
        let b = try budget(), c = try ContentSchemaCompiler().compile(.init(authored:.boolean(true)),budget:b)
        let e = try c.bindIdentity(using:_SCCSchemaCanonicalCodec()).evaluateRoot(.null)
        _ = b.observe(.cancelled,phase:.schema,signal:.sigterm)
        do { _ = try e.encodeDescriptorRow(authority:e.schemaIdentity.profileRevision,descriptorID:0,using:_SCCRootDescriptorRowCodec()); Issue.record("cancelled issuance") }
        catch let failure as ContentFailure { #expect(failure.code == .cancelled) }
        #expect(b.snapshot().primary?.signal == .sigterm)
    }

}
