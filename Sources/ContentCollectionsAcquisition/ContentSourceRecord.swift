import ContentCollectionsCore

/// Package-only owner for a provisional value produced by the actual memory
/// extractor. A public record never accepts a caller's report as provenance.
package protocol _ContentMemoryRecordOwner: Sendable {
    var attemptID: ContentSourceAttemptID { get }
    var sequence: UInt64 { get }
    var locator: ContentSourceRecordLocator { get }
    func belongs(to attempt: _ContentMemorySourceAttempt) -> Bool
}

/// A provisional source record. This first profile carries one exact logical
/// JSON-document root; it is not completion evidence or a generation value.
/// Its payload owner and identity remain charged while this handle is retained.
public struct ContentSourceRecord: Sendable {
    private let name: _ContentAdmittedSourceName
    private let region: _ContentResidentRegion
    package let payloadOwner: any _ContentMemoryRecordOwner
    public let attemptID: ContentSourceAttemptID
    public let sequence: UInt64
    public let locator: ContentSourceRecordLocator
    public var sourceID: ContentSourceID { name.retainedID }

    private init(name: _ContentAdmittedSourceName, region: _ContentResidentRegion,
                 payloadOwner: any _ContentMemoryRecordOwner, attemptID: ContentSourceAttemptID,
                 sequence: UInt64, locator: ContentSourceRecordLocator) {
        self.name = name; self.region = region; self.payloadOwner = payloadOwner
        self.attemptID = attemptID; self.sequence = sequence; self.locator = locator
    }

    /// Issuance is package-only and requires the real attempt and its
    /// provisional header. The actual extractor owner stays retained.
    package static func registeredMemory(header: ContentSourceHeader, attempt: _ContentMemorySourceAttempt,
                                         owner: any _ContentMemoryRecordOwner, budget: _ContentBudgetLedger) throws -> Self {
        try attempt.check(budget:budget)
        guard header.attemptID == attempt.attemptID, owner.attemptID == attempt.attemptID,
              owner.belongs(to:attempt), owner.sequence == 0,
              owner.locator == .documentRoot, try attempt.matches(source:header.sourceID,budget:budget) else {
            throw budget.observe(.evidenceMismatch,phase:.acquisition)
        }
        let region = try _ContentResidentRegion.admit(bytes:512,lifetime:.init(onRelease:{}),budget:budget)
        try region.check(budget:budget); try budget.checkCancellation()
        return .init(name:attempt.admittedName,region:region,payloadOwner:owner,attemptID:attempt.attemptID,
                     sequence:owner.sequence,locator:owner.locator)
    }
}
