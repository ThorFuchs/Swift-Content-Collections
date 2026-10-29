import Testing
import JSON
import JSONSchema
@testable import ContentCollectionsCore
@testable import ContentCollectionsSchema

private func schemaBudget(_ caps:[ContentBudgetMetric:UInt64] = [:]) throws -> _ContentBudgetLedger {
    var values = ContentOperationalPolicy.defaults(for:.admit).caps
    for (k,v) in caps { values[k] = v }
    return .init(policy:try .init(caps:values,deadlineMilliseconds:300000,cancellationQuantum:1),phase:.schema)
}
private func expectSchemaFailure(_ code:ContentFailureCode,_ body:() throws -> Void) {
    do { try body(); Issue.record("expected typed refusal") }
    catch let f as ContentFailure { #expect(f.code == code) }
    catch { Issue.record("unexpected failure type") }
}
@Suite struct AuthoredRootSchemaContracts {
    @Test func SCH_001_actualPublicBooleanCompileAndRootEvaluation() throws {
        let compiled = try ContentSchemaCompiler().compile(.init(authored:.boolean(true)))
        let result = try compiled.evaluate(.null)
        #expect(result.isValid && result.diagnosticsComplete)
        #expect(result.failure == nil && result.rootTitle == "" && result.rootDescription == "")
        #expect(compiled.snapshot().pending[.workUnits,default:0] == 0)
    }
    @Test func SCH_002_falseVerdictSettlesActualBeforeTerminalRejection() throws {
        let b = try schemaBudget(), c = try ContentSchemaCompiler().compile(.init(authored:.boolean(false)),budget:b)
        let before = b.snapshot().spent[.workUnits,default:0]
        let result = try c.evaluate(.null)
        #expect(!result.isValid && result.diagnosticsComplete)
        #expect(result.failure?.code == .schemaValidationRejected)
        #expect(result.rootTitle == nil && result.descriptorFacts == nil)
        #expect(b.snapshot().spent[.workUnits,default:0]-before == result.statistics[.workUnits])
        #expect(b.snapshot().pending[.workUnits,default:0] == 0)
        #expect(result.statistics[.workUnits] < result.nativeLimits[.workUnits])
        expectSchemaFailure(.schemaValidationRejected) { _ = try c.evaluate(.null) }
    }
    @Test func SCH_003_exactIntegerAndCompleteActualAnnotations() throws {
        let schema = try JSON.parse(#"{"type":"integer","title":"e\u0301","description":"","default":2}"#)
        let c = try ContentSchemaCompiler().compile(.init(authored:schema))
        let value = try JSON.number(parsing:"9007199254740993.000")
        let result = try c.evaluate(value)
        #expect(result.isValid && result.rootDescription == "")
        #expect(Array(result.rootTitle!.utf8) == [101,204,129])
        if case .number(let number) = value { #expect(number.originalLexeme == "9007199254740993.000") }
        else { Issue.record("exact number carrier changed") }
    }
    @Test func SCH_004_constantDataIsNotRecursivelyTreatedAsSchema() throws {
        let value = try JSON.parse(#"{"x-content":{"$ref":"https://invalid.example/secret"}}"#)
        let schema = try JSON.parse(#"{"const":{"x-content":{"$ref":"https://invalid.example/secret"}},"default":{"x-content":true}}"#)
        let result = try ContentSchemaCompiler().compile(.init(authored:schema)).evaluate(value)
        #expect(result.isValid)
        expectSchemaFailure(.unsupportedRequiredProfile) { _ = try ContentSchemaCompiler().compile(.init(authored:JSON.parse(#"{"x-content":true}"#))) }
    }
    @Test func SCH_005_subschemaProfilesAndExternalReferencesStayGated() throws {
        expectSchemaFailure(.unsupportedRequiredProfile) { _ = try ContentSchemaCompiler().compile(.init(authored:JSON.parse(#"{"properties":{"x":{"type":"string"}}}"#))) }
        expectSchemaFailure(.invalidProfileConfiguration) { _ = try ContentSchemaCompiler().compile(.init(authored:JSON.parse(#"{"$ref":"https://invalid.example/not-fetched"}"#))) }
    }
    @Test func SCH_006_actualOptionsHonorAncestorWorkRetentionAndQuantum() throws {
        let b = try schemaBudget([.workUnits:4000000,.retainedBytes:100663296])
        let c = try ContentSchemaCompiler().compile(.init(authored:.boolean(true)),budget:b)
        #expect(c.nativeLimits[.workUnits] < 64000000 && c.nativeLimits[.cancellationQuantum] == 1)
        #expect(c.compileStatistics.domain == .schemaCompilation)
        let r = try c.evaluate(.null)
        #expect(r.nativeLimits[.cancellationQuantum] == 1 && r.statistics.domain == .schemaEvaluation)
        #expect(b.snapshot().live[.retainedBytes,default:0] > 0)
    }
    @Test func SCH_007_reportChallengesConsumeEscrowAndCannotIssueProduct() throws {
        for challenge:_ContentSchemaReportChallenge in [.wrongDomain,.wrongVersion,.foreignInvocation,.overReport,.duplicate] {
            let b = try schemaBudget()
            expectSchemaFailure(.accountingFailure) { _ = try ContentSchemaCompiler().compile(.init(authored:.boolean(true)),budget:b,challenge:challenge) }
            #expect(b.snapshot().pending[.workUnits,default:0] == 0)
            #expect(b.snapshot().live[.retainedBytes,default:0] == 0)
            #expect(b.snapshot().primary?.code == .accountingFailure)
            if challenge != .duplicate { #expect(b.snapshot().spent[.workUnits,default:0] >= 64000000) }
        }
    }
    @Test func SCH_008_nativeFailureFullDebitNoInferenceOrRetry() throws {
        let b = try schemaBudget()
        expectSchemaFailure(.invalidProfileConfiguration) { _ = try ContentSchemaCompiler().compile(.init(authored:.null),budget:b) }
        #expect(b.snapshot().spent[.workUnits,default:0] >= 64000000)
        #expect(b.snapshot().pending[.workUnits,default:0] == 0 && b.snapshot().live[.retainedBytes,default:0] == 0)
        expectSchemaFailure(.invalidProfileConfiguration) { _ = try ContentSchemaCompiler().compile(.init(authored:.boolean(true)),budget:b) }
    }
    @Test func SCH_009_zeroOperationAndPriorCancellationDoNotIssue() throws {
        let zero = try schemaBudget([.operations:0])
        expectSchemaFailure(.limitExceeded) { _ = try ContentSchemaCompiler().compile(.init(authored:.boolean(true)),budget:zero) }
        #expect(zero.snapshot().live[.retainedBytes,default:0] == 0)
        let cancelled = try schemaBudget(); cancelled.observe(.cancelled,phase:.schema,signal:.sigterm)
        expectSchemaFailure(.cancelled) { _ = try ContentSchemaCompiler().compile(.init(authored:.boolean(true)),budget:cancelled) }
        #expect(cancelled.snapshot().primary?.signal == .sigterm)
    }
    @Test func SCH_010_outputAliasesRetainActualRegionsAfterClose() throws {
        let b = try schemaBudget()
        var compiled:ContentCompiledSchema? = try ContentSchemaCompiler().compile(.init(authored:.boolean(true)),budget:b)
        var result:ContentSchemaEvaluation? = try compiled?.evaluate(.null)
        let live = b.snapshot().live[.retainedBytes,default:0]
        compiled?.close(); b.close(); compiled = nil
        #expect(result?.isValid == true)
        #expect(b.snapshot().live[.retainedBytes,default:0] > 0 && b.snapshot().live[.retainedBytes,default:0] < live)
        withExtendedLifetime(result) {}; result = nil
        #expect(b.snapshot().live[.retainedBytes,default:0] == 0)
    }
    @Test func SCH_011_realAncestorDepthAndKeyWidthsReachNativeOptions() throws {
        let b = try schemaBudget([.valueDepth:32,.persistedJSONKeyBytes:256])
        let c = try ContentSchemaCompiler().compile(.init(authored:.boolean(true)),budget:b)
        #expect(c.nativeLimits[.maxDepth] == 32 && c.nativeLimits[.keyBytes] == 256)
        let result = try c.evaluate(.null)
        #expect(result.nativeLimits[.maxDepth] == 32 && result.nativeLimits[.keyBytes] == 256)
    }
}
