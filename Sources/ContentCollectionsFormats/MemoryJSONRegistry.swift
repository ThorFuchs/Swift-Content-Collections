import ContentCollectionsCore
import ContentCollectionsAcquisition
import Synchronization

/// Closed, immutable host-side registration for the actual private memory
/// bytes / strict single-document route. It is not the general public registry.
package final class _ContentMemoryJSONRegistry: Sendable {
    private static let providerDefinition: StaticString = "memory-bytes-v1|bytes|immutable-invocation-owned|single-gate"
    private static let formatDefinition: StaticString = "json-document-v1|Swift-JSON:1a0306d076a08c8c43281f91412a11cd744ff3f6|singleDocument|work:8000000|numeric:at-most-4096|retained:33554432|chunk:262144|quantum:at-most-1024"
    private static let formatDefinitionJSON19: StaticString = "json-document-v2|Swift-JSON:f2a0d12da7028edfbcb0cb307f19a921a3a12d03|singleDocument|work:8000000|numeric:at-most-4096|retained:33554432|chunk:262144|quantum:at-most-1024"
    private static var selectedFormatDefinition: StaticString {
        _ContentJSONEngineProfile.selected == .legacy ? formatDefinition : formatDefinitionJSON19
    }
    private static var selectedFormatName: StaticString {
        _ContentJSONEngineProfile.selected == .legacy ? "json-document-v1" : "json-document-v2"
    }
    private let region: _ContentResidentRegion
    private let budget: _ContentBudgetLedger
    package let providerRevision: [UInt8]
    package let formatRevision: [UInt8]
    package let completeFormatRevision: [UInt8]
    private let hostRegistry: ContentSourceRegistry?
    private let hostSelection: _ContentAdmittedSourceRegistration?
    package let selectedRegistration: ContentSourceRegistry.Registration?
    package init(budget: _ContentBudgetLedger, hostRegistry: ContentSourceRegistry? = nil,
                 selectedRegistration: ContentSourceRegistry.Registration? = nil) throws {
        self.budget = budget
        let selected = selectedRegistration ?? (hostRegistry == nil ? nil : ContentJSONDecoder.memoryDocumentRegistration)
        let hostSelection: _ContentAdmittedSourceRegistration?
        if let hostRegistry {
            guard let selected else { throw budget.observe(.incompatibleAdapterProfile,phase:.admission) }
            hostSelection = try hostRegistry.admitSelection(selected,budget:budget)
        } else {
            guard selected == nil else { throw budget.observe(.incompatibleAdapterProfile,phase:.admission) }
            hostSelection = nil
        }
        let region = try _ContentResidentRegion.admit(bytes:1024,lifetime:.init(onRelease:{}),budget:budget)
        let provider = try _ContentSourceProfileDigest.hash(descriptor:Self.providerDefinition,budget:budget)
        let format = try _ContentSourceProfileDigest.hash(descriptor:Self.selectedFormatDefinition,budget:budget)
        let complete = try _ContentJSONDocumentProfile.revision(budget:budget)
        if hostRegistry != nil {
            let registration = selected!
            try budget.checkCancellation(); try budget.charge(.workUnits,amount:64)
            guard provider == registration.providerDefinitionFingerprint, complete == registration.formatDefinitionFingerprint else {
                throw budget.observe(.incompatibleAdapterProfile,phase:.admission)
            }
        }
        try region.check(budget:budget); try hostSelection?.check(budget:budget); try budget.checkCancellation()
        self.region = region; providerRevision = provider; formatRevision = format; completeFormatRevision = complete
        self.hostRegistry = hostRegistry; self.hostSelection = hostSelection; self.selectedRegistration = selected
    }
    package func check(budget receiving: _ContentBudgetLedger) throws {
        guard receiving === budget else { throw receiving.observe(.evidenceMismatch,phase:.admission) }
        try region.check(budget:receiving); try hostSelection?.check(budget:receiving); try receiving.checkCancellation()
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
    /// Begin a host decision against this exact admitted registry. Input is
    /// deliberately supplied only later, after the decision has completed.
    package func prepareAuthorization(source: ContentSourceID, maximumInputBytes: UInt64,
                                      maximumUnitBytes: UInt64, hashBytes: Bool = false,
                                      budget receiving: _ContentBudgetLedger,
                                      consistency: ContentSourceSpecification.ConsistencyRequirement = .singleCapturedInput) throws -> _ContentMemoryHostAuthorization {
        try check(budget:receiving)
        guard let selection = hostSelection else { throw receiving.observe(.incompatibleAdapterProfile,phase:.admission) }
        let prepared = try _ContentPreparedMemoryAttempt(source:source,maximumInputBytes:maximumInputBytes,
            maximumUnitBytes:maximumUnitBytes,hashBytes:hashBytes,budget:receiving,consistency:consistency)
        return try .init(prepared:prepared,selection:selection,budget:receiving)
    }
    /// Bind host configuration to this exact admitted registration before an
    /// authorizer is called. A different registered selection cannot be used.
    package func prepareAuthorization(specification: ContentSourceSpecification,
                                      budget receiving: _ContentBudgetLedger) throws -> _ContentMemoryHostAuthorization {
        try check(budget:receiving)
        guard let selection = hostSelection, try selection.matches(specification.registration,budget:receiving) else {
            throw receiving.observe(.incompatibleAdapterProfile,phase:.admission)
        }
        // A source admission and its open attempt are cumulative even if the
        // later host decision denies or the source fails.
        try receiving.charge(.sources,amount:1)
        try receiving.charge(.attempts,amount:1)
        return try prepareAuthorization(source:specification.sourceID,maximumInputBytes:specification.maximumInputBytes,
            maximumUnitBytes:specification.maximumUnitBytes,hashBytes:specification.hashesInput,budget:receiving,
            consistency:specification.consistency)
    }
    /// Consume the one-use host permit and bind the actual private JSON route.
    package func openAuthorized(permit: _ContentMemoryHostPermit, bytes: [UInt8],
                                budget receiving: _ContentBudgetLedger) throws -> _ContentRegisteredMemoryJSONOpening {
        try check(budget:receiving)
        guard let selection = hostSelection else { throw receiving.observe(.incompatibleAdapterProfile,phase:.admission) }
        let openingRegion = try _ContentResidentRegion.admit(bytes:512,lifetime:.init(onRelease:{}),budget:receiving)
        let attempt = try _ContentMemorySourceAttempt.openAuthorized(permit:permit,selection:selection,bytes:bytes,budget:receiving)
        let driver = try _ContentMemoryJSONSessionDriver(attempt:attempt,budget:receiving,registration:self,accountSession:true)
        let coordinator = try _ContentMemorySourceCoordinator(driver:driver,budget:receiving)
        let header = try ContentSourceHeader.registeredMemory(attempt:attempt,selection:selection,budget:receiving)
        try openingRegion.check(budget:receiving); try receiving.checkCancellation()
        return .init(registry:self,attempt:attempt,coordinator:coordinator,header:header,region:openingRegion,authorized:true)
    }
    package func openAuthorized(grant: ContentSourceGrant, bytes: [UInt8],
                                budget receiving: _ContentBudgetLedger) throws -> _ContentRegisteredMemoryJSONOpening {
        try openAuthorized(permit:grant.permit,bytes:bytes,budget:receiving)
    }
    /// Selection and revision checks precede opening/copying supplied input.
    package func open(provider: String, providerRevision: [UInt8], format: String, formatRevision: [UInt8],
                      source: ContentSourceID, bytes: [UInt8], maxUnit: UInt64,
                      budget receiving: _ContentBudgetLedger, hashBytes: Bool = false) throws -> _ContentRegisteredMemoryJSONOpening {
        guard receiving === budget else { throw receiving.observe(.evidenceMismatch,phase:.admission) }
        try check(budget:receiving); try budget.charge(.operations,amount:1)
        guard try same(provider,"memory-bytes-v1"), try same(format,Self.selectedFormatName),
              try revisionMatches(providerRevision,self.providerRevision), try revisionMatches(formatRevision,hostRegistry == nil ? self.formatRevision : self.completeFormatRevision) else {
            throw budget.observe(.incompatibleAdapterProfile,phase:.admission)
        }
        let openingRegion = try _ContentResidentRegion.admit(bytes:512,lifetime:.init(onRelease:{}),budget:budget)
        let attempt = try _ContentMemorySourceAttempt.open(source:source,bytes:bytes,maxUnit:maxUnit,budget:budget,hashBytes:hashBytes)
        let driver = try _ContentMemoryJSONSessionDriver(attempt:attempt,budget:budget,registration:self)
        let coordinator = try _ContentMemorySourceCoordinator(driver:driver,budget:budget)
        let header: ContentSourceHeader?
        if let hostSelection {
            header = try .registeredMemory(attempt:attempt,selection:hostSelection,budget:budget)
        } else { header = nil }
        try openingRegion.check(budget:budget); try region.check(budget:budget); try budget.checkCancellation()
        return .init(registry:self,attempt:attempt,coordinator:coordinator,header:header,region:openingRegion,authorized:false)
    }
}

/// This retained private opening binds the actual immutable registration to the
/// attempt and coordinator. Its optional header is provisional, not a report
/// or envelope, and exists only for the actual host-selected registration.
package final class _ContentRegisteredMemoryJSONOpening: Sendable {
    private let region: _ContentResidentRegion
    private let authorized: Bool
    private let recordBridgeClaimed = Mutex(false)
    package let registry: _ContentMemoryJSONRegistry
    package let attempt: _ContentMemorySourceAttempt
    package let coordinator: _ContentMemorySourceCoordinator<_ContentMemoryJSONSessionDriver>
    package let header: ContentSourceHeader?
    fileprivate init(registry: _ContentMemoryJSONRegistry, attempt: _ContentMemorySourceAttempt,
                     coordinator: _ContentMemorySourceCoordinator<_ContentMemoryJSONSessionDriver>,
                     header: ContentSourceHeader?, region: _ContentResidentRegion, authorized: Bool) {
        self.registry = registry; self.attempt = attempt; self.coordinator = coordinator; self.header = header; self.region = region
        self.authorized = authorized
    }
    package func claimRecordBridge(budget: _ContentBudgetLedger) throws -> ContentSourceHeader {
        try registry.check(budget:budget); try attempt.check(budget:budget); try region.check(budget:budget)
        guard authorized, let header else { throw budget.observe(.sourcePermissionDenied,phase:.admission) }
        let accepted = recordBridgeClaimed.withLock { claimed in
            if claimed { return false }; claimed = true; return true
        }
        guard accepted else { throw ContentFailure(code:.concurrentSourceOperation,phase:.admission) }
        try budget.checkCancellation()
        return header
    }
}
