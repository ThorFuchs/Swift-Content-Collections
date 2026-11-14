import ContentCollectionsCore
import ContentCollectionsAcquisition

/// Private, finite observation of one authorized captured memory input. The
/// actual complete coverage owns the provider, decoder and extractor results.
/// This is not a public envelope, build/plan receipt or cross-source snapshot.
package final class _ContentMemoryJSONSourceObservation: _ContentSourceSessionObservation {
    private let header: ContentSourceHeader
    private let coverage: _ContentMemoryJSONRootCoverage
    private let region: _ContentResidentRegion
    private let budget: _ContentBudgetLedger
    package let consistency: ContentSourceSpecification.ConsistencyRequirement
    package var attemptID: ContentSourceAttemptID { header.attemptID }
    package var sourceBytes: UInt64 { coverage.sourceBytes }
    package var selectedRecords: UInt64 { coverage.selectedRecords }

    private init(header: ContentSourceHeader, coverage: _ContentMemoryJSONRootCoverage,
                 region: _ContentResidentRegion, budget: _ContentBudgetLedger,
                 consistency: ContentSourceSpecification.ConsistencyRequirement) {
        self.header = header; self.coverage = coverage; self.region = region; self.budget = budget
        self.consistency = consistency
    }

    /// Only actual terminal coverage with the host-authorized finite memory
    /// policy can form this observation. A report or digest cannot mint it.
    package static func validate(coverage: _ContentMemoryJSONRootCoverage, header: ContentSourceHeader,
                                 budget: _ContentBudgetLedger) throws -> Self {
        try coverage.verify(header:header,budget:budget)
        guard coverage.hasTerminalStageEvidence, coverage.declaredConsistency == .singleCapturedInput else {
            throw budget.observe(.sourceConsistencyUnsatisfied,phase:.acquisition)
        }
        let region = try _ContentResidentRegion.admit(bytes:512,lifetime:.init(onRelease:{}),budget:budget)
        try region.check(budget:budget); try coverage.verify(header:header,budget:budget); try budget.checkCancellation()
        return .init(header:header,coverage:coverage,region:region,budget:budget,consistency:.singleCapturedInput)
    }

    package func verify(header actual: ContentSourceHeader, budget receiving: _ContentBudgetLedger) throws {
        guard receiving === budget, actual.attemptID == header.attemptID else {
            throw receiving.observe(.evidenceMismatch,phase:.acquisition)
        }
        try region.check(budget:receiving); try coverage.verify(header:actual,budget:receiving)
        guard coverage.hasTerminalStageEvidence, coverage.declaredConsistency == consistency else {
            throw receiving.observe(.sourceConsistencyUnsatisfied,phase:.acquisition)
        }
        try receiving.checkCancellation()
    }
}
