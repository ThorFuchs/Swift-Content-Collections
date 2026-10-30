import ContentCollectionsCore
import JSON
import JSONSchema

/// A real schema content identity, not an accepted schema artifact or generation.
/// This constructor cannot be invoked with a caller's hashes or native reports.
package final class _ContentBoundAuthoredSchema: Sendable {
    package let identity: ContentSchemaIdentity
    package let rootMode: ContentRootMode = .document
    private let compiled: ContentCompiledSchema
    private let codec: any _ContentSchemaCanonicalCodec
    private let roots: [any _ContentSchemaCanonicalObservation]
    private let region: _ContentResidentRegion
    private init(compiled: ContentCompiledSchema, codec: any _ContentSchemaCanonicalCodec,
                 roots: [any _ContentSchemaCanonicalObservation], region: _ContentResidentRegion) {
        self.compiled = compiled; self.codec = codec; self.roots = roots; self.region = region
        identity = .init(documentRevision: roots[0].revision, registryRevision: roots[1].revision, profileRevision: roots[2].revision)
    }
    package static func issue(compiled: ContentCompiledSchema, codec: any _ContentSchemaCanonicalCodec) throws -> Self {
        let budget = compiled._identityBudget
        do {
            try budget.charge(.operations, amount: 1)
            let region = try _ContentResidentRegion.admit(bytes: 16384, lifetime: .init(onRelease: {}), budget: budget)
            let document = try canonical(.document(compiled._canonicalDocument), codec: codec, budget: budget)
            let registry = try canonical(.emptyRegistry, codec: codec, budget: budget)
            let profile = try canonical(.profile(compiled._requestedCallProfile), codec: codec, budget: budget)
            try region.check(budget: budget); try budget.checkCancellation()
            return .init(compiled: compiled, codec: codec, roots: [document, registry, profile], region: region)
        } catch { throw SchemaCalls.map(error, budget: budget) }
    }
    package func evaluateRoot(_ instance: JSON) throws -> _ContentRootDescriptorEvidence {
        try _ContentRootDescriptorEvidence.issue(bound: self, instance: instance)
    }
    package func close() { compiled.close() }
    fileprivate var budget: _ContentBudgetLedger { compiled._identityBudget }
    fileprivate var document: JSON { compiled._canonicalDocument }
    fileprivate func evaluate(_ instance: JSON) throws -> ContentSchemaEvaluation { try compiled.evaluate(instance) }
    fileprivate func canonical(_ input: _ContentSchemaCanonicalInput) throws -> any _ContentSchemaCanonicalObservation {
        try Self.canonical(input, codec: codec, budget: budget)
    }
    private static func canonical(_ input: _ContentSchemaCanonicalInput, codec: any _ContentSchemaCanonicalCodec,
                                  budget: _ContentBudgetLedger) throws -> any _ContentSchemaCanonicalObservation {
        let request = _ContentSchemaCanonicalRequest(input)
        let result = try codec.encode(request, budget: budget)
        // A valid digest observation from a different invocation/ledger is still
        // not the identity of this input. Package code is trusted, not sandboxed.
        guard result.request === request else { throw budget.observe(.evidenceMismatch, phase: .schema) }
        try result.check(budget: budget); try budget.checkCancellation(); return result
    }
}

