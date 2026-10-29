import ContentCollectionsCore
import JSON

/// Concrete trusted request data. Construction does not validate stored membership,
/// confer a read grant, or create an admitted S13 plan.
public enum ContentExposureSelection: Sendable {
    case value(collection: ContentCollectionID, path: ContentValuePath)
    case entry(collection: ContentCollectionID, id: ContentEntryID)
    case completeRecords(collection: ContentCollectionID, maximumRecords: UInt64)
    case completeView(view: ContentViewID, maximumRecords: UInt64)
    case recordPage(collection: ContentCollectionID, count: UInt64, continuation: ContentPageContinuation?)
    case viewPage(view: ContentViewID, count: UInt64, continuation: ContentPageContinuation?)
}
public struct ContentExposureBindingRequest: Sendable {
    public enum Missing: Sendable { case required, omitIfMissing }
    public struct Representation: Sendable {
        public enum Disposition: Sendable { case required, omitWhenUnavailable }
        public let name: ContentRepresentationName
        public let context: ContentRepresentationContext
        public let disposition: Disposition
        public init(name: ContentRepresentationName, context: ContentRepresentationContext, disposition: Disposition = .required) {
            self.name = name; self.context = context; self.disposition = disposition
        }
    }
    public let name: JSONKey
    public let selection: ContentExposureSelection
    public let missing: Missing
    public let representations: [Representation]
    public init(name: JSONKey, selection: ContentExposureSelection, missing: Missing = .required, representations: [Representation] = []) {
        self.name = name; self.selection = selection; self.missing = missing; self.representations = representations
    }
}
/// Native request configuration, not AdmittedContentPlan or an accepted exposure.
/// The referenced host policy is trusted configuration, never placement evidence.
public struct ContentExposurePlan: Sendable {
    public let bindings: [ContentExposureBindingRequest]
    public let hostPolicyRevision: ContentRevisionID
    public let descriptorVisibility: ContentDescriptorVisibility
    public let limits: ContentExposureLimits
    public init(bindings: [ContentExposureBindingRequest], hostPolicyRevision: ContentRevisionID,
                descriptorVisibility: ContentDescriptorVisibility = .none, limits: ContentExposureLimits = .defaults) {
        self.bindings = bindings; self.hostPolicyRevision = hostPolicyRevision
        self.descriptorVisibility = descriptorVisibility; self.limits = limits
    }
}

