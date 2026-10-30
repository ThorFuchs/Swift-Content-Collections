import ContentCollectionsCore
import JSON

/// Decoded row observations are unqualified bytes, never accepted metadata,
/// schema authority, a complete table or a seal.
package struct _SCCEmptyNodeSemanticsRow: Sendable {
    package let nodeID: UInt64
    package let descriptorID: UInt64
    package init(nodeID: UInt64, descriptorID: UInt64) { self.nodeID = nodeID; self.descriptorID = descriptorID }
}
/// Root-only fallback/absent descriptor wire observation. It is not an
/// effective descriptor or evidence that annotation contributors are absent.
package struct _SCCRootFallbackDescriptorRow {
    package let descriptorID: UInt64
    package let schemaRevision: ContentRevisionID
    package let authorityRevision: ContentRevisionID
    package let variantRevision: ContentRevisionID
    package let allowsNull: ContentConstraintKnowledge<Bool>
    private let decoded: _SCCVDecoded?
    private let region: _ContentResidentRegion?
    package init(descriptorID: UInt64, schemaRevision: ContentRevisionID, authorityRevision: ContentRevisionID,
                 variantRevision: ContentRevisionID, allowsNull: ContentConstraintKnowledge<Bool>) {
        self.descriptorID = descriptorID; self.schemaRevision = schemaRevision; self.authorityRevision = authorityRevision
        self.variantRevision = variantRevision; self.allowsNull = allowsNull; decoded = nil; region = nil
    }
    fileprivate init(descriptorID: UInt64, schemaRevision: ContentRevisionID, authorityRevision: ContentRevisionID,
                     variantRevision: ContentRevisionID, allowsNull: ContentConstraintKnowledge<Bool>,
                     decoded: _SCCVDecoded, region: _ContentResidentRegion) {
        self.descriptorID = descriptorID; self.schemaRevision = schemaRevision; self.authorityRevision = authorityRevision
        self.variantRevision = variantRevision; self.allowsNull = allowsNull; self.decoded = decoded; self.region = region
    }
}
package struct _SCCSchemaResourceRow {
    package let uri: String
    package let dialect: String
    package let schemaDocument: ContentRevisionID
    package let registryRevision: ContentRevisionID
    package let formatPolicyRevision: ContentRevisionID
    private let retained: _SCCVDecoded?
    private let rowRegion: _ContentResidentRegion?
    package init(uri: String, dialect: String, schemaDocument: ContentRevisionID,
                 registryRevision: ContentRevisionID, formatPolicyRevision: ContentRevisionID) {
        self.uri = uri; self.dialect = dialect; self.schemaDocument = schemaDocument
        self.registryRevision = registryRevision; self.formatPolicyRevision = formatPolicyRevision; retained = nil; rowRegion = nil
    }
    fileprivate init(uri: String, dialect: String, schemaDocument: ContentRevisionID,
                     registryRevision: ContentRevisionID, formatPolicyRevision: ContentRevisionID, decoded: _SCCVDecoded,
                     rowRegion: _ContentResidentRegion) {
        self.uri = uri; self.dialect = dialect; self.schemaDocument = schemaDocument
        self.registryRevision = registryRevision; self.formatPolicyRevision = formatPolicyRevision; retained = decoded; self.rowRegion = rowRegion
    }
}
package final class _SCCSchemaResourceObservation {
    package let row: _SCCSchemaResourceRow
    private let decoded: _SCCVDecoded
    fileprivate init(row: _SCCSchemaResourceRow, decoded: _SCCVDecoded) { self.row = row; self.decoded = decoded }
}
package enum _SCCRootTextOrigin {
    case fallback, absent, annotation(absoluteURI: String?)
}
/// This remains an unqualified row observation, including its typed provenance.
package struct _SCCRootAnnotatedDescriptorRow {
    package let descriptorID: UInt64
    package let schemaRevision: ContentRevisionID
    package let authorityRevision: ContentRevisionID
    package let variantRevision: ContentRevisionID
    package let title: String
    package let description: String
    package let titleOrigin: _SCCRootTextOrigin
    package let descriptionOrigin: _SCCRootTextOrigin
    package let allowsNull: ContentConstraintKnowledge<Bool>
    private let decoded: _SCCVDecoded
    private let region: _ContentResidentRegion
    fileprivate init(id: UInt64, schema: ContentRevisionID, authority: ContentRevisionID, variant: ContentRevisionID,
                     title: String, description: String, titleOrigin: _SCCRootTextOrigin, descriptionOrigin: _SCCRootTextOrigin,
                     allowsNull: ContentConstraintKnowledge<Bool>, decoded: _SCCVDecoded, region: _ContentResidentRegion) {
        descriptorID = id; schemaRevision = schema; authorityRevision = authority; variantRevision = variant
        self.title = title; self.description = description; self.titleOrigin = titleOrigin
        self.descriptionOrigin = descriptionOrigin; self.allowsNull = allowsNull; self.decoded = decoded; self.region = region
    }
}

