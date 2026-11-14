import ContentCollectionsCore
import JSON
import _ContentDigestSupport

package enum _SCCSchemaCanonicalEvent: Equatable {
    case entry(_ContentSchemaCanonicalKind), hashAdmitted, hashBytes, hashResult, result
}

/// Canonical hash observations only. No artifact, schema verdict or descriptor
/// completion constructor is exposed by this codec.
package final class _SCCSchemaCanonicalObservation: _ContentSchemaCanonicalObservation {
    package let request: _ContentSchemaCanonicalRequest
    package let revision: ContentRevisionID
    package let rawBlob: ContentBlobID
    package var wire: [UInt8] { bytes.bytes }
    private let bytes: _SCCVBytes
    private let control: _ContentResidentRegion
    private let receivingBudget: _ContentBudgetLedger
    fileprivate init(request: _ContentSchemaCanonicalRequest, revision: ContentRevisionID,
                     blob: ContentBlobID, bytes: _SCCVBytes, control: _ContentResidentRegion,
                     budget: _ContentBudgetLedger) {
        self.request = request; self.revision = revision; rawBlob = blob
        self.bytes = bytes; self.control = control; receivingBudget = budget
    }
    package func check(budget: _ContentBudgetLedger) throws {
        guard receivingBudget === budget else { throw budget.observe(.evidenceMismatch, phase: .schema) }
        try control.check(budget: budget); try budget.checkCancellation()
    }
}

/// A stateless trusted package adapter. Each invocation joins the exact supplied
/// ledger. SCCV/JSON construction and Crypto remain in their existing owners.
package struct _SCCSchemaCanonicalCodec: _ContentSchemaCanonicalCodec {
    private let compositionAccounting: _SCCVCompositionAccounting
    private let legacyVerificationOnly: Bool
    private static var selectedAccounting: _SCCVCompositionAccounting {
        _ContentJSONEngineProfile.selected == .json19 ? .json19Candidate : .inherited
    }
    #if DEBUG
    package let _probe: (@Sendable (_SCCSchemaCanonicalEvent, _ContentBudgetLedger) throws -> Void)?
    package let _nativeProbe: (@Sendable (_SCCVEvent, _ContentBudgetLedger) -> Void)?
    package init(compositionAccounting: _SCCVCompositionAccounting? = nil,
                 _probe: (@Sendable (_SCCSchemaCanonicalEvent, _ContentBudgetLedger) throws -> Void)? = nil,
                 _nativeProbe: (@Sendable (_SCCVEvent, _ContentBudgetLedger) -> Void)? = nil) {
        self.compositionAccounting = compositionAccounting ?? Self.selectedAccounting
        self.legacyVerificationOnly = false; self._probe = _probe; self._nativeProbe = _nativeProbe
    }
    #else
    package init(compositionAccounting: _SCCVCompositionAccounting? = nil) {
        self.compositionAccounting = compositionAccounting ?? Self.selectedAccounting
        self.legacyVerificationOnly = false
    }
    #endif
    /// Only the verifier in this file can request the historical projection.
    fileprivate init(legacyVerification: Void) {
        self.compositionAccounting = Self.selectedAccounting
        self.legacyVerificationOnly = true
        #if DEBUG
        self._probe = nil; self._nativeProbe = nil
        #endif
    }
    package func encode(_ request: _ContentSchemaCanonicalRequest,
                        budget: _ContentBudgetLedger) throws -> any _ContentSchemaCanonicalObservation {
        // An issuing route must use the selected engine's accounting profile.
        // Historical projection is available only to this file's verifier.
        try budget.checkCancellation()
        if case .profile = request.input {
            guard legacyVerificationOnly || compositionAccounting == Self.selectedAccounting else {
                throw budget.observe(.unsupportedRequiredProfile, phase: .schema)
            }
        } else if legacyVerificationOnly {
            throw budget.observe(.unsupportedRequiredProfile, phase: .schema)
        }
        var limits = _SCCVLimits()
        limits.wireBytes = 65536; limits.nodes = 1024; limits.items = 1024
        limits.stringBytes = 65536; limits.keyBytes = 1024; limits.textBytes = 65536
        let value = try _SCCVCodec(budget: budget, limits: limits, compositionAccounting: compositionAccounting,
                                   localCapProjection: .schemaIdentity)
        #if DEBUG
        value._probe = { e in _nativeProbe?(e, budget) }
        #endif
        let owner = SchemaCanonicalOwner(value: value, engine: legacyVerificationOnly ? .legacy : .selected)
        func event(_ e: _SCCSchemaCanonicalEvent) throws {
            try budget.checkCancellation()
            #if DEBUG
            try _probe?(e, budget)
            #endif
            try budget.checkCancellation()
        }
        do {
            try budget.charge(.operations, amount: 1)
            try event(.entry(request.input.kind))
            // Own the complete projected metadata/input overlap before sorting,
            // constructing numbers/objects or invoking the canonical encoder.
            let scratch = try budget.reserve(.retainedBytes, amount: value.regionBytes)
            defer { scratch.release() }
            let control = try _ContentResidentRegion.admit(bytes: 2048, lifetime: .init(onRelease: {}), budget: budget)
            let projected = try owner.project(request.input)
            let encoded = try value.encode(projected)
            // Internal canonical control data is not public delivery/export.
            try budget.charge(.controlBytes, amount: UInt64(encoded.wire.bytes.count))
            let count = UInt64(encoded.wire.bytes.count), label = request.input.kind.domain
            let labelBytes = UInt64(label.utf8.count), quantum = value.quantum
            let frame = try value.adding(count, value.adding(30, labelBytes))
            func chunks(_ n: UInt64) -> UInt64 { n / quantum + (n % quantum == 0 ? 0 : 1) }
            let updates = try value.adding(chunks(count), value.adding(chunks(6), value.adding(3 * chunks(8), chunks(labelBytes))))
            let (scaled, overflow) = updates.multipliedReportingOverflow(by: 128)
            guard !overflow else { throw value.fail(.counterOverflow) }
            let cost = try value.adding(256, scaled)
            try budget.charge(.operations, amount: 1)
            let call = try budget.admitUnreportedCall(work: cost, numeric: nil, live: 5152,
                                                     minimumWork: cost, minimumLive: 5152)
            var hash: SCCDigest?
            defer { hash = nil; call.allowance.consumeRemaining(); call.retention.release() }
            try event(.hashAdmitted)
            hash = try SCCDigest(label: label, partCount: 1,
                                 limits: .init(frameBytes: frame, parts: 1, labelBytes: labelBytes, chunkBytes: quantum)) { [encodedWire = encoded.wire] boundary in
                withExtendedLifetime(encodedWire) {}
                if case .bytes(let n) = boundary { try value.work(n); try event(.hashBytes) }
                else if case .result = boundary { try event(.hashResult) }
                else { try budget.checkCancellation() }
            }
            try hash!.beginPart(byteCount: count)
            let chunk = Int(quantum)
            for start in stride(from: 0, to: encoded.wire.bytes.count, by: chunk) {
                try hash!.update(encoded.wire.bytes[start..<min(start + chunk, encoded.wire.bytes.count)])
            }
            try hash!.endPart()
            let revision = try ContentRevisionID(verifiedBytes: hash!.finalize())
            try event(.result)
            return _SCCSchemaCanonicalObservation(request: request, revision: revision, blob: encoded.blob.id,
                                                  bytes: encoded.wire, control: control, budget: budget)
        } catch { throw value.map(error) }
    }
}

