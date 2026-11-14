import Testing
import JSON
import JSONTransform

// These public upstream checks are a candidate observation, not Content S04 admission.
private func selectionPlan(_ source: String) throws -> JSONTransformProgram {
    let definition = try JSONTransformProgramDefinition.prepare(source:source,variables:["values"]).result
    return try JSONTransformProgramDefinition.decode(definition.encode().result).result.compile().result
}

@Suite struct JSONTransformCandidateContracts {
    @Test func S04_CANDIDATE_001_definitionRoundTripAndExactBytes() throws {
        let definition = try JSONTransformProgramDefinition.prepare(source:".[]",variables:["values"]).result
        let bytes = try definition.encode().result
        let decoded = try JSONTransformProgramDefinition.decode(bytes).result
        #expect(try decoded.encode().result == bytes)
        #expect(decoded.source == ".[]" && decoded.variableNames == ["values"])
        #expect(throws: (any Error).self) {
            _ = try JSONTransformProgramDefinition.decode(bytes + Array("!".utf8))
        }
    }

    @Test func S04_CANDIDATE_002_equalValuesKeepPositionsAndRepeats() throws {
        let value = try JSON.parse("{\"enabled\":true}")
        let plan = try selectionPlan(".[] | select($values[.].enabled) | (., .)")
        let result = try plan.selectIndices(in:[value,value])
        #expect(result.result == [0,0,1,1])
    }

    @Test func S04_CANDIDATE_003_completionRequiresEOFAndRejectsForeignPosition() throws {
        let plan = try selectionPlan(".[]")
        #expect(throws: JSONTransformSelectionFailure.incompleteSelection) {
            _ = try plan.withSelection(population:[.null]) { scope in _ = try scope.next() }
        }
        let first = try plan.withSelection(population:[.null]) { scope in
            let position = try #require(try scope.next())
            #expect(try scope.next() == nil)
            return position
        }
        let second = try plan.withSelection(population:[.null]) { scope in
            let position = try #require(try scope.next())
            #expect(try scope.next() == nil)
            return position
        }
        #expect(try first.completion.ordinal(of:first.result) == 0)
        #expect(throws: JSONTransformSelectionFailure.foreignPosition) {
            _ = try first.completion.ordinal(of:second.result)
        }
    }

    @Test func S04_CANDIDATE_004_invalidOrdinalFailsWithoutPartialSuccess() throws {
        let plan = try selectionPlan(".[] | . + 1")
        #expect(throws: JSONTransformSelectionFailure.invalidPosition) {
            _ = try plan.selectIndices(in:[.null])
        }
        var published = 0
        #expect(throws: JSONTransformSelectionFailure.invalidPosition) {
            _ = try plan.withSelection(population:[.null,.null]) { scope in
                do { while try scope.next() != nil { published += 1 } } catch { }
            }
        }
        #expect(published == 1)
        let fractional = try selectionPlan(".[] | . + 0.5")
        #expect(throws: JSONTransformSelectionFailure.invalidPosition) {
            _ = try fractional.selectIndices(in:[.null])
        }
    }

    @Test func S04_CANDIDATE_005_finitePopulationIsInclusive() throws {
        let plan = try selectionPlan(".[]")
        var limits = JSONTransformSelectionLimits()
        limits.maximumPopulationValues = 1
        #expect(try plan.selectIndices(in:[.null],limits:limits).result == [0])
        #expect(throws: (any Error).self) { _ = try plan.selectIndices(in:[.null,.null],limits:limits) }
        limits.maximumPopulationValues = 0
        #expect(try plan.selectIndices(in:[],limits:limits).result.isEmpty)
        #expect(throws: (any Error).self) { _ = try plan.selectIndices(in:[.null],limits:limits) }
    }

    @Test func S04_CANDIDATE_006_compositionReceiptHasBoundedRetention() throws {
        var limits = JSONLimits.balanced
        limits[.retainedBytes] = 455
        #expect(throws: (any Error).self) {
            _ = try JSON.withComposition(limits:limits) { scope in try scope.admitTrusted(.null) }
        }
        limits[.retainedBytes] = 456
        let report = try JSON.withComposition(limits:limits) { scope in try scope.admitTrusted(.null) }
        #expect(report.result == .null)
        #expect(report.statistics[.workUnits] >= 50)
    }
}
