import ContentCollectionsCore

/// A host-supplied logical source name. This value is configuration only: it
/// neither authorizes acquisition nor proves a source observation. Admission
/// into an operation validates its finite bound under the actual ledger.
public struct ContentSourceID: Sendable, Hashable {
    public let exact: String
    private let retainedRegion: _ContentResidentRegion?
    public init(exact: String) { self.exact = exact; retainedRegion = nil }
    private init(exact: String, retainedRegion: _ContentResidentRegion) {
        self.exact = exact; self.retainedRegion = retainedRegion
    }
    package func retaining(_ region: _ContentResidentRegion) -> Self {
        .init(exact:exact,retainedRegion:region)
    }
    public static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.exact.utf8.elementsEqual(rhs.exact.utf8)
    }
    public func hash(into hasher: inout Hasher) {
        for byte in exact.utf8 { hasher.combine(byte) }
        hasher.combine(exact.utf8.count)
    }
}

/// A bounded name observation owned by one concrete operation. It does not
/// issue a source attempt, host grant, source receipt or generation authority.
package final class _ContentAdmittedSourceName: Sendable {
    package let id: ContentSourceID
    private let region: _ContentResidentRegion
    private let budget: _ContentBudgetLedger
    private init(id: ContentSourceID, region: _ContentResidentRegion, budget: _ContentBudgetLedger) {
        self.id = id; self.region = region; self.budget = budget
    }
    package var retainedID: ContentSourceID { id.retaining(region) }
    package static func admit(_ id: ContentSourceID, budget: _ContentBudgetLedger) throws -> Self {
        do {
            try budget.checkCancellation(); try budget.charge(.operations, amount: 1)
            let cap = budget.snapshot().caps[.logicalIdentifierUTF8Bytes]!
            var count: UInt64 = 0
            for _ in id.exact.utf8 {
                try budget.checkCancellation(); try budget.charge(.workUnits, amount: 1)
                let (next,overflow) = count.addingReportingOverflow(1)
                guard !overflow else { throw budget.observe(.counterOverflow,phase:.admission) }
                count = next
                guard count <= cap else {
                    throw budget.observe(.limitExceeded,phase:.admission,
                        resource:.init(metric:.logicalIdentifierUTF8Bytes,limit:cap,attempted:count,overflow:false))
                }
            }
            guard count > 0 else { throw budget.observe(.invalidProfileConfiguration,phase:.admission) }
            let (textBytes,overflow) = count.multipliedReportingOverflow(by:4)
            let (bytes,moreOverflow) = textBytes.addingReportingOverflow(512)
            guard !overflow && !moreOverflow else { throw budget.observe(.counterOverflow,phase:.admission) }
            let region = try _ContentResidentRegion.admit(bytes:bytes,lifetime:.init(onRelease:{}),budget:budget)
            try region.check(budget:budget); try budget.checkCancellation()
            return .init(id:id,region:region,budget:budget)
        } catch {
            if let failure = error as? ContentFailure { throw budget.forward(failure) }
            if let failure = error as? ContentBudgetFailure { throw budget.forward(failure.failure) }
            if error is CancellationError { throw budget.observe(.cancelled,phase:.admission) }
            throw budget.observe(.upstreamFailure,phase:.admission)
        }
    }
    package func matches(_ other: ContentSourceID, budget receiving: _ContentBudgetLedger) throws -> Bool {
        guard receiving === budget else { throw receiving.observe(.evidenceMismatch,phase:.admission) }
        try region.check(budget:receiving)
        var lhs = id.exact.utf8.makeIterator(), rhs = other.exact.utf8.makeIterator()
        while true {
            try receiving.checkCancellation(); try receiving.charge(.workUnits,amount:1)
            let a = lhs.next(), b = rhs.next()
            if a != b { return false }; if a == nil { return true }
        }
    }
}