/// Checks the exact historical authored-root profile frame against its
/// independently supplied identity. This is byte/profile verification only:
/// it neither invokes the historical JSONSchema engine nor issues schema,
/// descriptor, source or generation authority.
package enum _SCCSchemaLegacyProfileVerifier {
    package static func verify(frame: [UInt8], revision: ContentRevisionID, blob: ContentBlobID,
                               profile: _ContentSchemaCallProfile, budget: _ContentBudgetLedger) throws {
        try budget.checkCancellation()
        guard frame.count <= 65536 else { throw budget.observe(.limitExceeded, phase: .verification) }
        let request = _ContentSchemaCanonicalRequest(.profile(profile))
        let expected = try _SCCSchemaCanonicalCodec(legacyVerification: ()).encode(request, budget: budget)
        try expected.check(budget: budget)
        guard expected.revision == revision, expected.rawBlob == blob, expected.wire.count == frame.count else {
            throw budget.observe(.evidenceMismatch, phase: .verification)
        }
        let bytes = expected.wire
        for i in bytes.indices {
            try budget.checkCancellation(); try budget.charge(.workUnits, amount: 1)
            guard bytes[i] == frame[i] else { throw budget.observe(.evidenceMismatch, phase: .verification) }
        }
        try budget.checkCancellation()
    }
}

