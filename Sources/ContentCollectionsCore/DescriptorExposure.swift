import JSON

extension ContentExposureReport.Binding {
    /// Native omission facts, not a Liquid view, schema verdict or qualification receipt.
    public struct Descriptor: Sendable {
        public enum Availability: String, Sendable { case notAdmitted, admitted }
        public enum Status: Sendable, Equatable {
            case exposed, withheld, notApplicable
            case undetermined(ContentConstraintKnowledge<Bool>.Reason)
        }
        public let owner: ContentValueAddress
        public let availability: Availability
        public let policyRevision: ContentRevisionID?
        public let fields: [ContentDescriptorVisibility.Field: Status]
        public let textUTF8Bytes: UInt64
        fileprivate let region: _ContentResidentRegion
        package var exposedFields: UInt64 { fields.values.reduce(0) { $0 + ($1 == .exposed ? 1 : 0) } }
        package var reportEntries: UInt64 { 1 + UInt64(fields.count) }
        fileprivate init(owner: ContentValueAddress, availability: Availability, policyRevision: ContentRevisionID?,
                         fields: [ContentDescriptorVisibility.Field: Status], textUTF8Bytes: UInt64, region: _ContentResidentRegion) {
            self.owner = owner; self.availability = availability; self.policyRevision = policyRevision
            self.fields = fields; self.textUTF8Bytes = textUTF8Bytes; self.region = region
        }
    }
}

/// Supplied by the actual semantic owner. This is knowledge input, not schema
/// evidence. In particular no type summary is inferred from a JSON instance.
package struct _ContentDescriptorFacts {
    package var title: ContentConstraintKnowledge<String> = .undetermined(.unsupportedSummary)
    package var description: ContentConstraintKnowledge<String> = .undetermined(.unsupportedSummary)
    package var types: ContentConstraintKnowledge<[ContentValueKind]> = .undetermined(.unsupportedSummary)
    package var format: ContentConstraintKnowledge<String> = .undetermined(.unsupportedSummary)
    package var required: ContentConstraintKnowledge<Bool> = .notApplicable
    package var nullable: ContentConstraintKnowledge<Bool> = .undetermined(.unsupportedSummary)
    package var deprecated: ContentConstraintKnowledge<Bool> = .undetermined(.unsupportedSummary)
    package init() {}
}

