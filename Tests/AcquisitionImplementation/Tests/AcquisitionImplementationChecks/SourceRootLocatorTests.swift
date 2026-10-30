import Testing
import JSON
@testable import ContentCollectionsCore
@testable import ContentCollectionsAcquisition
@testable import ContentCollectionsFormats

private func locatorBudget() throws -> _ContentBudgetLedger {
    .init(policy:try .init(caps:ContentOperationalPolicy.defaults(for:.build).caps,deadlineMilliseconds:300000,cancellationQuantum:7),phase:.acquisition)
}
@Suite struct SourceRootLocatorContracts {
    @Test func SOURCE_LOCATOR_001_realDocumentRootIsLogical() async throws {
        let b = try locatorBudget(), attempt = try _ContentMemorySourceAttempt.open(source:.init(exact:"source"),bytes:Array("null".utf8),maxUnit:2,budget:b)
        let extractor = try _ContentMemoryJSONRootExtractor(attempt:attempt,budget:b)
        let record = try #require(try await extractor.next())
        #expect(record.locator == .documentRoot && record.locator.precision == .exactLogical)
        #expect(record.locator.coordinate == .documentRoot && record.attemptID == attempt.attemptID)
        #expect(try await extractor.next() == nil)
        let completion = try await extractor.finish(); try completion.verify(record:record,budget:b)
    }
    @Test func SOURCE_LOCATOR_002_coordinateDoesNotIdentifyAttempt() async throws {
        let b = try locatorBudget()
        func record() async throws -> _ContentMemoryJSONRootRecord {
            let attempt = try _ContentMemorySourceAttempt.open(source:.init(exact:"source"),bytes:Array("null".utf8),maxUnit:2,budget:b)
            let extractor = try _ContentMemoryJSONRootExtractor(attempt:attempt,budget:b)
            let result = try #require(try await extractor.next()); await extractor.abort(); return result
        }
        let first = try await record(), second = try await record()
        #expect(first.locator == second.locator && first.attemptID != second.attemptID)
        #expect(Set([first.locator,second.locator]).count == 1)
    }
}