/// Complete evidence for one actual root evaluation under the closed authored
/// profile. It has no descriptorID, generation address, node-semantics table or
/// semantic-plan revision and therefore cannot stand in for ContentDescriptor.
package final class _ContentRootDescriptorEvidence: Sendable {
    package var schemaIdentity: ContentSchemaIdentity { bound.identity }
    package var rootMode: ContentRootMode { bound.rootMode }
    package let facts: _ContentSchemaRootDescriptor
    package var instanceRevision: ContentRevisionID { instance.revision }
    package var instanceBlob: ContentBlobID { instance.rawBlob }
    package var variantRevision: ContentRevisionID { canonical.revision }
    package var canonicalBytes: [UInt8] { canonical.wire }
    package var effectiveLimits: JSONLimits { evaluation.nativeLimits }
    /// Separately scoped, nonpersistent constraint observation. It does not
    /// change the historical root evidence bytes or issue a descriptor.
    package func observeRootNullability() throws -> _ContentRootNullabilityObservation {
        try _ContentRootNullabilityObservation.issue(evidence: self, document: bound.document, budget: bound.budget)
    }
    private let bound: _ContentBoundAuthoredSchema
    private let evaluation: ContentSchemaEvaluation
    private let instance: any _ContentSchemaCanonicalObservation
    private let canonical: any _ContentSchemaCanonicalObservation
    private let region: _ContentResidentRegion
    private init(bound: _ContentBoundAuthoredSchema, evaluation: ContentSchemaEvaluation, facts: _ContentSchemaRootDescriptor,
                 instance: any _ContentSchemaCanonicalObservation, canonical: any _ContentSchemaCanonicalObservation,
                 region: _ContentResidentRegion) {
        self.bound = bound; self.evaluation = evaluation; self.facts = facts
        self.instance = instance; self.canonical = canonical; self.region = region
    }
    fileprivate static func issue(bound: _ContentBoundAuthoredSchema, instance: JSON) throws -> Self {
        let budget = bound.budget
        do {
            try budget.charge(.operations, amount: 1); try budget.charge(.reportItems, amount: 1)
            let region = try _ContentResidentRegion.admit(bytes: 16384, lifetime: .init(onRelease: {}), budget: budget)
            let result = try bound.evaluate(instance)
            if let failure = result.failure { throw budget.forward(failure) } // Native measured settlement already happened.
            guard result.isValid, result.diagnosticsComplete else { throw budget.observe(.evidenceMismatch, phase: .schema) }
            let facts = try derive(result._actualRootAnnotations, instance: instance, budget: budget)
            let target = try bound.canonical(.instance(instance))
            let canonical = try bound.canonical(.descriptor(schema: bound.identity, instance: target.revision, facts: facts))
            try budget.charge(.evidenceBytes, amount: UInt64(canonical.wire.count))
            try region.check(budget: budget); try budget.checkCancellation()
            return .init(bound: bound, evaluation: result, facts: facts, instance: target, canonical: canonical, region: region)
        } catch { throw SchemaCalls.map(error, budget: budget) }
    }
    private static func derive(_ actual: [JSONEvaluationAnnotation], instance: JSON,
                               budget: _ContentBudgetLedger) throws -> _ContentSchemaRootDescriptor {
        guard actual.count <= 16 else { throw budget.observe(.limitExceeded, phase: .schema) }
        var title = "", description = "", titleExplicit = false, descriptionExplicit = false
        var annotations: [_ContentSchemaAnnotationLocation] = []; annotations.reserveCapacity(actual.count)
        for a in actual {
            try budget.checkCancellation(); try budget.charge(.reportItems, amount: 1)
            guard a.instanceLocation.tokens.isEmpty, a.keywordLocation.tokens.count == 1,
                  try SchemaCalls.equal(a.keywordLocation.tokens[0].string, a.keyword.string, budget: budget) else {
                throw budget.observe(.unsupportedRequiredProfile, phase: .schema)
            }
            var supported = false
            for name in ["title", "description", "default", "examples", "deprecated", "readOnly", "writeOnly"] {
                if try SchemaCalls.equal(a.keyword.string, name, budget: budget) { supported = true; break }
            }
            guard supported else { throw budget.observe(.unsupportedRequiredProfile, phase: .schema) }
            for previous in annotations {
                guard try !SchemaCalls.equal(previous.keyword.string, a.keyword.string, budget: budget) else {
                    throw budget.observe(.evidenceMismatch, phase: .schema)
                }
            }
            if let uri = a.absoluteKeywordLocation {
                var count: UInt64 = 0
                for _ in uri.string.utf8 {
                    try budget.checkCancellation(); try budget.charge(.workUnits, amount: 1)
                    let (next, overflow) = count.addingReportingOverflow(1)
                    guard !overflow else { throw budget.observe(.counterOverflow, phase: .schema) }; count = next
                    guard count <= 4096 else { throw budget.observe(.limitExceeded, phase: .schema) }
                }
            }
            if try SchemaCalls.equal(a.keyword.string, "title", budget: budget) {
                guard case .string(let text) = a.value else { throw budget.observe(.evidenceMismatch, phase: .schema) }
                title = text; titleExplicit = true
            }
            if try SchemaCalls.equal(a.keyword.string, "description", budget: budget) {
                guard case .string(let text) = a.value else { throw budget.observe(.evidenceMismatch, phase: .schema) }
                description = text; descriptionExplicit = true
            }
            annotations.append(.init(keyword: a.keyword, absoluteURI: a.absoluteKeywordLocation?.string, value: a.value))
        }
        let allowsNull: ContentConstraintKnowledge<Bool>
        if case .null = instance { allowsNull = .known(true) } else { allowsNull = .undetermined(.unsupportedSummary) }
        return .init(title: title, description: description, titleExplicit: titleExplicit,
                     descriptionExplicit: descriptionExplicit, allowsNull: allowsNull, annotations: annotations)
    }
}