/// One bounded session spans descriptor occurrences of an eventual exposure.
/// No store/Schema/Compiler authority or Liquid error/access policy is provided.
package final class _ContentDescriptorProjection {
    package struct Result: Sendable {
        package let value: PreparedContentBinding.Descriptor?
        package let report: ContentExposureReport.Binding.Descriptor
    }
    private typealias Field = ContentDescriptorVisibility.Field
    private typealias Status = ContentExposureReport.Binding.Descriptor.Status
    private let budget: _ContentBudgetLedger
    private let limits: ContentExposureLimits
    private let poolBytes: UInt64
    private let pathBytes: UInt64, identifierBytes: UInt64, pathDepth: UInt64
    private var fields: UInt64 = 0, text: UInt64 = 0, reports: UInt64 = 0, occurrences: UInt64 = 0
    private var closed = false, active = false
    // Observations only; none of these counters can authorize a prepared exposure.
    package var counts: (fields: UInt64, text: UInt64, reports: UInt64, occurrences: UInt64) {
        (fields, text, reports, occurrences)
    }
    package var reservedRegionBytes: UInt64 { poolBytes }
    #if DEBUG
    package var _checkpoint: (() -> Void)?
    #endif
    package init(limits: ContentExposureLimits, budget parent: _ContentBudgetLedger) throws {
        self.limits = limits
        // Actual ancestor clamps; returned facts retain this scope after close.
        let operation = try parent.child([.retainedBytes: limits.caps[.logicalRetainedBytes]!,
                                   .workUnits: limits.caps[.workUnits]!, .reportItems: limits.caps[.reportEntries]!])
        budget = operation
        let caps = operation.snapshot().caps
        let pathCap = caps[.typedPathEncodedBytes]!, idCap = caps[.logicalIdentifierUTF8Bytes]!
        pathBytes = pathCap; identifierBytes = idCap
        pathDepth = min(caps[.valueDepth]!, 128)
        func add(_ a: UInt64, _ b: UInt64) throws -> UInt64 {
            let (r,o) = a.addingReportingOverflow(b); guard !o, Int(exactly:r) != nil else { throw operation.observe(.counterOverflow,phase:.exposure) }; return r
        }
        func mul(_ a: UInt64, _ b: UInt64) throws -> UInt64 {
            let (r,o) = a.multipliedReportingOverflow(by:b); guard !o, Int(exactly:r) != nil else { throw operation.observe(.counterOverflow,phase:.exposure) }; return r
        }
        // Full conservative output/scratch bound. Existing typed kind lists are
        // capped at1024 here; this does not resolve S12's schema-type vocabulary.
        poolBytes = try add(8192,add(mul(pathCap,4),add(mul(idCap,4),add(mul(limits.caps[.descriptorTextUTF8Bytes]!,2),65536))))
    }
    package func close() { closed = true; budget.close() }
    private func check() throws {
        try budget.checkCancellation()
        guard !closed else { throw budget.observe(.preparationClosed,phase:.exposure) }
        #if DEBUG
        _checkpoint?()
        #endif
        try budget.checkCancellation()
    }
    private func debit(_ amount: UInt64, _ count: inout UInt64, cap: UInt64) throws {
        let (next,o) = count.addingReportingOverflow(amount)
        guard !o else { throw budget.observe(.counterOverflow,phase:.exposure) }
        guard next <= cap else { throw budget.observe(.exposureLimitExceeded,phase:.exposure) }
        count = next
    }
    private func bytes(_ value: String, _ count: inout UInt64, cap: UInt64) throws {
        for _ in value.utf8 { try check(); try budget.charge(.workUnits,amount:1); try debit(1,&count,cap:cap) }
    }
    private func address(_ owner: ContentValueAddress) throws {
        guard UInt64(owner.path.segments.count) <= pathDepth, !owner.collectionID.exact.string.isEmpty else { throw budget.observe(.invalidExposurePlan,phase:.exposure) }
        var id: UInt64 = 0; try bytes(owner.collectionID.exact.string,&id,cap:identifierBytes)
        var path: UInt64 = 8
        for segment in owner.path.segments {
            try check(); try budget.charge(.workUnits,amount:1)
            try debit(9,&path,cap:pathBytes)
            if case .property(let key) = segment { try bytes(key.string,&path,cap:pathBytes) }
        }
        guard path <= pathBytes else { throw budget.observe(.exposureLimitExceeded,phase:.exposure) }
    }
    package func prepare(owner: ContentValueAddress, facts: _ContentDescriptorFacts,
                         visibility: ContentDescriptorVisibility) throws -> Result {
        guard !active else { closed = true; throw budget.observe(.accountingFailure,phase:.exposure) }
        active = true; defer { active = false }
        do {
            let textBefore = text
            try check(); try budget.charge(.operations,amount:1)
            // Reserve before addressing input or creating dictionaries/strings.
            let none: Bool; if case .none = visibility { none = true } else { none = false }
            let amount = none ? min(poolBytes,try boundedNonePool()) : poolBytes
            let lease = try budget.reserve(.retainedBytes,amount:amount)
            let region = try _ContentResidentRegion(lease:lease,lifetime:.init(onRelease:{}),minimumBytes:amount,budget:budget)
            try address(owner)
            try debit(1,&occurrences,cap:limits.caps[.preparedNodes]!)
            let rows: UInt64 = none ? 1 : 8
            try debit(rows,&reports,cap:limits.caps[.reportEntries]!)
            try budget.charge(.reportItems,amount:rows)
            if none {
                try check()
                return .init(value:nil,report:.init(owner:owner,availability:.notAdmitted,policyRevision:nil,fields:[:],textUTF8Bytes:0,region:region))
            }
            guard case .publicDescriptor(let permitted,let revision) = visibility else { preconditionFailure() }
            var projected: [Field: PreparedContentBinding.Descriptor.Value] = [:]
            var statuses: [Field: Status] = [:]
            func accept(_ field: Field, _ value: PreparedContentBinding.Descriptor.Value) throws {
                try debit(1,&fields,cap:limits.caps[.descriptorFields]!)
                try bytes(field.rawValue,&text,cap:limits.caps[.descriptorTextUTF8Bytes]!)
                switch value {
                case .text(let s): try bytes(s,&text,cap:limits.caps[.descriptorTextUTF8Bytes]!)
                case .types(let ts):
                    guard ts.count <= 1024 else { throw budget.observe(.exposureLimitExceeded,phase:.exposure) }
                    for t in ts { try bytes(t.rawValue,&text,cap:limits.caps[.descriptorTextUTF8Bytes]!) }
                case .constraint: break
                }
                projected[field] = value; statuses[field] = .exposed
            }
            func use<T: Sendable>(_ field: Field, _ knowledge: ContentConstraintKnowledge<T>, _ value: (T) -> PreparedContentBinding.Descriptor.Value) throws {
                switch knowledge {
                case .known(let v): try accept(field,value(v))
                case .notApplicable: statuses[field] = .notApplicable
                case .undetermined(let reason):
                    switch reason { case .unsupportedSummary: statuses[field] = .undetermined(.unsupportedSummary); case .contextDependent: statuses[field] = .undetermined(.contextDependent) }
                }
            }
            for field in Field.allCases {
                try check(); try budget.charge(.workUnits,amount:1)
                guard permitted.contains(field) else { statuses[field] = .withheld; continue }
                switch field {
                case .title: try use(field,facts.title,PreparedContentBinding.Descriptor.Value.text)
                case .description: try use(field,facts.description,PreparedContentBinding.Descriptor.Value.text)
                case .type: try use(field,facts.types,PreparedContentBinding.Descriptor.Value.types)
                case .format: try use(field,facts.format,PreparedContentBinding.Descriptor.Value.text)
                case .required: try use(field,facts.required) { .constraint(.known($0)) }
                case .nullable: try use(field,facts.nullable) { .constraint(.known($0)) }
                case .deprecated: try use(field,facts.deprecated) { .constraint(.known($0)) }
                }
            }
            let value = try PreparedContentBinding.Descriptor(address:owner,fields:projected,visibility:visibility).retaining(region)
            try check()
            return .init(value:value,report:.init(owner:owner,availability:.admitted,policyRevision:revision,fields:statuses,textUTF8Bytes:text-textBefore,region:region))
        } catch {
            closed = true
            if let f = error as? ContentFailure { throw budget.forward(f) }
            throw error
        }
    }
    private func boundedNonePool() throws -> UInt64 {
        let (p,o1) = pathBytes.multipliedReportingOverflow(by:4), (i,o2) = identifierBytes.multipliedReportingOverflow(by:4)
        let (a,o3) = p.addingReportingOverflow(i), (r,o4) = a.addingReportingOverflow(8192)
        guard !o1 && !o2 && !o3 && !o4 else { throw budget.observe(.counterOverflow,phase:.exposure) }; return r
    }
    package static func checkCorrespondence(_ values: [PreparedContentBinding.Descriptor], reports: [ContentExposureReport.Binding.Descriptor], selected: [ContentValue], budget: any ContentBudgetContext) throws {
        var count = 0
        for report in reports {
            try budget.checkCancellation(); try budget.charge(.workUnits,amount:1)
            var value: PreparedContentBinding.Descriptor?
            for candidate in values {
                try budget.checkCancellation(); try budget.charge(.workUnits,amount:1)
                if candidate.address == report.owner { value = candidate; break }
            }
            var exists = false
            for root in selected {
                try budget.checkCancellation(); try budget.charge(.workUnits,amount:1)
                guard root.address.generationID == report.owner.generationID, root.address.collectionID == report.owner.collectionID,
                      report.owner.path.segments.starts(with:root.address.path.segments) else { continue }
                var cursor = root; var found = true
                for segment in report.owner.path.segments.dropFirst(root.address.path.segments.count) {
                    try budget.checkCancellation(); try budget.charge(.workUnits,amount:1)
                    let next: ContentPresence<ContentValue>
                    switch segment { case .property(let key): next = try cursor.member(key); case .index(let i): next = try cursor.element(at:i) }
                    guard case .present(let child) = next else { found = false; break }; cursor = child
                }
                if found { exists = true; break }
            }
            guard exists else { throw ContentFailure(code:.evidenceMismatch,phase:.exposure) }
            if report.availability == .notAdmitted {
                guard value == nil, report.fields.isEmpty, report.policyRevision == nil else { throw ContentFailure(code:.evidenceMismatch,phase:.exposure) }
                continue
            }
            count += 1
            guard let value, value.policyRevision == report.policyRevision, value.owns(report.region),
                  report.fields.count == Field.allCases.count else { throw ContentFailure(code:.evidenceMismatch,phase:.exposure) }
            for field in Field.allCases {
                try budget.checkCancellation(); try budget.charge(.workUnits,amount:1)
                guard (report.fields[field] == .exposed) == (value.fields[field] != nil) else { throw ContentFailure(code:.evidenceMismatch,phase:.exposure) }
            }
        }
        guard count == values.count else { throw ContentFailure(code:.evidenceMismatch,phase:.exposure) }
    }
}