/// Closed wire codecs only. Empty facets/associations are valid wire data but
/// never prove that the actual semantic plan requested none. Nonempty payloads
/// remain explicitly unsupported until their actual owning codecs exist.
package final class _SCCSemanticRowCodec {
    package static let nodeProfile = "scc.node-semantics.v1"
    package static let schemaProfile = "scc.schema-resource.v1"
    package static let descriptorProfile = "scc.descriptor.v1"
    private let owner: _SCCTOwner
    private let value: _SCCVCodec
    package init(owner: _SCCTOwner) throws { self.owner = owner; value = try .init(budget: owner.budget) }
    private func compare(_ a: String, _ b: String) throws -> Bool {
        var x = a.utf8.makeIterator(), y = b.utf8.makeIterator()
        while true { try owner.work(1); let l = x.next(), r = y.next(); if l != r { return false }; if l == nil { return true } }
    }
    private func text(_ text: String, limit: UInt64, nonempty: Bool = true) throws {
        var count: UInt64 = 0
        for _ in text.utf8 { try owner.work(1); count = try owner.add(count, 1); try owner.cap(count, limit) }
        guard !nonempty || count > 0 else { throw owner.fail(.artifactEncodingInvalid) }
    }
    private func object(_ fields: [(String, JSON)]) throws -> JSON {
        .object(try value.json(.objectBuild) { limits in try JSONObject.build(limits: limits) { builder in
            for (key, entry) in fields { try owner.work(1); try builder.append(key, value: entry) }
        } })
    }
    private func fields(_ json: JSON, _ names: [String]) throws -> JSONObject {
        guard case .object(let object) = json, object.count == names.count else { throw owner.fail(.artifactEncodingInvalid) }
        for (i, name) in names.enumerated() { guard try compare(object[i].key.string, name) else { throw owner.fail(.artifactEncodingInvalid) } }
        return object
    }
    private func revision(_ json: JSON) throws -> ContentRevisionID {
        guard case .string(let string) = json else { throw owner.fail(.artifactEncodingInvalid) }
        var iterator = string.utf8.makeIterator()
        for expected in "r1-".utf8 { try owner.work(1); guard iterator.next() == expected else { throw owner.fail(.artifactEncodingInvalid) } }
        var bytes: [UInt8] = []; bytes.reserveCapacity(32)
        for _ in 0..<32 {
            func nibble(_ byte: UInt8?) throws -> UInt8 {
                try owner.work(1)
                guard let byte else { throw owner.fail(.artifactEncodingInvalid) }
                switch byte { case 48...57: return byte - 48; case 97...102: return byte - 87; default: throw owner.fail(.artifactEncodingInvalid) }
            }
            let high = try nibble(iterator.next()), low = try nibble(iterator.next()); bytes.append(high * 16 + low)
        }
        try owner.work(1); guard iterator.next() == nil else { throw owner.fail(.artifactEncodingInvalid) }
        return try .init(verifiedBytes: bytes)
    }
    private func string(_ json: JSON) throws -> String {
        guard case .string(let value) = json else { throw owner.fail(.artifactEncodingInvalid) }; return value
    }
    private func knowledge(_ k: ContentConstraintKnowledge<Bool>) throws -> JSON {
        let tag: String, reason: JSON, result: JSON
        switch k {
        case .known(let b): tag = "known"; reason = .null; result = .boolean(b)
        case .notApplicable: tag = "notApplicable"; reason = .null; result = .null
        case .undetermined(let why): tag = "undetermined"; reason = .string(why.rawValue); result = .null
        }
        return try object([("reason", reason), ("tag", .string(tag)), ("value", result)])
    }
    private func parseKnowledge(_ json: JSON) throws -> ContentConstraintKnowledge<Bool> {
        let o = try fields(json, ["reason", "tag", "value"]), tag = try string(o[1].value)
        if try compare(tag, "known") {
            guard o[0].value == .null, case .boolean(let b) = o[2].value else { throw owner.fail(.artifactEncodingInvalid) }
            return .known(b)
        }
        if try compare(tag, "notApplicable") {
            guard o[0].value == .null, o[2].value == .null else { throw owner.fail(.artifactEncodingInvalid) }; return .notApplicable
        }
        if try compare(tag, "undetermined") {
            guard o[2].value == .null, case .string(let reason) = o[0].value else { throw owner.fail(.artifactEncodingInvalid) }
            if try compare(reason, "unsupportedSummary") { return .undetermined(.unsupportedSummary) }
            if try compare(reason, "contextDependent") { return .undetermined(.contextDependent) }
            throw owner.fail(.unsupportedRequiredProfile)
        }
        throw owner.fail(.artifactEncodingInvalid)
    }
    private func rootOrigin(_ kind: String) throws -> JSON {
        try object([("contributors", .array([])), ("fallbackKey", .null), ("kind", .string(kind)), ("overrideRevision", .null)])
    }
    private func checkRootOrigin(_ json: JSON, kind: String) throws {
        let o = try fields(json, ["contributors", "fallbackKey", "kind", "overrideRevision"])
        guard case .array(let contributors) = o[0].value else { throw owner.fail(.artifactEncodingInvalid) }
        guard contributors.isEmpty, o[1].value == .null, o[3].value == .null,
              try compare(string(o[2].value), kind) else { throw owner.fail(.unsupportedRequiredProfile) }
    }
    private func uriKey(_ uri: String, key: [UInt8]) throws {
        let cap = min(UInt64(1024), min(owner.limits.keyBytes, owner.budget.snapshot().caps[.physicalTableKeyBytes]!))
        try text(uri, limit: cap)
        guard UInt64(key.count) <= cap else { throw owner.fail(.limitExceeded) }
        var iterator = uri.utf8.makeIterator()
        for byte in key { try owner.work(1); guard iterator.next() == byte else { throw owner.fail(.artifactEncodingInvalid) } }
        try owner.work(1); guard iterator.next() == nil else { throw owner.fail(.artifactEncodingInvalid) }
    }
    package func encodeNode(_ row: _SCCEmptyNodeSemanticsRow, key: [UInt8]) throws -> _SCCVEncoded {
        try owner.call(); try owner.event(.row)
        guard key.count == 8 else { throw owner.fail(.artifactEncodingInvalid) }
        try owner.work(8); guard key == owner.physical.u64(row.nodeID) else { throw owner.fail(.artifactEncodingInvalid) }
        let scratch = try owner.budget.reserve(.retainedBytes, amount: value.regionBytes); defer { scratch.release() }
        try owner.work(20); let number = JSON.number(JSONNumber(integer: row.descriptorID))
        let json = try object([("associations", .array([])), ("descriptorID", number), ("facets", .array([]))])
        return try value.encode(json)
    }
    package func decodeNode(_ bytes: [UInt8], key: [UInt8]) throws -> _SCCEmptyNodeSemanticsRow {
        try owner.call(); try owner.event(.row)
        guard key.count == 8 else { throw owner.fail(.artifactEncodingInvalid) }
        try owner.work(8); let node = key.reduce(UInt64(0)) { ($0 << 8) | UInt64($1) }
        let decoded = try value.decode(bytes), o = try fields(decoded.value, ["associations", "descriptorID", "facets"])
        guard case .array(let associations) = o[0].value, case .array(let facets) = o[2].value else { throw owner.fail(.artifactEncodingInvalid) }
        guard associations.isEmpty, facets.isEmpty else { throw owner.fail(.unsupportedRequiredProfile) }
        guard case .number(let n) = o[1].value else { throw owner.fail(.artifactEncodingInvalid) }
        let descriptor = try value.json(.ordinalInteger) { try n.integer(as: UInt64.self, limits: $0) }
        try owner.event(.result); withExtendedLifetime(decoded) {}; return .init(nodeID: node, descriptorID: descriptor)
    }
    package func encodeRootFallbackDescriptor(_ row: _SCCRootFallbackDescriptorRow, key: [UInt8]) throws -> _SCCVEncoded {
        try owner.call(); try owner.event(.row)
        if case .notApplicable = row.allowsNull { throw owner.fail(.artifactEncodingInvalid) }
        guard key.count == 8 else { throw owner.fail(.artifactEncodingInvalid) }
        try owner.work(8); guard key == owner.physical.u64(row.descriptorID) else { throw owner.fail(.artifactEncodingInvalid) }
        let scratch = try owner.budget.reserve(.retainedBytes, amount: value.regionBytes); defer { scratch.release() }
        try owner.work(212); let id = JSON.number(JSONNumber(integer: row.descriptorID))
        let json = try object([("allowsNull", knowledge(row.allowsNull)), ("annotationArtifacts", .array([])),
            ("authorityRevision", .string(row.authorityRevision.description)), ("description", .string("")),
            ("descriptionOrigin", rootOrigin("absent")), ("descriptorID", id), ("requiredInParent", knowledge(.notApplicable)),
            ("schemaRevision", .string(row.schemaRevision.description)), ("title", .string("")),
            ("titleOrigin", rootOrigin("displayFallback")), ("variantRevision", .string(row.variantRevision.description))])
        return try value.encode(json)
    }
    package func decodeRootFallbackDescriptor(_ bytes: [UInt8], key: [UInt8]) throws -> _SCCRootFallbackDescriptorRow {
        try owner.call(); try owner.event(.row)
        guard key.count == 8 else { throw owner.fail(.artifactEncodingInvalid) }
        try owner.work(8); let keyID = key.reduce(UInt64(0)) { ($0 << 8) | UInt64($1) }
        let decoded = try value.decode(bytes), o = try fields(decoded.value, ["allowsNull", "annotationArtifacts", "authorityRevision",
            "description", "descriptionOrigin", "descriptorID", "requiredInParent", "schemaRevision", "title", "titleOrigin", "variantRevision"])
        guard case .array(let annotations) = o[1].value else { throw owner.fail(.artifactEncodingInvalid) }
        guard annotations.isEmpty, try compare(string(o[3].value), ""), try compare(string(o[8].value), "") else { throw owner.fail(.unsupportedRequiredProfile) }
        try checkRootOrigin(o[4].value, kind: "absent"); try checkRootOrigin(o[9].value, kind: "displayFallback")
        guard case .notApplicable = try parseKnowledge(o[6].value), case .number(let number) = o[5].value else { throw owner.fail(.artifactEncodingInvalid) }
        let descriptor = try value.json(.ordinalInteger) { try number.integer(as: UInt64.self, limits: $0) }
        guard descriptor == keyID else { throw owner.fail(.artifactEncodingInvalid) }
        let region = try _ContentResidentRegion.admit(bytes: 1024, lifetime: .init(onRelease: {}), budget: owner.budget)
        let allowsNull = try parseKnowledge(o[0].value)
        if case .notApplicable = allowsNull { throw owner.fail(.artifactEncodingInvalid) }
        let result = try _SCCRootFallbackDescriptorRow(descriptorID: descriptor, schemaRevision: revision(o[7].value),
            authorityRevision: revision(o[2].value), variantRevision: revision(o[10].value), allowsNull: allowsNull,
            decoded: decoded, region: region)
        try owner.event(.result); return result
    }
    package func encodeSchema(_ row: _SCCSchemaResourceRow, key: [UInt8]) throws -> _SCCVEncoded {
        try owner.call(); try owner.event(.row); try uriKey(row.uri, key: key); try text(row.dialect, limit: 1024)
        let scratch = try owner.budget.reserve(.retainedBytes, amount: value.regionBytes); defer { scratch.release() }
        try owner.work(192) // Three fixed-width revision renderings.
        let json = try object([("dialect", .string(row.dialect)), ("formatPolicyRevision", .string(row.formatPolicyRevision.description)),
            ("registryRevision", .string(row.registryRevision.description)), ("resourceURI", .string(row.uri)),
            ("schemaDocument", .string(row.schemaDocument.description))])
        return try value.encode(json)
    }
    package func decodeSchema(_ bytes: [UInt8], key: [UInt8]) throws -> _SCCSchemaResourceObservation {
        try owner.call(); try owner.event(.row)
        let decoded = try value.decode(bytes), o = try fields(decoded.value, ["dialect", "formatPolicyRevision", "registryRevision", "resourceURI", "schemaDocument"])
        let dialect = try string(o[0].value), uri = try string(o[3].value)
        try text(dialect, limit: 1024); try uriKey(uri, key: key)
        // Revision-byte arrays and the escaped row own a distinct conservative
        // live region in addition to the retained decoded JSON graph.
        let region = try _ContentResidentRegion.admit(bytes: 1024, lifetime: .init(onRelease: {}), budget: owner.budget)
        let row = try _SCCSchemaResourceRow(uri: uri, dialect: dialect, schemaDocument: revision(o[4].value),
            registryRevision: revision(o[2].value), formatPolicyRevision: revision(o[1].value), decoded: decoded, rowRegion: region)
        try owner.event(.result); return .init(row: row, decoded: decoded)
    }
    private func annotatedOrigin(_ keyword: String, uri: String?, schema: ContentRevisionID) throws -> JSON {
        if let uri { try text(uri,limit:4096) }
        try owner.work(64)
        let path = try object([("key",.string(keyword)),("tag",.string("property"))])
        let location = try object([("absoluteURI",uri.map(JSON.string) ?? .null), ("instancePath",.array([])),
            ("keywordPath",.array([path])), ("schemaRevision",.string(schema.description))])
        return try object([("contributors",.array([location])),("fallbackKey",.null),
            ("kind",.string("schemaAnnotations")),("overrideRevision",.null)])
    }
    private func parseRootOrigin(_ json: JSON, keyword: String, schema: ContentRevisionID, value textValue: String,
                                 fallback: String) throws -> _SCCRootTextOrigin {
        let o = try fields(json,["contributors","fallbackKey","kind","overrideRevision"])
        guard case .array(let contributors) = o[0].value, o[1].value == .null, o[3].value == .null else {
            throw owner.fail(.artifactEncodingInvalid)
        }
        let kind = try string(o[2].value)
        if try compare(kind,fallback) {
            guard contributors.isEmpty, try compare(textValue,"") else { throw owner.fail(.artifactEncodingInvalid) }
            return try compare(fallback,"absent") ? .absent : .fallback
        }
        guard try compare(kind,"schemaAnnotations") else { throw owner.fail(.unsupportedRequiredProfile) }
        guard contributors.count == 1 else { throw owner.fail(.unsupportedRequiredProfile) }
        let location = try fields(contributors[0],["absoluteURI","instancePath","keywordPath","schemaRevision"])
        guard case .array(let instance) = location[1].value, instance.isEmpty,
              case .array(let path) = location[2].value, path.count == 1 else { throw owner.fail(.unsupportedRequiredProfile) }
        let segment = try fields(path[0],["key","tag"])
        guard try compare(string(segment[0].value),keyword), try compare(string(segment[1].value),"property"),
              try revision(location[3].value) == schema else { throw owner.fail(.artifactEncodingInvalid) }
        let uri: String?
        if case .null = location[0].value { uri = nil }
        else { uri = try string(location[0].value); try text(uri!,limit:4096) }
        return .annotation(absoluteURI:uri)
    }
    /// `facts` may come from the real Schema evidence owner, but this gateway
    /// only encodes wire data. Caller-supplied authority/ID are not acceptance.
    package func encodeRootAnnotatedDescriptor(facts: _ContentSchemaRootDescriptor, schema: ContentSchemaIdentity,
            authority: ContentRevisionID, variant: ContentRevisionID, descriptorID: UInt64, key: [UInt8]) throws -> _SCCVEncoded {
        try owner.call(); try owner.event(.row)
        guard key.count == 8 else { throw owner.fail(.artifactEncodingInvalid) }
        try owner.work(8); guard key == owner.physical.u64(descriptorID) else { throw owner.fail(.artifactEncodingInvalid) }
        guard facts.annotations.count <= 2 else { throw owner.fail(.unsupportedRequiredProfile) }
        if case .notApplicable = facts.allowsNull { throw owner.fail(.artifactEncodingInvalid) }
        let scratch = try owner.budget.reserve(.retainedBytes,amount:value.regionBytes); defer { scratch.release() }
        try text(facts.title,limit:65536,nonempty:false); try text(facts.description,limit:65536,nonempty:false)
        var titleURI: String??, descriptionURI: String??
        for annotation in facts.annotations {
            guard case .string(let actual) = annotation.value else { throw owner.fail(.unsupportedRequiredProfile) }
            if try compare(annotation.keyword.string,"title") {
                guard titleURI == nil, facts.titleExplicit, try compare(actual,facts.title) else { throw owner.fail(.evidenceMismatch) }
                titleURI = .some(annotation.absoluteURI)
            } else if try compare(annotation.keyword.string,"description") {
                guard descriptionURI == nil, facts.descriptionExplicit, try compare(actual,facts.description) else { throw owner.fail(.evidenceMismatch) }
                descriptionURI = .some(annotation.absoluteURI)
            } else { throw owner.fail(.unsupportedRequiredProfile) }
        }
        guard (titleURI != nil) == facts.titleExplicit, (descriptionURI != nil) == facts.descriptionExplicit else { throw owner.fail(.evidenceMismatch) }
        if !facts.titleExplicit { guard try compare(facts.title,"") else { throw owner.fail(.evidenceMismatch) } }
        if !facts.descriptionExplicit { guard try compare(facts.description,"") else { throw owner.fail(.evidenceMismatch) } }
        let titleOrigin = try titleURI.map { try annotatedOrigin("title",uri:$0,schema:schema.documentRevision) } ?? rootOrigin("displayFallback")
        let descriptionOrigin = try descriptionURI.map { try annotatedOrigin("description",uri:$0,schema:schema.documentRevision) } ?? rootOrigin("absent")
        try owner.work(212); let id = JSON.number(JSONNumber(integer:descriptorID))
        let json = try object([("allowsNull",knowledge(facts.allowsNull)),("annotationArtifacts",.array([])),
            ("authorityRevision",.string(authority.description)),("description",.string(facts.description)),("descriptionOrigin",descriptionOrigin),
            ("descriptorID",id),("requiredInParent",knowledge(.notApplicable)),("schemaRevision",.string(schema.documentRevision.description)),
            ("title",.string(facts.title)),("titleOrigin",titleOrigin),("variantRevision",.string(variant.description))])
        return try value.encode(json)
    }
    package func decodeRootAnnotatedDescriptor(_ bytes: [UInt8], key: [UInt8]) throws -> _SCCRootAnnotatedDescriptorRow {
        try owner.call(); try owner.event(.row)
        guard key.count == 8 else { throw owner.fail(.artifactEncodingInvalid) }
        try owner.work(8); let keyID = key.reduce(UInt64(0)) { ($0 << 8) | UInt64($1) }
        let decoded = try value.decode(bytes), o = try fields(decoded.value,["allowsNull","annotationArtifacts","authorityRevision",
            "description","descriptionOrigin","descriptorID","requiredInParent","schemaRevision","title","titleOrigin","variantRevision"])
        guard case .array(let annotations) = o[1].value else { throw owner.fail(.artifactEncodingInvalid) }
        guard annotations.isEmpty else { throw owner.fail(.unsupportedRequiredProfile) }
        guard case .notApplicable = try parseKnowledge(o[6].value), case .number(let number) = o[5].value else { throw owner.fail(.artifactEncodingInvalid) }
        let descriptor = try value.json(.ordinalInteger) { try number.integer(as:UInt64.self,limits:$0) }
        guard descriptor == keyID else { throw owner.fail(.artifactEncodingInvalid) }
        let region = try _ContentResidentRegion.admit(bytes:4096,lifetime:.init(onRelease:{}),budget:owner.budget)
        let schema = try revision(o[7].value), authority = try revision(o[2].value), variant = try revision(o[10].value)
        let title = try string(o[8].value), description = try string(o[3].value)
        try text(title,limit:65536,nonempty:false); try text(description,limit:65536,nonempty:false)
        let titleOrigin = try parseRootOrigin(o[9].value,keyword:"title",schema:schema,value:title,fallback:"displayFallback")
        let descriptionOrigin = try parseRootOrigin(o[4].value,keyword:"description",schema:schema,value:description,fallback:"absent")
        let nullable = try parseKnowledge(o[0].value)
        if case .notApplicable = nullable { throw owner.fail(.artifactEncodingInvalid) }
        try owner.event(.result)
        return .init(id:descriptor,schema:schema,authority:authority,variant:variant,title:title,description:description,
                     titleOrigin:titleOrigin,descriptionOrigin:descriptionOrigin,allowsNull:nullable,decoded:decoded,region:region)
    }
}

