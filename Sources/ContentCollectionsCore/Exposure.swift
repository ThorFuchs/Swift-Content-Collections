import JSON

/// Finite host configuration; it does not admit an exposure plan or confer I/O.
public struct ContentExposureLimits: Sendable {
    public enum Metric: String, Sendable, CaseIterable {
        case bindings, bindingNameUTF8Bytes, preparedNodes, maximumDepth, recordsPerBinding, totalRecords
        case canonicalTextAndKeyUTF8Bytes, numberTokenUTF8Bytes, descriptorFields, descriptorTextUTF8Bytes
        case representationPayloadUTF8Bytes, representationSlots, resourceMapEntries, resourceMapUTF8Bytes
        case perBufferedResourceBytes, totalBufferedResourceBytes, reportEntries, logicalRetainedBytes
        case workUnits, storeOperations, siblingOperations
    }
    public let caps: [Metric: UInt64]
    public init(caps: [Metric: UInt64]) throws {
        guard Metric.allCases.allSatisfy({ caps[$0] != nil }), caps[.maximumDepth, default: 0] > 0,
              caps.values.allSatisfy({ $0 < UInt64.max && Int(exactly: $0) != nil }) else {
            throw ContentFailure(code: .invalidExposurePlan, phase: .admission)
        }
        self.caps = caps
    }
    public static var defaults: Self {
        try! .init(caps: [.bindings: 64, .bindingNameUTF8Bytes: 128, .preparedNodes: 100000, .maximumDepth: 64,
                         .recordsPerBinding: 1000, .totalRecords: 10000, .canonicalTextAndKeyUTF8Bytes: 8388608,
                         .numberTokenUTF8Bytes: 1048576, .descriptorFields: 10000, .descriptorTextUTF8Bytes: 1048576,
                         .representationPayloadUTF8Bytes: 8388608, .representationSlots: 10000, .resourceMapEntries: 1000,
                         .resourceMapUTF8Bytes: 1048576, .perBufferedResourceBytes: 8388608, .totalBufferedResourceBytes: 33554432,
                         .reportEntries: 10000, .logicalRetainedBytes: 67108864, .workUnits: 10000000,
                         .storeOperations: 20000, .siblingOperations: 20000])
    }
    public func tightened(_ restrictions: [Metric: UInt64]) throws -> Self {
        var effective = caps
        for (metric, cap) in restrictions { effective[metric] = min(cap, effective[metric]!) }
        return try .init(caps: effective)
    }
}
public enum ContentDescriptorVisibility: Sendable {
    public enum Field: String, Sendable, CaseIterable, Hashable { case title, description, type, format, required, nullable, deprecated }
    case none
    case publicDescriptor(fields: Set<Field>, policyRevision: ContentRevisionID)
}
public struct ContentExposurePageInfo: Sendable {
    public let generationID: ContentGenerationID
    public let selection: ContentPageContinuation.Selection
    public let positions: [UInt64]
    public let continuation: ContentPageContinuation?
    public var hasMore: Bool { continuation != nil }
    package init(binding: _ContentPageBinding, positions: [UInt64], continuation: ContentPageContinuation?,
                 population: UInt64, limit: UInt64, budget: any ContentBudgetContext) throws {
        guard binding.selection != .catalog else { throw ContentFailure(code: .invalidExposurePlan, phase: .exposure) }
        try binding.check(continuation, positions: positions, population: population, limit: limit, budget: budget)
        generationID = binding.generationID; selection = binding.selection; self.positions = positions; self.continuation = continuation
    }
}
public struct PreparedContentBinding: Sendable {
    public enum Selection: Sendable {
        case value(ContentValue), records(ContentRecordPage), view(ContentViewPage)
    }
    public struct Descriptor: Sendable {
        public enum Value: Sendable {
            case text(String), types([ContentValueKind]), constraint(ContentConstraintKnowledge<Bool>)
        }
        public let address: ContentValueAddress
        public let fields: [ContentDescriptorVisibility.Field: Value]
        package let policyRevision: ContentRevisionID
        private var residentOwner: _ContentResidentRegion? = nil
        package func owns(_ region: _ContentResidentRegion) -> Bool { residentOwner === region }
        package func retaining(_ owner: _ContentResidentRegion) -> Self {
            var result = self; result.residentOwner = owner; return result
        }
        package init(address: ContentValueAddress, fields: [ContentDescriptorVisibility.Field: Value], visibility: ContentDescriptorVisibility) throws {
            switch visibility {
            case .none: throw ContentFailure(code: .invalidExposurePlan, phase: .exposure)
            case .publicDescriptor(let permitted, _):
                guard Set(fields.keys).isSubset(of: permitted) else { throw ContentFailure(code: .invalidExposurePlan, phase: .exposure) }
            }
            guard case .publicDescriptor(_, let revision) = visibility else { preconditionFailure() }
            for (field, value) in fields {
                let valid: Bool
                switch (field, value) {
                case (.title, .text), (.description, .text), (.format, .text), (.type, .types),
                     (.required, .constraint(.known)), (.nullable, .constraint(.known)), (.deprecated, .constraint(.known)): valid = true
                default: valid = false
                }
                guard valid else { throw ContentFailure(code: .invalidExposurePlan, phase: .exposure) }
            }
            self.address = address; self.fields = fields; self.policyRevision = revision
        }
    }
    public let name: JSONKey
    public let generationID: ContentGenerationID
    public let selection: Selection
    public let descriptors: [Descriptor]
    public let representations: [PreparedContentRepresentation]
    public let resources: [PreparedContentResource]
    public let pageInfo: ContentExposurePageInfo?
    package init(name: JSONKey, generationID: ContentGenerationID, selection: Selection, descriptors: [Descriptor],
                 representations: [PreparedContentRepresentation], resources: [PreparedContentResource],
                 pageInfo: ContentExposurePageInfo?, limits: ContentExposureLimits, budget: any ContentBudgetContext) throws {
        guard !name.string.isEmpty, UInt64(name.string.utf8.count) <= limits.caps[.bindingNameUTF8Bytes]! else {
            throw ContentFailure(code: .invalidExposurePlan, phase: .exposure)
        }
        let values: [ContentValue], positions: [UInt64]?, token: ContentPageContinuation?, pageSelection: ContentPageContinuation.Selection?
        switch selection {
        case .value(let value):
            values = [value]; positions = nil; token = nil; pageSelection = nil
        case .records(let page):
            guard page.generationID == generationID else { throw ContentFailure(code: .generationMismatch, phase: .exposure) }
            values = page.entries.map(\.value); positions = page.entries.map(\.locator.ordinal)
            token = page.continuation; pageSelection = .records(page.collectionID)
        case .view(let page):
            guard page.generationID == generationID else { throw ContentFailure(code: .generationMismatch, phase: .exposure) }
            values = page.items.map(\.entry.value); positions = page.items.map(\.viewOrdinal)
            token = page.continuation; pageSelection = .view(page.viewID)
        }
        let roots = values.map(\.address)
        guard roots.allSatisfy({ $0.generationID == generationID }) else { throw ContentFailure(code: .generationMismatch, phase: .exposure) }
        if let pageInfo {
            guard pageInfo.generationID == generationID, pageInfo.selection == pageSelection,
                  pageInfo.positions == positions, pageInfo.continuation?.bytes == token?.bytes else {
                throw ContentFailure(code: .exposureIncompleteMembership, phase: .exposure)
            }
        } else if token != nil { throw ContentFailure(code: .exposureIncompleteMembership, phase: .exposure) }
        func contains(_ address: ContentValueAddress) throws -> Bool {
            for value in values {
                let root = value.address
                guard root.generationID == address.generationID && root.collectionID == address.collectionID &&
                        address.path.segments.starts(with: root.path.segments) else { continue }
                var cursor = value
                for segment in address.path.segments.dropFirst(root.path.segments.count) {
                    try budget.checkCancellation(); try budget.charge(.workUnits, amount: 1)
                    let next: ContentPresence<ContentValue>
                    switch segment { case .property(let key): next = try cursor.member(key); case .index(let index): next = try cursor.element(at: index) }
                    guard case .present(let child) = next else { return false }
                    cursor = child
                }
                return true
            }
            return false
        }
        var seen = Set<ContentValueAddress>()
        for descriptor in descriptors {
            try budget.checkCancellation(); try budget.charge(.workUnits, amount: 1)
            guard try contains(descriptor.address), seen.insert(descriptor.address).inserted else { throw ContentFailure(code: .artifactIntegrityFailure, phase: .exposure) }
        }
        // One owner may have several differently named slots; exact duplicate
        // slots are rejected without treating a shared underlying value as new.
        var slotNames: [ContentValueAddress: Set<ContentRepresentationName>] = [:]
        for representation in representations {
            try budget.checkCancellation(); try budget.charge(.workUnits, amount: 1)
            guard try contains(representation.owner), slotNames[representation.owner, default: []].insert(representation.representation.name).inserted else {
                throw ContentFailure(code: .artifactIntegrityFailure, phase: .exposure)
            }
        }
        var resourceIDs = Set<ContentResourceID>()
        for resource in resources {
            try budget.checkCancellation(); try budget.charge(.workUnits, amount: 1)
            guard resource.resource.generationID == generationID, resourceIDs.insert(resource.resource.reference.id).inserted else {
                throw ContentFailure(code: .generationMismatch, phase: .exposure)
            }
        }
        // A single value subtree is not itself a record page. The preparer must
        // count an entry selection as a record from its request, even if its
        // returned carrier uses .value; this carrier has no such request context.
        let recordCount: UInt64
        switch selection {
        case .value: recordCount = 0
        case .records(let page): recordCount = UInt64(page.entries.count)
        case .view(let page): recordCount = UInt64(page.items.count)
        }
        guard recordCount <= limits.caps[.recordsPerBinding]!, UInt64(representations.count) <= limits.caps[.representationSlots]!,
              UInt64(resources.count) <= limits.caps[.resourceMapEntries]! else { throw ContentFailure(code: .exposureLimitExceeded, phase: .exposure) }
        self.name = name; self.generationID = generationID; self.selection = selection; self.descriptors = descriptors
        self.representations = representations; self.resources = resources; self.pageInfo = pageInfo
    }
}
public struct ContentExposureReport: Sendable {
    public struct Binding: Sendable {
        public struct Representation: Sendable {
            public let owner: ContentValueAddress
            public let name: ContentRepresentationName
            public let availability: ContentRepresentationAvailability
            package init(owner: ContentValueAddress, name: ContentRepresentationName, availability: ContentRepresentationAvailability) throws {
                if case .qualified(let value) = availability {
                    guard value.owner == owner, value.name == name else { throw ContentFailure(code: .evidenceMismatch, phase: .exposure) }
                }
                if case .optionalFailure(let failure) = availability {
                    guard failure.code == .representationDataRejected || failure.code == .representationQualificationRejected else {
                        throw ContentFailure(code: .evidenceMismatch, phase: .exposure)
                    }
                }
                self.owner = owner; self.name = name; self.availability = availability
            }
        }
        public enum Outcome: String, Sendable { case present, omittedMissing }
        public let name: JSONKey
        public let outcome: Outcome
        public let selectedAddresses: [ContentValueAddress]
        public let pageInfo: ContentExposurePageInfo?
        public let representations: [Representation]
        public let descriptors: [Descriptor]
        package init(name: JSONKey, outcome: Outcome, selectedAddresses: [ContentValueAddress], pageInfo: ContentExposurePageInfo?, representations: [Representation] = [], descriptors: [Descriptor] = []) {
            self.name = name; self.outcome = outcome; self.selectedAddresses = selectedAddresses; self.pageInfo = pageInfo
            self.representations = representations; self.descriptors = descriptors
        }
    }
    public enum Limitation: String, Sendable { case logicalAccountingOnly, selectedPage, descriptorsRestricted }
    public let storeID: ContentStoreID
    public let generationID: ContentGenerationID
    public let planRevision: ContentRevisionID
    public let policyRevision: ContentRevisionID
    public let bindings: [Binding]
    public let counters: [ContentExposureLimits.Metric: UInt64]
    public let limitations: Set<Limitation>
    package init(storeID: ContentStoreID, generationID: ContentGenerationID, planRevision: ContentRevisionID,
                 policyRevision: ContentRevisionID, bindings: [Binding], counters: [ContentExposureLimits.Metric: UInt64],
                 limitations: Set<Limitation>, limits: ContentExposureLimits, budget: any ContentBudgetContext) throws {
        guard UInt64(bindings.count) <= limits.caps[.bindings]!, UInt64(bindings.count) <= limits.caps[.reportEntries]! else {
            throw ContentFailure(code: .exposureLimitExceeded, phase: .exposure)
        }
        var names = Set<JSONKey>()
        guard ContentExposureLimits.Metric.allCases.allSatisfy({ counters[$0] != nil }) else { throw ContentFailure(code: .evidenceMismatch, phase: .exposure) }
        var slotCount: UInt64 = 0, descriptorFields: UInt64 = 0, descriptorReports: UInt64 = 0, descriptorText: UInt64 = 0
        for binding in bindings {
            try budget.checkCancellation(); try budget.charge(.workUnits, amount: 1)
            guard !binding.name.string.isEmpty, UInt64(binding.name.string.utf8.count) <= limits.caps[.bindingNameUTF8Bytes]!,
                  names.insert(binding.name).inserted, binding.selectedAddresses.allSatisfy({ $0.generationID == generationID }),
                  binding.pageInfo.map({ $0.generationID == generationID }) ?? true,
                  binding.outcome != .omittedMissing || (binding.selectedAddresses.isEmpty && binding.pageInfo == nil && binding.representations.isEmpty && binding.descriptors.isEmpty) else {
                throw ContentFailure(code: .evidenceMismatch, phase: .exposure)
            }
            var descriptorOwners = Set<ContentValueAddress>()
            for descriptor in binding.descriptors {
                try budget.checkCancellation(); try budget.charge(.workUnits, amount: 1)
                guard descriptor.owner.generationID == generationID else {
                    throw ContentFailure(code: .evidenceMismatch, phase: .exposure)
                }
                let (nextReports, reportOverflow) = descriptorReports.addingReportingOverflow(descriptor.reportEntries)
                let (nextFields, fieldOverflow) = descriptorFields.addingReportingOverflow(descriptor.exposedFields)
                let (nextText, textOverflow) = descriptorText.addingReportingOverflow(descriptor.textUTF8Bytes)
                guard !reportOverflow, !fieldOverflow, !textOverflow else { throw ContentFailure(code: .counterOverflow, phase: .exposure) }
                guard nextReports <= limits.caps[.reportEntries]!, nextFields <= limits.caps[.descriptorFields]!, nextText <= limits.caps[.descriptorTextUTF8Bytes]! else {
                    throw ContentFailure(code: .exposureLimitExceeded, phase: .exposure)
                }
                guard descriptorOwners.insert(descriptor.owner).inserted else { throw ContentFailure(code: .evidenceMismatch, phase: .exposure) }
                descriptorReports = nextReports; descriptorFields = nextFields; descriptorText = nextText
            }
            var slots: [ContentValueAddress: Set<ContentRepresentationName>] = [:]
            for slot in binding.representations {
                try budget.checkCancellation(); try budget.charge(.workUnits, amount: 1)
                let (next, overflow) = slotCount.addingReportingOverflow(1)
                guard !overflow, next <= limits.caps[.representationSlots]!, slot.owner.generationID == generationID,
                      slots[slot.owner, default: []].insert(slot.name).inserted else { throw ContentFailure(code: .evidenceMismatch, phase: .exposure) }
                slotCount = next
            }
        }
        let (bindingReports, reportOverflow) = UInt64(bindings.count).addingReportingOverflow(descriptorReports)
        let (minimumReports, slotOverflow) = bindingReports.addingReportingOverflow(slotCount)
        guard !reportOverflow, !slotOverflow else { throw ContentFailure(code: .counterOverflow, phase: .exposure) }
        guard counters[.bindings]! == UInt64(bindings.count), counters[.representationSlots]! >= slotCount,
              counters[.descriptorFields]! >= descriptorFields, counters[.descriptorTextUTF8Bytes]! >= descriptorText,
              counters[.reportEntries]! >= minimumReports else { throw ContentFailure(code: .evidenceMismatch, phase: .exposure) }
        for (metric, count) in counters where count > limits.caps[metric]! { throw ContentFailure(code: .exposureLimitExceeded, phase: .exposure) }
        self.storeID = storeID; self.generationID = generationID; self.planRevision = planRevision; self.policyRevision = policyRevision
        self.bindings = bindings; self.counters = counters; self.limitations = limitations
    }
}
public struct PreparedContentExposure: Sendable {
    public let generationID: ContentGenerationID
    public let bindings: [PreparedContentBinding]
    public let report: ContentExposureReport
    private let region: _ContentResidentRegion
    package init(bindings: [PreparedContentBinding], verifiedReport report: ContentExposureReport,
                 limits: ContentExposureLimits, retention: ContentBudgetLease,
                 lifetime: _ContentLifetime, budget: any ContentBudgetContext) throws {
        let region = try _ContentResidentRegion(lease: retention, lifetime: lifetime, budget: budget)
        let present = report.bindings.filter { $0.outcome == .present }
        guard present.map(\.name) == bindings.map(\.name), bindings.allSatisfy({ $0.generationID == report.generationID }),
              UInt64(bindings.count) <= limits.caps[.bindings]! else { throw ContentFailure(code: .evidenceMismatch, phase: .exposure) }
        for (binding, result) in zip(bindings, present) {
            try budget.checkCancellation(); try budget.charge(.workUnits, amount: 1)
            let values: [ContentValue]
            switch binding.selection {
            case .value(let value): values = [value]
            case .records(let page): values = page.entries.map(\.value)
            case .view(let page): values = page.items.map(\.entry.value)
            }
            let addresses = values.map(\.address)
            guard result.selectedAddresses == addresses, result.pageInfo?.selection == binding.pageInfo?.selection,
                  result.pageInfo?.generationID == binding.pageInfo?.generationID,
                  result.pageInfo?.positions == binding.pageInfo?.positions,
                  result.pageInfo?.continuation?.bytes == binding.pageInfo?.continuation?.bytes else {
                throw ContentFailure(code: .evidenceMismatch, phase: .exposure)
            }
            try _ContentDescriptorProjection.checkCorrespondence(binding.descriptors, reports: result.descriptors, selected: values, budget: budget)
            var qualifiedCount = 0
            var payloadMap: [ContentValueAddress: [ContentRepresentationName: PreparedContentRepresentation]] = [:]
            for payload in binding.representations {
                try budget.checkCancellation(); try budget.charge(.workUnits, amount: 1)
                payloadMap[payload.owner, default: [:]][payload.representation.name] = payload
            }
            for slot in result.representations {
                try budget.checkCancellation(); try budget.charge(.workUnits, amount: 1)
                var selected: ContentValue?
                for value in values {
                    try budget.checkCancellation(); try budget.charge(.workUnits, amount: 1)
                    if value.address.generationID == slot.owner.generationID && value.address.collectionID == slot.owner.collectionID && slot.owner.path.segments.starts(with: value.address.path.segments) { selected = value; break }
                }
                guard var node = selected else {
                    throw ContentFailure(code: .evidenceMismatch, phase: .exposure)
                }
                for segment in slot.owner.path.segments.dropFirst(node.address.path.segments.count) {
                    try budget.checkCancellation(); try budget.charge(.workUnits, amount: 1)
                    let next: ContentPresence<ContentValue>
                    switch segment { case .property(let key): next = try node.member(key); case .index(let index): next = try node.element(at: index) }
                    guard case .present(let child) = next else { throw ContentFailure(code: .evidenceMismatch, phase: .exposure) }
                    node = child
                }
                let actual = try node.representation(named: slot.name.exact)
                switch (actual,slot.availability) {
                case (.notRequested,.notRequested): break
                case (.unavailable(let a),.unavailable(let b)) where a == b: break
                case (.optionalFailure(let a),.optionalFailure(let b)) where a.code == b.code: break
                case (.qualified(let a),.qualified(let b)) where a.receipt.outputRevision == b.receipt.outputRevision && a.receipt.sourceRevision == b.receipt.sourceRevision && a.receipt.qualifierRevision == b.receipt.qualifierRevision && a.receipt.converterRevision == b.receipt.converterRevision && a.context == b.context && a.byteLength == b.byteLength && a.mediaType == b.mediaType: break
                default: throw ContentFailure(code: .evidenceMismatch, phase: .exposure)
                }
                let payload = payloadMap[slot.owner]?[slot.name]
                if case .qualified(let metadata) = slot.availability {
                    qualifiedCount += 1
                    guard let payload,
                          payload.representation.receipt.sourceRevision == metadata.receipt.sourceRevision,
                          payload.representation.receipt.outputRevision == metadata.receipt.outputRevision,
                          payload.representation.receipt.converterRevision == metadata.receipt.converterRevision,
                          payload.representation.receipt.qualifierRevision == metadata.receipt.qualifierRevision,
                          payload.context == metadata.context, payload.representation.byteLength == metadata.byteLength,
                          payload.representation.mediaType == metadata.mediaType else {
                        throw ContentFailure(code: .evidenceMismatch, phase: .exposure)
                    }
                } else if payload != nil { throw ContentFailure(code: .evidenceMismatch, phase: .exposure) }
            }
            guard qualifiedCount == binding.representations.count else { throw ContentFailure(code: .evidenceMismatch, phase: .exposure) }
        }
        let (overhead, overflow) = UInt64(bindings.count).multipliedReportingOverflow(by: 128)
        guard !overflow, overhead <= limits.caps[.logicalRetainedBytes]! else { throw ContentFailure(code: .exposureLimitExceeded, phase: .exposure) }
        // Preparation owns the complete occurrence/metadata accounting. It
        // transfers its pre-admitted region; a binding-count estimate cannot
        // replace ownership of descriptor/report/association UTF8 and paths.
        try budget.checkCancellation()
        self.region = region
        generationID = report.generationID; self.bindings = bindings; self.report = report
    }
}
