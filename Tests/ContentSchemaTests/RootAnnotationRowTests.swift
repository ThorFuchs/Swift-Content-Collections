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
