import ContentCollectionsCore
import ContentCollectionsAcquisition

/// Closed, immutable host-side registration for the actual private memory
/// bytes / strict single-document route. It is not the general public registry.
package final class _ContentMemoryJSONRegistry: Sendable {
    private static let providerDefinition: StaticString = "memory-bytes-v1|bytes|immutable-invocation-owned|single-gate"
    private static let formatDefinition: StaticString = "json-document-v1|Swift-JSON:1a0306d076a08c8c43281f91412a11cd744ff3f6|singleDocument|work:8000000|numeric:at-most-4096|retained:33554432|chunk:262144|quantum:at-most-1024"
    private let region: _ContentResidentRegion
    private let budget: _ContentBudgetLedger
    package let providerRevision: [UInt8]
    package let formatRevision: [UInt8]
    package let completeFormatRevision: [UInt8]
    private let hostRegistry: ContentSourceRegistry?
    private let hostRegion: _ContentResidentRegion?
    package let selectedRegistration: ContentSourceRegistry.Registration?
    package init(budget: _ContentBudgetLedger, hostRegistry: ContentSourceRegistry? = nil,
                 selectedRegistration: ContentSourceRegistry.Registration? = nil) throws {
        self.budget = budget
        let selected = selectedRegistration ?? (hostRegistry == nil ? nil : ContentJSONDecoder.memoryDocumentRegistration)
        if let hostRegistry {
            guard let selected, try hostRegistry.contains(selected,budget:budget) else { throw budget.observe(.incompatibleAdapterProfile,phase:.admission) }
        } else if selected != nil { throw budget.observe(.incompatibleAdapterProfile,phase:.admission) }
        let hostRegion = try hostRegistry?.admit(budget:budget)
        let region = try _ContentResidentRegion.admit(bytes:1024,lifetime:.init(onRelease:{}),budget:budget)
        let provider = try _ContentSourceProfileDigest.hash(descriptor:Self.providerDefinition,budget:budget)
        let format = try _ContentSourceProfileDigest.hash(descriptor:Self.formatDefinition,budget:budget)
        let complete = try _ContentJSONDocumentProfile.revision(budget:budget)
        if hostRegistry != nil {
            let registration = selected!
            try budget.checkCancellation(); try budget.charge(.workUnits,amount:64)
            guard provider == registration.providerDefinitionFingerprint, complete == registration.formatDefinitionFingerprint else {
                throw budget.observe(.incompatibleAdapterProfile,phase:.admission)
            }
        }
        try region.check(budget:budget); try hostRegion?.check(budget:budget); try budget.checkCancellation()
        self.region = region; providerRevision = provider; formatRevision = format; completeFormatRevision = complete
        self.hostRegistry = hostRegistry; self.hostRegion = hostRegion; self.selectedRegistration = selected
    }
    package func check(budget receiving: _ContentBudgetLedger) throws {
        guard receiving === budget else { throw receiving.observe(.evidenceMismatch,phase:.admission) }
        try region.check(budget:receiving); try hostRegion?.check(budget:receiving); try receiving.checkCancellation()
    }
    private func same(_ left: String, _ right: StaticString) throws -> Bool {
        let expected = UnsafeBufferPointer(start:right.utf8Start,count:right.utf8CodeUnitCount)
        var i = left.utf8.makeIterator(), j = expected.makeIterator()
        while true {
            try budget.checkCancellation(); try budget.charge(.workUnits,amount:1)
            let a = i.next(), b = j.next()
            if a != b { return false }; if a == nil { return true }
        }
    }
    private func revisionMatches(_ requested: [UInt8], _ expected: [UInt8]) throws -> Bool {
        guard requested.count == 32 else { return false }
        for i in 0..<32 {
            try budget.checkCancellation(); try budget.charge(.workUnits,amount:1)
            if requested[i] != expected[i] { return false }
        }
        return true
    }
    /// Selection and revision checks precede opening/copying supplied input.
    package func open(provider: String, providerRevision: [UInt8], format: String, formatRevision: [UInt8],
                      source: ContentSourceID, bytes: [UInt8], maxUnit: UInt64,
                      budget receiving: _ContentBudgetLedger) throws -> _ContentRegisteredMemoryJSONOpening {
        guard receiving === budget else { throw receiving.observe(.evidenceMismatch,phase:.admission) }
        try check(budget:receiving); try budget.charge(.operations,amount:1)
        guard try same(provider,"memory-bytes-v1"), try same(format,"json-document-v1"),
              try revisionMatches(providerRevision,self.providerRevision), try revisionMatches(formatRevision,hostRegistry == nil ? self.formatRevision : self.completeFormatRevision) else {
            throw budget.observe(.incompatibleAdapterProfile,phase:.admission)
        }
        let openingRegion = try _ContentResidentRegion.admit(bytes:512,lifetime:.init(onRelease:{}),budget:budget)
        let attempt = try _ContentMemorySourceAttempt.open(source:source,bytes:bytes,maxUnit:maxUnit,budget:budget)
        let driver = try _ContentMemoryJSONSessionDriver(attempt:attempt,budget:budget,registration:self)
        let coordinator = try _ContentMemorySourceCoordinator(driver:driver,budget:budget)
        try openingRegion.check(budget:budget); try region.check(budget:budget); try budget.checkCancellation()
        return .init(registry:self,attempt:attempt,coordinator:coordinator,region:openingRegion)
    }
}

/// This retained private opening binds the actual immutable registration to the
/// attempt and coordinator. It does not issue a header, report or envelope.
package final class _ContentRegisteredMemoryJSONOpening: Sendable {
    private let region: _ContentResidentRegion
    package let registry: _ContentMemoryJSONRegistry
    package let attempt: _ContentMemorySourceAttempt
    package let coordinator: _ContentMemorySourceCoordinator<_ContentMemoryJSONSessionDriver>
    fileprivate init(registry: _ContentMemoryJSONRegistry, attempt: _ContentMemorySourceAttempt,
                     coordinator: _ContentMemorySourceCoordinator<_ContentMemoryJSONSessionDriver>, region: _ContentResidentRegion) {
        self.registry = registry; self.attempt = attempt; self.coordinator = coordinator; self.region = region
    }
}
