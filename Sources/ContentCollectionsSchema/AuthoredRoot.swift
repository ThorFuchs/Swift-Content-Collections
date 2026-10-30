import ContentCollectionsCore
import JSON
import JSONSchema

/// First finite authored lane. Other S05 lifecycle/semantic profiles are not
/// silently lowered to this profile. It is not a persistent plan codec.
public struct ContentSchemaPolicy: Sendable {
    public static let profile = "scc-authored-atomic-root-v1"
    public init() {}
}
/// Ordinary unadmitted authored configuration; never schema or source authority.
public struct ContentSchemaDefinition: Sendable {
    public let document: JSON
    public let policy: ContentSchemaPolicy
    public init(authored document: JSON, policy: ContentSchemaPolicy = .init()) {
        self.document = document; self.policy = policy
    }
}
public struct ContentSchemaCompiler: Sendable {
    public let operationalPolicy: ContentOperationalPolicy
    /// Each compile starts one explicit finite host-owned operation. No tenant
    /// service quota, source capability or automatic retry is implied.
    public init(operationalPolicy: ContentOperationalPolicy = .defaults(for:.admit)) {
        self.operationalPolicy = operationalPolicy
    }
    public func compile(_ definition: ContentSchemaDefinition) throws -> ContentCompiledSchema {
        try compile(definition,budget:_ContentBudgetLedger(policy:operationalPolicy,phase:.schema))
    }
    package func compile(_ definition: ContentSchemaDefinition, budget parent: _ContentBudgetLedger,
                         challenge: _ContentSchemaReportChallenge = .none) throws -> ContentCompiledSchema {
        let budget = try parent.child([:])
        do {
            let call = try budget._schemaReportedCall(role:.compilation,limits:SchemaCalls.limits(.compilation),challenge:challenge) { limits in
                try JSONSchemaCompiler(options:SchemaCalls.options(limits)).compileWithReport(definition.document,registry:.empty)
            }
            let region = try _ContentResidentRegion(lease:call.retention,lifetime:.init(onRelease:{}),budget:budget)
            // Qualified public root inspection, not a copied schema walker.
            // This closed lane accepts no subschema-bearing keywords at all.
            // const/default/examples remain arbitrary content, never recursively
            // scanned for executable x-content or other schema-looking keys.
            do {
                let view = try budget._schemaReportedCall(role:.inspection,limits:SchemaCalls.limits(.inspection)) { limits in
                    try call.result.nodeWithReport(limits:limits)
                }
                defer { view.retention.release() }
                let allowed = ["$schema","$comment","type","title","description","const","enum","default","examples","deprecated","readOnly","writeOnly"]
                for key in view.result.declaredKeywords {
                    var found = false
                    for name in allowed {
                        if try SchemaCalls.equal(key.string,name,budget:budget) { found = true; break }
                    }
                    guard found else { throw budget.observe(.unsupportedRequiredProfile,phase:.schema) }
                }
            }
            try budget.checkCancellation()
            return .init(native:call.result,definition:definition,budget:budget,region:region,compileStatistics:call.statistics,nativeLimits:call.nativeLimits)
        } catch {
            budget.close(); throw SchemaCalls.map(error,budget:budget)
        }
    }
}