/// Storage's actual canonical wire owner, without an acceptance constructor.
package struct _SCCRootDescriptorRowCodec: _ContentRootDescriptorRowCodec {
    package init() {}
    package func encode(_ request: _ContentRootDescriptorRowRequest, budget: _ContentBudgetLedger) throws -> any _ContentRootDescriptorRowObservation {
        let owner = try _SCCTOwner(budget: budget)
        let control = try _ContentResidentRegion.admit(bytes: 1024, lifetime: .init(onRelease: {}), budget: budget)
        let encoded = try _SCCSemanticRowCodec(owner: owner).encodeRootAnnotatedDescriptor(
            facts: request.facts, schema: request.schema, authority: request.authority, variant: request.variant,
            descriptorID: request.descriptorID, key: owner.physical.u64(request.descriptorID))
        try control.check(budget: budget); try budget.checkCancellation()
        return _SCCRootDescriptorWireObservation(request: request, bytes: encoded.wire, blob: encoded.blob.id,
                                                  region: control, budget: budget)
    }
}
private final class _SCCRootDescriptorWireObservation: _ContentRootDescriptorRowObservation {
    let request: _ContentRootDescriptorRowRequest
    var wire: [UInt8] { bytes.bytes }
    let rawBlob: ContentBlobID
    private let bytes: _SCCVBytes
    private let region: _ContentResidentRegion
    private let budget: _ContentBudgetLedger
    init(request: _ContentRootDescriptorRowRequest, bytes: _SCCVBytes, blob: ContentBlobID,
         region: _ContentResidentRegion, budget: _ContentBudgetLedger) {
        self.request = request; self.bytes = bytes; rawBlob = blob; self.region = region; self.budget = budget
    }
    func check(budget receiving: _ContentBudgetLedger) throws {
        guard budget === receiving else { throw receiving.observe(.evidenceMismatch, phase: .schema) }
        try region.check(budget: receiving); try receiving.checkCancellation()
    }
}
