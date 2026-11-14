import ContentCollectionsCore

/// Provisional identities for a source opening. A header is not authorization,
/// source completion, a final digest, a consistency certificate or a seal.
/// Values copied out as raw host strings or byte arrays are host-owned exports.
public struct ContentSourceHeader: Sendable {
    private let name: _ContentAdmittedSourceName
    private let selection: _ContentAdmittedSourceRegistration
    private let region: _ContentResidentRegion
    public let attemptID: ContentSourceAttemptID

    /// The exact logical name and selected host registration retain their real
    /// admitted regions when copied independently of the header.
    public var sourceID: ContentSourceID { name.retainedID }
    public var registration: ContentSourceRegistry.Registration { selection.retainedRegistration }

    private init(name: _ContentAdmittedSourceName, attemptID: ContentSourceAttemptID,
                 selection: _ContentAdmittedSourceRegistration, region: _ContentResidentRegion) {
        self.name = name; self.attemptID = attemptID; self.selection = selection; self.region = region
    }

    package static func registeredMemory(attempt: _ContentMemorySourceAttempt,
                                         selection: _ContentAdmittedSourceRegistration,
                                         budget: _ContentBudgetLedger) throws -> Self {
        try attempt.check(selection:selection,budget:budget)
        let region = try _ContentResidentRegion.admit(bytes:512,lifetime:.init(onRelease:{}),budget:budget)
        try region.check(budget:budget); try budget.checkCancellation()
        return .init(name:attempt.admittedName,attemptID:attempt.attemptID,selection:selection,region:region)
    }
}