/// Genuine compiled sibling snapshot in a finite operation. It supplies no
/// ContentSchemaIdentity, accepted descriptor/generation, inference/freeze pin or
/// S13 serializable plan. Those actual owning gateways are still required.
public final class ContentCompiledSchema: Sendable {
    public let profile = ContentSchemaPolicy.profile
    private let native: CompiledJSONSchema
    private let definition: ContentSchemaDefinition
    private let budget: _ContentBudgetLedger
    private let region: _ContentResidentRegion
    package let compileStatistics: JSONOperationStatistics
    package let nativeLimits: JSONLimits
    fileprivate init(native: CompiledJSONSchema, definition: ContentSchemaDefinition, budget: _ContentBudgetLedger,
                     region: _ContentResidentRegion, compileStatistics: JSONOperationStatistics,nativeLimits:JSONLimits) {
        self.native = native; self.definition = definition; self.budget = budget; self.region = region
        self.compileStatistics = compileStatistics; self.nativeLimits = nativeLimits
    }
    public func snapshot() -> ContentBudgetSnapshot { budget.snapshot() }
    public func close() { budget.close() }
    package var _canonicalDocument: JSON { definition.document }
    package var _identityBudget: _ContentBudgetLedger { budget }
    package var _requestedCallProfile: _ContentSchemaCallProfile {
        .init(compilation: SchemaCalls.limits(.compilation), inspection: SchemaCalls.limits(.inspection),
              evaluation: SchemaCalls.limits(.evaluation))
    }
    package func bindIdentity(using codec: any _ContentSchemaCanonicalCodec) throws -> _ContentBoundAuthoredSchema {
        try _ContentBoundAuthoredSchema.issue(compiled: self, codec: codec)
    }
    public func evaluate(_ instance: JSON) throws -> ContentSchemaEvaluation { try evaluate(instance,challenge:.none) }
    package func evaluate(_ instance: JSON, challenge: _ContentSchemaReportChallenge) throws -> ContentSchemaEvaluation {
        try budget.checkCancellation()
        do {
            let call = try budget._schemaReportedCall(role:.evaluation,limits:SchemaCalls.limits(.evaluation),challenge:challenge) { limits in
                try JSONSchemaValidator(options:SchemaCalls.options(limits)).validateWithReport(instance,against:native)
            }
            let output = try _ContentResidentRegion(lease:call.retention,lifetime:.init(onRelease:{}),budget:budget)
            guard call.result.diagnosticsComplete else { throw budget.observe(.unsupportedRequiredCapability,phase:.schema) }
            var title = "", description = ""
            if call.result.isValid {
                for annotation in call.result.annotations {
                    try budget.checkCancellation(); try budget.charge(.workUnits,amount:1)
                    guard annotation.instanceLocation.tokens.isEmpty else { throw budget.observe(.unsupportedRequiredProfile,phase:.schema) }
                    if try SchemaCalls.equal(annotation.keyword.string,"title",budget:budget), case .string(let text) = annotation.value { title = text }
                    if try SchemaCalls.equal(annotation.keyword.string,"description",budget:budget), case .string(let text) = annotation.value { description = text }
                }
            }
            try budget.checkCancellation()
            // A completed invalid report has already settled measured work. It
            // remains a readable failure report, never accepted descriptor data.
            let failure = call.result.isValid ? nil : budget.observe(.schemaValidationRejected,phase:.schema)
            var facts: _ContentDescriptorFacts?
            if call.result.isValid {
                var f = _ContentDescriptorFacts(); f.title = .known(title); f.description = .known(description)
                if case .null = instance { f.nullable = .known(true) }
                facts = f // Root candidates only; no identities/origins are invented.
            }
            return .init(result:call.result,failure:failure,title:title,description:description,facts:facts,region:output,statistics:call.statistics,nativeLimits:call.nativeLimits)
        } catch { throw SchemaCalls.map(error,budget:budget) }
    }
}
/// Bounded actual validation outcome, including a completed false verdict.
/// Root strings are candidates, not an accepted ContentDescriptor or safe HTML.
public final class ContentSchemaEvaluation: Sendable {
    public let isValid: Bool
    public let diagnosticsComplete: Bool
    public let failure: ContentFailure?
    public let rootTitle: String?
    public let rootDescription: String?
    private let native: JSONValidationResult
    private let region: _ContentResidentRegion
    package let descriptorFacts: _ContentDescriptorFacts?
    package let statistics: JSONOperationStatistics
    package let nativeLimits: JSONLimits
    package var _actualRootAnnotations: [JSONEvaluationAnnotation] { native.annotations }
    fileprivate init(result:JSONValidationResult,failure:ContentFailure?,title:String,description:String,
                     facts:_ContentDescriptorFacts?,region:_ContentResidentRegion,statistics:JSONOperationStatistics,nativeLimits:JSONLimits) {
        native = result; self.failure = failure; isValid = result.isValid; diagnosticsComplete = result.diagnosticsComplete
        rootTitle = result.isValid ? title : nil; rootDescription = result.isValid ? description : nil
        descriptorFacts = facts; self.region = region; self.statistics = statistics; self.nativeLimits = nativeLimits
    }
}
enum SchemaCalls {
    static func options(_ limits:JSONLimits) -> JSONSchemaOptions {
        .init(limits:limits,formatAssertion:false,output:.basic,diagnosticPolicy:.complete,collectAnnotations:true)
    }
    static func limits(_ role:_ContentSchemaReportRole) -> JSONLimits {
        var result = JSONLimits.balanced
        result[.inputBytes] = 1048576; result[.aggregateTextBytes] = 1048576
        result[.schemaBytes] = 1048576; result[.schemaNodes] = 4096
        switch role {
        case .compilation: result[.workUnits] = 64000000; result[.retainedBytes] = 67108864
        case .evaluation: result[.workUnits] = 8000000; result[.evaluationWorkUnits] = 8000000; result[.retainedBytes] = 33554432
        case .inspection: result[.workUnits] = 262144; result[.numericWorkUnits] = 4096; result[.retainedBytes] = 8388608
        }
        return result
    }
    static func equal(_ a:String,_ b:String,budget:_ContentBudgetLedger) throws -> Bool {
        var x = a.utf8.makeIterator(), y = b.utf8.makeIterator()
        while true {
            try budget.checkCancellation(); try budget.charge(.workUnits,amount:1)
            let l = x.next(), r = y.next(); if l != r { return false }; if l == nil { return true }
        }
    }
    static func map(_ error:Error,budget:_ContentBudgetLedger) -> ContentFailure {
        if let f = error as? ContentFailure { return budget.forward(f) }
        if let f = error as? ContentBudgetFailure { return budget.forward(f.failure) }
        if error is CancellationError { return budget.observe(.cancelled,phase:.schema) }
        if error is JSONSchemaCompilationFailure { return budget.observe(.invalidProfileConfiguration,phase:.schema) }
        if let f = error as? JSONSchemaEvaluationFailure {
            return budget.observe(f.category == .backend ? .upstreamFailure : .invalidProfileConfiguration,phase:.schema)
        }
        return budget.observe(.upstreamFailure,phase:.schema)
    }
}
