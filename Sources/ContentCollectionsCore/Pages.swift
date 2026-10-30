import JSON

/// Position data, never a read grant or a generation pin. Storage owns the exact
/// SCCC codec/checksum and verifies the entire frame before this constructor.
public struct ContentPageContinuation: Sendable {
    public enum Selection: Sendable, Hashable {
        case catalog, records(ContentCollectionID), view(ContentViewID)
    }
    public let bytes: [UInt8]
    public let storeID: ContentStoreID
    public let generationID: ContentGenerationID
    public let scopeID: ContentGenerationScopeID
    public let selection: Selection
    public let definitionRevision: ContentRevisionID
    public let orderRevision: ContentRevisionID
    public let readProfileRevision: ContentRevisionID
    public let nextPosition: UInt64
    private let region: _ContentResidentRegion
    package init(verifiedBytes: [UInt8], binding: _ContentPageBinding, nextPosition: UInt64, population: UInt64,
                 retention: ContentBudgetLease, budget: any ContentBudgetContext) throws {
        try budget.checkCancellation()
        guard verifiedBytes.count >= 6, verifiedBytes.count <= 65536,
              verifiedBytes.prefix(6).elementsEqual([83, 67, 67, 67, 0, 1]), nextPosition < population else {
            throw ContentFailure(code: .artifactEncodingInvalid, phase: .reading)
        }
        // The Storage owner reserves before allocating/decoding; token ownership
        // is separate from a generation/activity pin and survives scope close.
        var minimum = UInt64(verifiedBytes.count) + 512
        func addText(_ text: String) throws {
            for _ in text.utf8 {
                try budget.checkCancellation(); try budget.charge(.workUnits, amount: 1)
                let (next, overflow) = minimum.addingReportingOverflow(1)
                guard !overflow else { throw ContentFailure(code: .counterOverflow, phase: .reading) }
                minimum = next
            }
        }
        try addText(binding.scopeID.exact.string)
        switch binding.selection {
        case .catalog: break
        case .records(let id): try addText(id.exact.string)
        case .view(let id): try addText(id.exact.string)
        }
        let owned = try _ContentResidentRegion(lease: retention, lifetime: .init(onRelease: {}),
                                               minimumBytes: minimum, budget: budget)
        try budget.checkCancellation()
        bytes = verifiedBytes; storeID = binding.storeID; generationID = binding.generationID
        scopeID = binding.scopeID; selection = binding.selection; definitionRevision = binding.definitionRevision
        orderRevision = binding.orderRevision; readProfileRevision = binding.readProfileRevision; self.nextPosition = nextPosition
        region = owned
    }
    package func checkOwnership(budget: any ContentBudgetContext) throws { try region.check(budget: budget) }
}
package struct _ContentPageBinding: Sendable {
    package let storeID: ContentStoreID
    package let generationID: ContentGenerationID
    package let scopeID: ContentGenerationScopeID
    package let selection: ContentPageContinuation.Selection
    package let definitionRevision: ContentRevisionID
    package let orderRevision: ContentRevisionID
    package let readProfileRevision: ContentRevisionID
    package init(storeID: ContentStoreID, generationID: ContentGenerationID, scopeID: ContentGenerationScopeID,
                 selection: ContentPageContinuation.Selection, definitionRevision: ContentRevisionID,
                 orderRevision: ContentRevisionID, readProfileRevision: ContentRevisionID) {
        self.storeID = storeID; self.generationID = generationID; self.scopeID = scopeID; self.selection = selection
        self.definitionRevision = definitionRevision; self.orderRevision = orderRevision; self.readProfileRevision = readProfileRevision
    }
    package func check<Positions: Collection>(_ token: ContentPageContinuation?, positions: Positions, population: UInt64,
                       limit: UInt64, budget: any ContentBudgetContext) throws where Positions.Element == UInt64 {
        guard UInt64(positions.count) <= limit else { throw ContentFailure(code: .readLimitExceeded, phase: .reading) }
        var previous: UInt64?
        for position in positions {
            try budget.checkCancellation(); try budget.charge(.workUnits, amount: 1)
            guard position < population, previous.map({ position > $0 }) ?? true else {
                throw ContentFailure(code: .artifactIntegrityFailure, phase: .reading)
            }
            previous = position
        }
        if let token {
            try token.checkOwnership(budget: budget)
            guard token.storeID == storeID, token.generationID == generationID, token.scopeID == scopeID,
                  token.selection == selection, token.definitionRevision == definitionRevision,
                  token.orderRevision == orderRevision, token.readProfileRevision == readProfileRevision,
                  token.nextPosition < population, previous.map({ token.nextPosition > $0 }) ?? false else {
                throw ContentFailure(code: .artifactEncodingInvalid, phase: .reading)
            }
        }
    }
    package func retain(count: Int, lifetime: _ContentLifetime, budget: any ContentBudgetContext) throws -> _ContentResidentRegion {
        let (bytes, overflow) = UInt64(count).multipliedReportingOverflow(by: 64)
        guard !overflow else { throw ContentFailure(code: .counterOverflow, phase: .reading) }
        return try .admit(bytes: bytes, lifetime: lifetime, budget: budget)
    }
}
public struct ContentRecordPage: Sendable {
    public let generationID: ContentGenerationID
    public let collectionID: ContentCollectionID
    public let entries: [ContentEntry]
    public let continuation: ContentPageContinuation?
    public var complete: Bool { continuation == nil }
    private let region: _ContentResidentRegion
    package init(entries: [ContentEntry], continuation: ContentPageContinuation?, binding: _ContentPageBinding,
                 population: UInt64, limit: UInt64, lifetime: _ContentLifetime, budget: any ContentBudgetContext) throws {
        guard case .records(let collectionID) = binding.selection else { throw ContentFailure(code: .wrongRootMode, phase: .reading) }
        for entry in entries {
            try budget.checkCancellation(); try budget.charge(.workUnits, amount: 1)
            guard entry.locator.generationID == binding.generationID, entry.locator.collectionID == collectionID else {
                throw ContentFailure(code: .generationMismatch, phase: .reading)
            }
        }
        try binding.check(continuation, positions: entries.lazy.map(\.locator.ordinal), population: population, limit: limit, budget: budget)
        region = try binding.retain(count: entries.count, lifetime: lifetime, budget: budget)
        generationID = binding.generationID; self.collectionID = collectionID; self.entries = entries; self.continuation = continuation
    }
}
public struct ContentViewPage: Sendable {
    public let generationID: ContentGenerationID
    public let viewID: ContentViewID
    public let items: [ContentViewItem]
    public let continuation: ContentPageContinuation?
    public var complete: Bool { continuation == nil }
    private let region: _ContentResidentRegion
    package init(items: [ContentViewItem], continuation: ContentPageContinuation?, binding: _ContentPageBinding,
                 population: UInt64, limit: UInt64, lifetime: _ContentLifetime, budget: any ContentBudgetContext) throws {
        guard case .view(let viewID) = binding.selection else { throw ContentFailure(code: .wrongRootMode, phase: .reading) }
        for item in items {
            try budget.checkCancellation(); try budget.charge(.workUnits, amount: 1)
            guard item.entry.locator.generationID == binding.generationID else { throw ContentFailure(code: .generationMismatch, phase: .reading) }
        }
        try binding.check(continuation, positions: items.lazy.map(\.viewOrdinal), population: population, limit: limit, budget: budget)
        region = try binding.retain(count: items.count, lifetime: lifetime, budget: budget)
        generationID = binding.generationID; self.viewID = viewID; self.items = items; self.continuation = continuation
    }
}
public struct ContentCatalogPage: Sendable {
    public let generationID: ContentGenerationID
    public let collections: [ContentCollection]
    public let positions: [UInt64]
    public let continuation: ContentPageContinuation?
    public var complete: Bool { continuation == nil }
    private let region: _ContentResidentRegion
    package init(collections: [ContentCollection], positions: [UInt64], continuation: ContentPageContinuation?,
                 binding: _ContentPageBinding, population: UInt64, limit: UInt64,
                 lifetime: _ContentLifetime, budget: any ContentBudgetContext) throws {
        guard binding.selection == .catalog, positions.count == collections.count else { throw ContentFailure(code: .artifactIntegrityFailure, phase: .reading) }
        var previous: String?
        for collection in collections {
            try budget.checkCancellation(); try budget.charge(.workUnits, amount: 1)
            let key = collection.id.exact.string
            if let previous {
                var left = previous.utf8.makeIterator(), right = key.utf8.makeIterator()
                var ordered = false
                while true {
                    try budget.checkCancellation(); try budget.charge(.workUnits, amount: 1)
                    let a = left.next(), b = right.next()
                    if a == nil { ordered = b != nil; break }
                    if b == nil { break }
                    if a != b { ordered = a! < b!; break }
                }
                guard ordered else { throw ContentFailure(code: .artifactIntegrityFailure, phase: .reading) }
            }
            previous = key
        }
        try binding.check(continuation, positions: positions, population: population, limit: limit, budget: budget)
        region = try binding.retain(count: collections.count, lifetime: lifetime, budget: budget)
        generationID = binding.generationID; self.collections = collections; self.positions = positions; self.continuation = continuation
    }
}