/// A finite, retained request-shape admission only. No value, generation, report,
/// representation, revision, pin or completion constructor is called here.
package final class _ContentExposureRequestAdmission: Sendable {
    package let plan: ContentExposurePlan
    package let budget: _ContentBudgetLedger
    package let reservedBytes: UInt64
    private let region: _ContentResidentRegion
    private init(plan: ContentExposurePlan, budget: _ContentBudgetLedger, bytes: UInt64, region: _ContentResidentRegion) {
        self.plan = plan; self.budget = budget; reservedBytes = bytes; self.region = region
    }
    package func close() { budget.close() }
    package static func admit(_ plan: ContentExposurePlan, budget parent: _ContentBudgetLedger,
                              checkpoint: (() throws -> Void)? = nil) throws -> _ContentExposureRequestAdmission {
        let b = try parent.child([.retainedBytes:plan.limits.caps[.logicalRetainedBytes]!, .workUnits:plan.limits.caps[.workUnits]!])
        do {
            func work() throws { try b.checkCancellation(); try b.charge(.workUnits,amount:1) }
            func check() throws { try work(); try checkpoint?(); try b.checkCancellation() }
            func fail(_ code: ContentFailureCode = .invalidExposurePlan) -> ContentFailure { b.observe(code,phase:.admission) }
            func add(_ a: UInt64,_ c: UInt64) throws -> UInt64 {
                let (v,o) = a.addingReportingOverflow(c); guard !o, Int(exactly:v) != nil else { throw fail(.counterOverflow) }; return v
            }
            func mul(_ a: UInt64,_ c: UInt64) throws -> UInt64 {
                let (v,o) = a.multipliedReportingOverflow(by:c); guard !o, Int(exactly:v) != nil else { throw fail(.counterOverflow) }; return v
            }
            try check()
            let limits = plan.limits.caps, caps = b.snapshot().caps
            let identifierCap = caps[.logicalIdentifierUTF8Bytes]!, pathCap = caps[.typedPathEncodedBytes]!
            let depthCap = min(128,min(caps[.valueDepth]!,limits[.maximumDepth]!))
            guard !plan.bindings.isEmpty else { throw fail() }
            guard UInt64(plan.bindings.count) <= limits[.bindings]! else { throw fail(.exposureLimitExceeded) }
            // This pass borrows O(1) array counts only, before allocating an index
            // or examining strings. Retention covers the complete bounded control
            // snapshot and duplicate-detection scratch, not future result payloads.
            var bytes: UInt64 = 4096, slots: UInt64 = 0
            for request in plan.bindings {
                try check()
                slots = try add(slots,UInt64(request.representations.count))
                guard slots <= limits[.representationSlots]! else { throw fail(.exposureLimitExceeded) }
                let base = try add(512,add(limits[.bindingNameUTF8Bytes]!,add(mul(identifierCap,4),mul(pathCap,2))))
                bytes = try add(bytes,add(base,mul(UInt64(request.representations.count),add(512,identifierCap))))
            }
            let region = try _ContentResidentRegion(lease:b.reserve(.retainedBytes,amount:bytes),lifetime:.init(onRelease:{}),minimumBytes:bytes,budget:b)
            func text(_ value: JSONKey, cap: UInt64, nonempty: Bool = true) throws -> UInt64 {
                var count: UInt64 = 0
                for _ in value.string.utf8 { try check(); count = try add(count,1); guard count <= cap else { throw fail(.exposureLimitExceeded) } }
                guard !nonempty || count > 0 else { throw fail() }; return count
            }
            // Deliberately metered linear duplicate checks, with no unmetered
            // String hashing/sort comparator or alternate JSON key semantics.
            func equal(_ a: JSONKey,_ c: JSONKey) throws -> Bool {
                var x = a.string.utf8.makeIterator(), y = c.string.utf8.makeIterator()
                while true { try check(); let l = x.next(), r = y.next(); if l != r { return false }; if l == nil { return true } }
            }
            func unique(_ key: JSONKey,_ prior: [JSONKey]) throws {
                for candidate in prior { if try equal(key,candidate) { throw fail() } }
            }
            var names: [JSONKey] = []
            for request in plan.bindings {
                try check(); _ = try text(request.name,cap:limits[.bindingNameUTF8Bytes]!); try unique(request.name,names); names.append(request.name)
                func id(_ key: JSONKey) throws { _ = try text(key,cap:identifierCap) }
                func count(_ value: UInt64, page: Bool = false) throws {
                    guard Int(exactly:value) != nil, !page || value > 0 else { throw fail() }
                    guard value <= limits[.recordsPerBinding]!, value <= limits[.totalRecords]! else { throw fail(.exposureLimitExceeded) }
                }
                switch request.selection {
                case .value(let collection,let path):
                    try id(collection.exact)
                    guard UInt64(path.segments.count) <= depthCap else { throw fail(.exposureLimitExceeded) }
                    var encoded: UInt64 = 8
                    guard encoded <= pathCap else { throw fail(.exposureLimitExceeded) }
                    for segment in path.segments {
                        try check(); encoded = try add(encoded,9)
                        guard encoded <= pathCap else { throw fail(.exposureLimitExceeded) }
                        switch segment {
                        case .property(let key): encoded = try add(encoded,text(key,cap:pathCap-encoded,nonempty:false))
                        case .index(let index): guard Int(exactly:index) != nil else { throw fail() }
                        }
                    }
                case .entry(let collection,let entry): try id(collection.exact); try id(entry.exact)
                case .completeRecords(let collection,let maximum): try id(collection.exact); try count(maximum)
                case .completeView(let view,let maximum): try id(view.exact); try count(maximum)
                case .recordPage(let collection,let n,let token):
                    try id(collection.exact); try count(n,page:true)
                    // No SCCC parser/checksum or compatible read-scope owner exists
                    // yet. Header-shaped fixtures cannot supply that authority.
                    guard token == nil else { throw fail(.dependencyUnavailable) }
                case .viewPage(let view,let n,let token):
                    try id(view.exact); try count(n,page:true)
                    guard token == nil else { throw fail(.dependencyUnavailable) }
                }
                var representationNames: [JSONKey] = []
                for representation in request.representations {
                    try check(); try id(representation.name.exact)
                    try unique(representation.name.exact,representationNames); representationNames.append(representation.name.exact)
                }
            }
            try check()
            return .init(plan:plan,budget:b,bytes:bytes,region:region)
        } catch {
            b.close()
            if let f = error as? ContentFailure { throw b.forward(f) }
            // Trusted debug checkpoints are not exposed to public callers.
            throw b.observe(.upstreamFailure,phase:.admission)
        }
    }
}
