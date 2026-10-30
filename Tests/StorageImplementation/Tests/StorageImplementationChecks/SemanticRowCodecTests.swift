import Testing
import JSON
@testable import ContentCollectionsCore
@testable import ContentCollectionsStorage

private enum SemanticRowFixture {
    static let nodeHex = "534343560001060000000000000003000000000000000c6173736f63696174696f6e73050000000000000000000000000000000c64657363726970746f72494403000000000000000234320000000000000006666163657473050000000000000000"
    static let nodeHash = "sha256:0723c2738e17eb0567682e3497b2b86d8aafc586ade4037be5cf1546f77c4a4a"
    static let schemaHex = "53434356000106000000000000000500000000000000076469616c65637404000000000000002c68747470733a2f2f6a736f6e2d736368656d612e6f72672f64726166742f323032302d31322f736368656d610000000000000014666f726d6174506f6c6963795265766973696f6e04000000000000004372312d30353035303530353035303530353035303530353035303530353035303530353035303530353035303530353035303530353035303530353035303530353035000000000000001072656769737472795265766973696f6e04000000000000004372312d30343034303430343034303430343034303430343034303430343034303430343034303430343034303430343034303430343034303430343034303430343034000000000000000b7265736f7572636555524904000000000000001075726e3a6578616d706c653a726f6f74000000000000000e736368656d61446f63756d656e7404000000000000004372312d30333033303330333033303330333033303330333033303330333033303330333033303330333033303330333033303330333033303330333033303330333033"
    static let descriptorHex = "53434356000106000000000000000b000000000000000a616c6c6f77734e756c6c0600000000000000030000000000000006726561736f6e0000000000000000037461670400000000000000056b6e6f776e000000000000000576616c7565010000000000000013616e6e6f746174696f6e4172746966616374730500000000000000000000000000000011617574686f726974795265766973696f6e04000000000000004372312d30343034303430343034303430343034303430343034303430343034303430343034303430343034303430343034303430343034303430343034303430343034000000000000000b6465736372697074696f6e04000000000000000000000000000000116465736372697074696f6e4f726967696e060000000000000004000000000000000c636f6e7472696275746f7273050000000000000000000000000000000b66616c6c6261636b4b65790000000000000000046b696e64040000000000000006616273656e7400000000000000106f766572726964655265766973696f6e00000000000000000c64657363726970746f724944030000000000000002343200000000000000107265717569726564496e506172656e740600000000000000030000000000000006726561736f6e00000000000000000374616704000000000000000d6e6f744170706c696361626c65000000000000000576616c756500000000000000000e736368656d615265766973696f6e04000000000000004372312d3033303330333033303330333033303330333033303330333033303330333033303330333033303330333033303330333033303330333033303330333033303300000000000000057469746c65040000000000000000000000000000000b7469746c654f726967696e060000000000000004000000000000000c636f6e7472696275746f7273050000000000000000000000000000000b66616c6c6261636b4b65790000000000000000046b696e6404000000000000000f646973706c617946616c6c6261636b00000000000000106f766572726964655265766973696f6e00000000000000000f76617269616e745265766973696f6e04000000000000004372312d30353035303530353035303530353035303530353035303530353035303530353035303530353035303530353035303530353035303530353035303530353035"
    static let schemaHash = "sha256:88aa92d405222d35790c67eaaeedbd292a020b1fdfaa1ef3496fac19534b7523"
    static func codec(_ b: _ContentBudgetLedger) throws -> _SCCSemanticRowCodec { try .init(owner: .init(budget:b)) }
    static func schema() throws -> _SCCSchemaResourceRow {
        try .init(uri:"urn:example:root",dialect:"https://json-schema.org/draft/2020-12/schema",
                  schemaDocument:.init(verifiedBytes:Array(repeating:3,count:32)),registryRevision:.init(verifiedBytes:Array(repeating:4,count:32)),formatPolicyRevision:.init(verifiedBytes:Array(repeating:5,count:32)))
    }
    static func failure(_ code: ContentFailureCode, _ body: () throws -> Void) {
        do { try body(); Issue.record("expected failure") } catch let f as ContentFailure { #expect(f.code == code) }
        catch { Issue.record("unexpected error") }
    }
}
@Suite struct SemanticRowCodecContracts {
    @Test func SEM_ROW_001_exactNodeWireAndPublicUInt64() throws {
        let b = try CC04.root(), codec = try SemanticRowFixture.codec(b), key = try _SCCKOwner(budget:b).u64(7)
        let encoded = try codec.encodeNode(.init(nodeID:7,descriptorID:42),key:key)
        #expect(CC03.hex(encoded.wire.bytes) == SemanticRowFixture.nodeHex)
        #expect(encoded.blob.id.description == SemanticRowFixture.nodeHash)
        let decoded = try codec.decodeNode(encoded.wire.bytes,key:key)
        #expect(decoded.nodeID == 7 && decoded.descriptorID == 42)
        let wide = try codec.encodeNode(.init(nodeID:UInt64.max,descriptorID:UInt64.max),key:Array(repeating:255,count:8))
        #expect(try codec.decodeNode(wide.wire.bytes,key:Array(repeating:255,count:8)).descriptorID == UInt64.max)
    }
    @Test func SEM_ROW_002_schemaResourceExactWireAndIdentity() throws {
        let b = try CC04.root(), codec = try SemanticRowFixture.codec(b), input = try SemanticRowFixture.schema()
        let key = Array(input.uri.utf8), encoded = try codec.encodeSchema(input,key:key)
        #expect(CC03.hex(encoded.wire.bytes) == SemanticRowFixture.schemaHex)
        #expect(encoded.blob.id.description == SemanticRowFixture.schemaHash)
        let decoded = try codec.decodeSchema(encoded.wire.bytes,key:key)
        #expect(decoded.row.uri == input.uri && decoded.row.dialect == input.dialect)
        #expect(decoded.row.schemaDocument == input.schemaDocument && decoded.row.registryRevision == input.registryRevision)
        #expect(decoded.row.formatPolicyRevision == input.formatPolicyRevision)
    }
    @Test func SEM_ROW_003_rejectsForeignKeysAndHostileFrames() throws {
        let b = try CC04.root(), codec = try SemanticRowFixture.codec(b), key = Array("urn:example:root".utf8)
        let encoded = try codec.encodeSchema(SemanticRowFixture.schema(),key:key)
        for end in encoded.wire.bytes.indices {
            let q = try CC04.root(), c = try SemanticRowFixture.codec(q)
            SemanticRowFixture.failure(.artifactEncodingInvalid) { _ = try c.decodeSchema(Array(encoded.wire.bytes.prefix(end)),key:key) }
        }
        let q = try CC04.root(), c = try SemanticRowFixture.codec(q)
        SemanticRowFixture.failure(.artifactEncodingInvalid) { _ = try c.decodeSchema(encoded.wire.bytes,key:Array("urn:example:other".utf8)) }
        let r = try CC04.root(), node = try SemanticRowFixture.codec(r)
        SemanticRowFixture.failure(.artifactEncodingInvalid) { _ = try node.encodeNode(.init(nodeID:1,descriptorID:1),key:Array(repeating:0,count:8)) }
    }
    @Test func SEM_ROW_004_nonemptySemanticPayloadAndUnknownFieldsFailClosed() throws {
        for (source, expected): (String,ContentFailureCode) in [
            (#"{"associations":[],"descriptorID":1,"facets":[{}]}"#, .unsupportedRequiredProfile),
            (#"{"associations":[],"descriptorID":1,"facets":[],"unknown":null}"#, .artifactEncodingInvalid),
            (#"{"associations":[],"descriptorID":-1,"facets":[]}"#, .artifactEncodingInvalid)
        ] {
            let b = try CC04.root(), encoder = try _SCCVCodec(budget:b), encoded = try encoder.encode(JSON.parse(source))
            let q = try CC04.root(), codec = try SemanticRowFixture.codec(q)
            SemanticRowFixture.failure(expected) { _ = try codec.decodeNode(encoded.wire.bytes,key:Array(repeating:0,count:8)) }
        }
    }
    @Test func SEM_ROW_005_retainedRowAndCancelCannotMintMetadata() throws {
        let b = try CC04.root(), codec = try SemanticRowFixture.codec(b), input = try SemanticRowFixture.schema(), key = Array(input.uri.utf8)
        var encoded: _SCCVEncoded? = try codec.encodeSchema(input,key:key)
        var observed: _SCCSchemaResourceObservation? = try codec.decodeSchema(encoded!.wire.bytes,key:key)
        var row: _SCCSchemaResourceRow? = observed!.row
        b.close(); encoded = nil; observed = nil
        #expect(row?.uri == input.uri && b.snapshot().live[.retainedBytes,default:0] > 0)
        row = nil; #expect(b.snapshot().live[.retainedBytes,default:0] == 0)
        let cancelled = try CC04.root(); _ = cancelled.observe(.cancelled,phase:.verification,signal:.sigterm)
        SemanticRowFixture.failure(.cancelled) { _ = try SemanticRowFixture.codec(cancelled).encodeSchema(input,key:key) }
        #expect(cancelled.snapshot().primary?.signal == .sigterm)
    }
    @Test func SEM_ROW_006_actualMemoryStageAndPhysicalVerification() throws {
        let b = try CC04.root(), owner = try _SCCTOwner(budget:b), codec = try _SCCSemanticRowCodec(owner:owner)
        let row = try SemanticRowFixture.schema(), key = Array(row.uri.utf8), encoded = try codec.encodeSchema(row,key:key)
        let stage = try _SCCMemoryObjectStage(owner:owner.physical,maximumObjects:4,maximumBytes:65536)
        let builder = try _SCCKBuilder(owner:owner.physical,total:UInt64(encoded.wire.bytes.count),stage:stage)
        try builder.append(encoded.wire.bytes[...]); let layout = try builder.finish()
        #expect(layout.anchor.blob == encoded.blob.id)
        let result = try _SCCKVerifier(owner:owner.physical,source:stage).prepare(layout.anchor,offset:0,length:layout.anchor.total,full:true)
        #expect(result.fullRawVerified && result.bytes == encoded.wire.bytes)
        let decoded = try codec.decodeSchema(result.bytes,key:key)
        #expect(decoded.row.schemaDocument == row.schemaDocument)
    }
    @Test func SEM_ROW_007_invalidRevisionAndExactScalarKeyFail() throws {
        let b = try CC04.root(), encoder = try _SCCVCodec(budget:b)
        let source = #"{"dialect":"d","formatPolicyRevision":"r1-FFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFF","registryRevision":"r1-0404040404040404040404040404040404040404040404040404040404040404","resourceURI":"é","schemaDocument":"r1-0303030303030303030303030303030303030303030303030303030303030303"}"#
        let encoded = try encoder.encode(JSON.parse(source))
        let c = try CC04.root()
        SemanticRowFixture.failure(.artifactEncodingInvalid) { _ = try SemanticRowFixture.codec(c).decodeSchema(encoded.wire.bytes,key:Array("é".utf8)) }
        let d = try CC04.root()
        SemanticRowFixture.failure(.artifactEncodingInvalid) { _ = try SemanticRowFixture.codec(d).decodeSchema(encoded.wire.bytes,key:Array("e\u{301}".utf8)) }
    }
    @Test func SEM_ROW_008_rootFallbackDescriptorIndependentVectorAndLifetime() throws {
        let b = try CC04.root(), codec = try SemanticRowFixture.codec(b), s = try SemanticRowFixture.schema()
        let input = _SCCRootFallbackDescriptorRow(descriptorID:42,schemaRevision:s.schemaDocument,
            authorityRevision:s.registryRevision,variantRevision:s.formatPolicyRevision,allowsNull:.known(false))
        let key = try _SCCKOwner(budget:b).u64(42)
        var encoded: _SCCVEncoded? = try codec.encodeRootFallbackDescriptor(input,key:key)
        #expect(CC03.hex(encoded!.wire.bytes) == SemanticRowFixture.descriptorHex)
        #expect(encoded!.blob.id.description == "sha256:84f82f56dc153f75dcb0d61c36b026b310b40d03b6dbf203660a1b460c3c87c9")
        var decoded: _SCCRootFallbackDescriptorRow? = try codec.decodeRootFallbackDescriptor(encoded!.wire.bytes,key:key)
        #expect(decoded?.descriptorID == 42 && decoded?.allowsNull == .known(false))
        #expect(decoded?.schemaRevision == s.schemaDocument && decoded?.authorityRevision == s.registryRevision && decoded?.variantRevision == s.formatPolicyRevision)
        b.close(); encoded = nil
        #expect(b.snapshot().live[.retainedBytes,default:0] > 0 && decoded?.allowsNull == .known(false))
        decoded = nil; #expect(b.snapshot().live[.retainedBytes,default:0] == 0)
    }
    @Test func SEM_ROW_009_descriptorKnowledgeAndUnknownContributorsStayClosed() throws {
        for knowledge: ContentConstraintKnowledge<Bool> in [.known(true),.known(false),.undetermined(.contextDependent),.undetermined(.unsupportedSummary)] {
            let b = try CC04.root(), codec = try SemanticRowFixture.codec(b), s = try SemanticRowFixture.schema()
            let row = _SCCRootFallbackDescriptorRow(descriptorID:0,schemaRevision:s.schemaDocument,authorityRevision:s.registryRevision,variantRevision:s.formatPolicyRevision,allowsNull:knowledge)
            let bytes = try codec.encodeRootFallbackDescriptor(row,key:Array(repeating:0,count:8))
            #expect(try codec.decodeRootFallbackDescriptor(bytes.wire.bytes,key:Array(repeating:0,count:8)).allowsNull == knowledge)
        }
        let b = try CC04.root(), codec = try SemanticRowFixture.codec(b), s = try SemanticRowFixture.schema()
        let invalid = _SCCRootFallbackDescriptorRow(descriptorID:0,schemaRevision:s.schemaDocument,authorityRevision:s.registryRevision,variantRevision:s.formatPolicyRevision,allowsNull:.notApplicable)
        SemanticRowFixture.failure(.artifactEncodingInvalid) { _ = try codec.encodeRootFallbackDescriptor(invalid,key:Array(repeating:0,count:8)) }
        let r = try CC04.root(), c = try SemanticRowFixture.codec(r)
        let correct = _SCCRootFallbackDescriptorRow(descriptorID:1,schemaRevision:s.schemaDocument,authorityRevision:s.registryRevision,variantRevision:s.formatPolicyRevision,allowsNull:.known(true))
        SemanticRowFixture.failure(.artifactEncodingInvalid) { _ = try c.encodeRootFallbackDescriptor(correct,key:Array(repeating:0,count:8)) }
    }
    @Test func SEM_ROW_010_descriptorHostileOriginsAndPrefixesFail() throws {
        let b = try CC04.root(), codec = try SemanticRowFixture.codec(b), s = try SemanticRowFixture.schema()
        let row = _SCCRootFallbackDescriptorRow(descriptorID:0,schemaRevision:s.schemaDocument,authorityRevision:s.registryRevision,
                                                 variantRevision:s.formatPolicyRevision,allowsNull:.known(true))
        let key = Array(repeating:UInt8(0),count:8), encoded = try codec.encodeRootFallbackDescriptor(row,key:key)
        for end in encoded.wire.bytes.indices {
            let q = try CC04.root()
            SemanticRowFixture.failure(.artifactEncodingInvalid) { _ = try SemanticRowFixture.codec(q).decodeRootFallbackDescriptor(Array(encoded.wire.bytes.prefix(end)),key:key) }
        }
        let needle = Array("displayFallback".utf8), source = encoded.wire.bytes
        let index = try #require((0...(source.count-needle.count)).first { Array(source[$0..<$0+needle.count]) == needle })
        var mutated = source; mutated[index] = 0x58
        let q = try CC04.root()
        SemanticRowFixture.failure(.unsupportedRequiredProfile) { _ = try SemanticRowFixture.codec(q).decodeRootFallbackDescriptor(mutated,key:key) }
    }
}
