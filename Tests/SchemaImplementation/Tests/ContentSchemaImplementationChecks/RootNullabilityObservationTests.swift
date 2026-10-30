import Testing
import JSON
@testable import ContentCollectionsCore
@testable import ContentCollectionsSchema
@testable import ContentCollectionsStorage

private func nullabilityBudget() throws -> _ContentBudgetLedger {
    .init(policy: try .init(caps: ContentOperationalPolicy.defaults(for: .build).caps,
                           deadlineMilliseconds: 300000, cancellationQuantum: 7), phase: .schema)
}
private func nullabilityEvidence(_ schema: String, _ instance: String, _ budget: _ContentBudgetLedger) throws -> _ContentRootDescriptorEvidence {
    let compiled = try ContentSchemaCompiler().compile(.init(authored: JSON.parse(schema)), budget: budget)
    return try compiled.bindIdentity(using: _SCCSchemaCanonicalCodec()).evaluateRoot(JSON.parse(instance))
}
@Suite struct RootNullabilityObservationContracts {
    @Test func SCH_NULL_001_explicitTypeExclusionUsesCompiledSchema() throws {
        for (schema, instance) in [(#"{"type":"string"}"#, #""value""#),
                                   (#"{"type":"integer"}"#, "1"),
                                   (#"{"type":["object","array"]}"#, "[]"),
                                   (#"{"type":"number","enum":[1]}"#, "1")] {
            let b = try nullabilityBudget(), e = try nullabilityEvidence(schema, instance, b)
            #expect(e.facts.allowsNull == .undetermined(.unsupportedSummary))
            let before = e.canonicalBytes
            let observed = try e.observeRootNullability()
            #expect(observed.allowsNull == .known(false))
            #expect(e.canonicalBytes == before)
            #expect(b.snapshot().spent[.operations, default: 0] > 0)
        }
    }
    @Test func SCH_NULL_002_inclusionAndRuntimeKindDoNotProveNullAllowed() throws {
        for (schema, instance) in [("true", "1"), (#"{"enum":[1]}"#, "1"),
                                   (#"{"type":["number","null"],"const":1}"#, "1"),
                                   (#"{"type":"null"}"#, "null")] {
            let b = try nullabilityBudget(), e = try nullabilityEvidence(schema, instance, b)
            let actual = try e.observeRootNullability().allowsNull
            if instance == "null" { #expect(actual == .known(true)) }
            else { #expect(actual == .undetermined(.unsupportedSummary)) }
        }
    }
    @Test func SCH_NULL_003_invalidEvaluationCannotIssueAndFirstCausePersists() throws {
        let b = try nullabilityBudget()
        do { _ = try nullabilityEvidence(#"{"type":"string"}"#, "null", b); Issue.record("invalid instance issued evidence") }
        catch let f as ContentFailure { #expect(f.code == .schemaValidationRejected) }
        #expect(b.snapshot().primary?.code == .schemaValidationRejected)
    }
    @Test func SCH_NULL_004_retainedObservationOwnsEvaluationAfterClose() throws {
        let b = try nullabilityBudget()
        var e: _ContentRootDescriptorEvidence? = try nullabilityEvidence(#"{"type":"string"}"#, #""x""#, b)
        var observation: _ContentRootNullabilityObservation? = try e!.observeRootNullability()
        let live = b.snapshot().live[.retainedBytes, default: 0]
        b.close(); e = nil
        #expect(observation?.allowsNull == .known(false))
        #expect(b.snapshot().live[.retainedBytes, default: 0] == live)
        observation = nil
        #expect(b.snapshot().live[.retainedBytes, default: 0] == 0)
    }
    @Test func SCH_NULL_005_closedLedgerCannotIssueObservation() throws {
        let b = try nullabilityBudget(), e = try nullabilityEvidence(#"{"type":"string"}"#, #""x""#, b)
        b.close()
        do { _ = try e.observeRootNullability(); Issue.record("closed scope issued observation") }
        catch is ContentFailure { }
        catch { Issue.record("unexpected error type") }
    }
    @Test func SCH_NULL_006_cancellationPreventsIssueAndPreservesFirstCause() throws {
        let b = try nullabilityBudget(), e = try nullabilityEvidence(#"{"type":"string"}"#, #""x""#, b)
        _ = b.observe(.cancelled, phase: .schema, signal: .sigterm)
        do { _ = try e.observeRootNullability(); Issue.record("cancelled scope issued observation") }
        catch let f as ContentFailure { #expect(f.code == .cancelled) }
        catch { Issue.record("unexpected error type") }
        #expect(b.snapshot().primary?.code == .cancelled)
    }
}