private struct SchemaCanonicalOwner {
    let value: _SCCVCodec
    let engine: _ContentJSONEngineProfile
    func compare(_ a: String, _ b: String) throws -> Int {
        var x = a.utf8.makeIterator(), y = b.utf8.makeIterator()
        while true {
            try value.work(); let l = x.next(), r = y.next()
            if l == nil { return r == nil ? 0 : -1 }; if r == nil { return 1 }
            if l != r { return l! < r! ? -1 : 1 }
        }
    }
    func number(_ n: UInt64) throws -> JSON {
        let scratch = try value.budget.reserve(.retainedBytes, amount: 4096); defer { scratch.release() }
        // The public integer constructor is bounded here to UInt64/20 digits.
        try value.work(20); let result = JSON.number(JSONNumber(integer: n))
        try value.budget.checkCancellation(); return result
    }
    func object(_ input: [(String, JSON)]) throws -> JSON {
        var fields = input
        try fields.sort { try compare($0.0, $1.0) < 0 }
        for i in fields.indices.dropFirst() {
            guard try compare(fields[i - 1].0, fields[i].0) < 0 else { throw value.fail(.artifactEncodingInvalid) }
        }
        return .object(try value.json(.objectBuild) { options in
            try JSONObject.build(limits: options) { builder in
                for (name, field) in fields { try value.work(); try builder.append(name, value: field) }
            }
        })
    }
    func limits(_ limits: JSONLimits) throws -> JSON {
        var fields: [(String, JSON)] = []; fields.reserveCapacity(JSONResourceMetric.allCases.count)
        for metric in JSONResourceMetric.allCases { try value.work(); fields.append((metric.rawValue, try number(limits[metric]))) }
        return try object(fields)
    }
    func knowledge(_ k: ContentConstraintKnowledge<Bool>) throws -> JSON {
        let tag: String, result: JSON, reason: JSON
        switch k {
        case .known(let v): tag = "known"; result = .boolean(v); reason = .null
        case .notApplicable: tag = "notApplicable"; result = .null; reason = .null
        case .undetermined(let r): tag = "undetermined"; result = .null; reason = .string(r.rawValue)
        }
        return try object([("tag", .string(tag)), ("value", result), ("reason", reason)])
    }
    func location(_ a: _ContentSchemaAnnotationLocation, schema: ContentSchemaIdentity) throws -> JSON {
        try object([("schemaRevision", .string(schema.documentRevision.description)),
                    ("instancePath", .array([])), ("keywordPath", .array([object([("tag", .string("property")), ("key", .string(a.keyword.string))])])),
                    ("absoluteURI", a.absoluteURI.map(JSON.string) ?? .null)])
    }
    func origin(_ keyword: String, explicit: Bool, fallback: String,
                facts: _ContentSchemaRootDescriptor, schema: ContentSchemaIdentity) throws -> JSON {
        var contributors: [JSON] = []; contributors.reserveCapacity(1)
        for a in facts.annotations where try compare(a.keyword.string, keyword) == 0 {
            contributors.append(try location(a, schema: schema))
        }
        guard contributors.count == (explicit ? 1 : 0) else { throw value.fail(.evidenceMismatch) }
        return try object([("kind", .string(explicit ? "schemaAnnotations" : fallback)),
                           ("contributors", .array(contributors)), ("overrideRevision", .null), ("fallbackKey", .null)])
    }
    func project(_ input: _ContentSchemaCanonicalInput) throws -> JSON {
        switch input {
        case .document(let content), .instance(let content): return content // Explicit content boundary: never recursively sort.
        case .emptyRegistry:
            return try object([("profile", .string("scc.schema-empty-registry.v1")), ("resources", .array([]))])
        case .profile(let p):
            return try object([("profile", .string(engine.wireProfile)), ("authority", .string("authored")),
                ("engine", .string("Swift-JSON/JSONSchema")), ("engineRevision", .string(engine.engineRevision)),
                ("schemaProfile", .string("scc-authored-atomic-root-v1")), ("sidecar", .string("none")), ("rootMode", .string("document")),
                ("formatAssertion", .boolean(false)), ("collectAnnotations", .boolean(true)),
                ("diagnosticPolicy", .string("complete")), ("output", .string("basic")),
                ("compilationLimits", limits(p.compilation)), ("inspectionLimits", limits(p.inspection)), ("evaluationLimits", limits(p.evaluation))])
        case .descriptor(let schema, let instance, let facts):
            guard facts.annotations.count <= 16 else { throw value.fail(.limitExceeded) }
            var annotations = facts.annotations
            try annotations.sort { try compare($0.keyword.string, $1.keyword.string) < 0 }
            var rows: [JSON] = []; rows.reserveCapacity(annotations.count)
            for (i, a) in annotations.enumerated() {
                if i > 0 { guard try compare(annotations[i - 1].keyword.string, a.keyword.string) < 0 else { throw value.fail(.evidenceMismatch) } }
                rows.append(try object([("keyword", .string(a.keyword.string)), ("location", location(a, schema: schema)), ("value", a.value)]))
            }
            let identity = try object([("documentRevision", .string(schema.documentRevision.description)),
                                       ("registryRevision", .string(schema.registryRevision.description)), ("profileRevision", .string(schema.profileRevision.description))])
            return try object([("profile", .string("scc.authored-root-descriptor-evidence.v1")), ("scope", .string("root-only")),
                ("schema", identity), ("instanceRevision", .string(instance.description)), ("sidecar", .string("none")), ("rootMode", .string("document")),
                ("title", .string(facts.title)), ("description", .string(facts.description)),
                ("titleOrigin", origin("title", explicit: facts.titleExplicit, fallback: "displayFallback", facts: facts, schema: schema)),
                ("descriptionOrigin", origin("description", explicit: facts.descriptionExplicit, fallback: "absent", facts: facts, schema: schema)),
                ("requiredInParent", knowledge(.notApplicable)), ("allowsNull", knowledge(facts.allowsNull)), ("annotations", .array(rows))])
        }
    }
}