/// A proof under the already compiled, closed atomic-root profile. The retained
/// evidence owns the actual successful native evaluation and its ancestry.
package final class _ContentRootNullabilityObservation: Sendable {
    package let allowsNull: ContentConstraintKnowledge<Bool>
    private let evidence: _ContentRootDescriptorEvidence
    private let region: _ContentResidentRegion
    private init(evidence: _ContentRootDescriptorEvidence, value: ContentConstraintKnowledge<Bool>, region: _ContentResidentRegion) {
        self.evidence = evidence; allowsNull = value; self.region = region
    }
    fileprivate static func issue(evidence: _ContentRootDescriptorEvidence, document: JSON,
                                  budget: _ContentBudgetLedger) throws -> Self {
        do {
            try budget.checkCancellation(); try budget.charge(.operations, amount: 1)
            try budget.charge(.reportItems, amount: 1)
            let region = try _ContentResidentRegion.admit(bytes: 1024, lifetime: .init(onRelease: {}), budget: budget)
            var value = evidence.facts.allowsNull
            // Actual accepted null is already a proof. For a non-null instance,
            // an explicit type excluding null is sufficient even with const or
            // enum present. Inclusion of null is not sufficient: other keywords
            // can still reject it. No instance kind is used as a schema type.
            if case .undetermined = value, case .object(let object) = document {
                for member in object {
                    try budget.checkCancellation()
                    guard try SchemaCalls.equal(member.key.string, "type", budget: budget) else { continue }
                    let types: [JSON]?
                    switch member.value {
                    case .string: types = [member.value]
                    case .array(let array):
                        types = !array.isEmpty && array.count <= 7 ? Array(array) : nil
                    default: types = nil
                    }
                    guard let types else { break }
                    // Schema compilation is the authority for valid declarations;
                    // this closed calculus declines any unfamiliar shape/token.
                    var valid = true, hasNull = false
                    for item in types {
                        guard case .string(let name) = item else { valid = false; break }
                        var recognized = false
                        for candidate in ["null", "boolean", "object", "array", "number", "integer", "string"] {
                            if try SchemaCalls.equal(name, candidate, budget: budget) {
                                recognized = true
                                if candidate == "null" { hasNull = true }
                                break
                            }
                        }
                        if !recognized { valid = false; break }
                    }
                    if valid && !hasNull { value = .known(false) }
                    break
                }
            }
            try region.check(budget: budget); try budget.checkCancellation()
            return .init(evidence: evidence, value: value, region: region)
        } catch { throw SchemaCalls.map(error, budget: budget) }
    }
}

/// Retains actual Schema evidence and Storage's wire owner together. This
/// proves only their invocation binding, not authority, generation or closure.
package final class _ContentRootDescriptorWireEvidence: Sendable {
    package var wire: [UInt8] { observation.wire }
    package var rawBlob: ContentBlobID { observation.rawBlob }
    package var schemaIdentity: ContentSchemaIdentity { evidence.schemaIdentity }
    package var variantRevision: ContentRevisionID { evidence.variantRevision }
    private let evidence: _ContentRootDescriptorEvidence
    private let observation: any _ContentRootDescriptorRowObservation
    private let region: _ContentResidentRegion
    private init(evidence: _ContentRootDescriptorEvidence, observation: any _ContentRootDescriptorRowObservation,
                 region: _ContentResidentRegion) {
        self.evidence = evidence; self.observation = observation; self.region = region
    }
    fileprivate static func issue(evidence: _ContentRootDescriptorEvidence, authority: ContentRevisionID,
                                  descriptorID: UInt64, codec: any _ContentRootDescriptorRowCodec,
                                  budget: _ContentBudgetLedger) throws -> Self {
        do {
            try budget.charge(.operations, amount: 1)
            let region = try _ContentResidentRegion.admit(bytes: 1024, lifetime: .init(onRelease: {}), budget: budget)
            let request = _ContentRootDescriptorRowRequest(facts: evidence.facts, schema: evidence.schemaIdentity,
                authority: authority, variant: evidence.variantRevision, descriptorID: descriptorID)
            let observation = try codec.encode(request, budget: budget)
            guard observation.request === request else { throw budget.observe(.evidenceMismatch, phase: .schema) }
            try observation.check(budget: budget); try region.check(budget: budget); try budget.checkCancellation()
            return .init(evidence: evidence, observation: observation, region: region)
        } catch { throw SchemaCalls.map(error, budget: budget) }
    }
}

extension _ContentRootDescriptorEvidence {
    /// The authority and descriptor ID remain proposed, not owner-issued.
    package func encodeDescriptorRow(authority: ContentRevisionID, descriptorID: UInt64,
                                     using codec: any _ContentRootDescriptorRowCodec) throws -> _ContentRootDescriptorWireEvidence {
        try _ContentRootDescriptorWireEvidence.issue(evidence: self, authority: authority, descriptorID: descriptorID,
                                                     codec: codec, budget: bound.budget)
    }
}
