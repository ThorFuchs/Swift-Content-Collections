import ContentCollectionsCore

/// A frozen host selection of owner-issued source registrations. This first
/// profile supports named configurations of one memory/JSON implementation.
/// A registry is configuration, never an I/O permit or source observation.
public struct ContentSourceRegistry: Sendable {
    /// Owner-issued pairing of the memory byte provider and JSON document
    /// decoder. A host name and revision are configuration claims, not proof
    /// of executable identity or an authorization grant.
    public struct Registration: Sendable, Hashable {
        fileprivate enum Kind: Sendable, Hashable { case memoryBytesJSONDocument }
        fileprivate let kind: Kind
        public let name: String
        public let configurationRevision: [UInt8]
        private let retainedRegion: _ContentResidentRegion?
        private static let providerFingerprint: [UInt8] = [0xa1,0x1e,0xc8,0x37,0xda,0x66,0x0c,0x43,0xeb,0xbe,0x4e,0xbe,0x4f,0xef,0x8f,0x9c,0x30,0xef,0x6e,0xc2,0x0d,0x28,0x4e,0xca,0xbd,0x8b,0x77,0x98,0x0a,0x97,0x6d,0xd2]
        private static let formatFingerprint: [UInt8] = [0xd8,0xfb,0xaf,0x39,0xa5,0x3b,0x3f,0x97,0x14,0xf2,0xaf,0x3e,0xfe,0x71,0xae,0x88,0x21,0x07,0xc3,0x39,0x46,0xac,0x50,0xd0,0x71,0x1a,0x69,0xc8,0x1a,0xaa,0x0f,0x01]
        private static let formatFingerprintJSON19: [UInt8] = [0x7a,0x88,0xb7,0x60,0x20,0xb3,0x1c,0x5d,0x7c,0xfc,0xcb,0x61,0xb2,0xe0,0x7d,0xcb,0xdd,0xd3,0xe6,0x66,0xd0,0xf8,0xb1,0x67,0x7b,0x93,0xab,0xcf,0x67,0xfb,0x3e,0xa9]
        private static var selectedFormatFingerprint: [UInt8] {
            _ContentJSONEngineProfile.selected == .legacy ? formatFingerprint : formatFingerprintJSON19
        }
        fileprivate init(kind: Kind, name: String, configurationRevision: [UInt8], retainedRegion: _ContentResidentRegion? = nil) {
            self.kind = kind; self.name = name; self.configurationRevision = configurationRevision; self.retainedRegion = retainedRegion
        }
        package func retaining(_ region: _ContentResidentRegion) -> Self {
            .init(kind:kind,name:name,configurationRevision:configurationRevision,retainedRegion:region)
        }
        package static var memoryBytesJSONDocument: Self {
            .init(kind:.memoryBytesJSONDocument,
                  name:_ContentJSONEngineProfile.selected == .legacy ? "memory-bytes-json-document-v1" : "memory-bytes-json-document-v2",
                  configurationRevision:selectedFormatFingerprint)
        }
        package static func memoryBytesJSONDocument(name: String, configurationRevision: [UInt8]) throws -> Self {
            let n = name.utf8.prefix(257).count
            guard n > 0, n <= 256, configurationRevision.count == 32 else {
                throw ContentFailure(code:.invalidProfileConfiguration,phase:.admission)
            }
            return .init(kind:.memoryBytesJSONDocument,name:name,configurationRevision:configurationRevision)
        }
        public var providerProfile: String { "memory-bytes-v1" }
        public var formatProfile: String { _ContentJSONEngineProfile.selected.sourceProfile }
        public var providerDefinitionFingerprint: [UInt8] { Self.providerFingerprint }
        public var formatDefinitionFingerprint: [UInt8] { Self.selectedFormatFingerprint }
        public static func == (lhs: Self, rhs: Self) -> Bool {
            lhs.kind == rhs.kind && lhs.name.utf8.elementsEqual(rhs.name.utf8) && lhs.configurationRevision == rhs.configurationRevision
        }
        public func hash(into hasher: inout Hasher) {
            hasher.combine(kind); for byte in name.utf8 { hasher.combine(byte) }
            hasher.combine(name.utf8.count); for byte in configurationRevision { hasher.combine(byte) }
        }
    }
    private let registrations: [Registration]
    /// At most 64 immutable configurations; duplicate exact name/revision
    /// identities are refused before any source or provider is opened.
    public init(registrations: [Registration]) throws {
        guard registrations.count <= 64 else { throw ContentFailure(code:.invalidProfileConfiguration,phase:.admission) }
        for i in registrations.indices {
            for j in registrations.indices where j < i {
                guard registrations[i] != registrations[j] else { throw ContentFailure(code:.invalidProfileConfiguration,phase:.admission) }
            }
        }
        self.registrations = registrations
    }
    public func contains(_ registration: Registration) -> Bool { registrations.contains(registration) }
    /// Operation-bound matching meters the exact spelling and revision instead
    /// of using Swift's canonical-equivalence String comparison.
    package func contains(_ wanted: Registration, budget: _ContentBudgetLedger) throws -> Bool {
        for candidate in registrations {
            var lhs = candidate.name.utf8.makeIterator(), rhs = wanted.name.utf8.makeIterator()
            var same = true
            while true {
                try budget.checkCancellation(); try budget.charge(.workUnits,amount:1)
                let a = lhs.next(), b = rhs.next()
                if a != b { same = false; break }
                if a == nil { break }
            }
            if !same || candidate.kind != wanted.kind { continue }
            for i in 0..<32 {
                try budget.checkCancellation(); try budget.charge(.workUnits,amount:1)
                if candidate.configurationRevision[i] != wanted.configurationRevision[i] { same = false; break }
            }
            if same { return true }
        }
        return false
    }
    /// Admit retained host configuration into the actual operation. Host setup
    /// is finite; operation ancestors still clamp every exact identifier.
    package func admit(budget: _ContentBudgetLedger) throws -> _ContentResidentRegion {
        let cap = budget.snapshot().caps[.logicalIdentifierUTF8Bytes]!
        var bytes: UInt64 = 512
        for registration in registrations {
            var count: UInt64 = 0
            for _ in registration.name.utf8 {
                try budget.checkCancellation(); try budget.charge(.workUnits,amount:1); count += 1
                guard count <= cap else {
                    throw budget.observe(.limitExceeded,phase:.admission,
                        resource:.init(metric:.logicalIdentifierUTF8Bytes,limit:cap,attempted:count,overflow:false))
                }
            }
            bytes += 512 + count * 4
        }
        return try _ContentResidentRegion.admit(bytes:bytes,lifetime:.init(onRelease:{}),budget:budget)
    }

    /// Pair the actual registered selection and its retained host region. A
    /// public configuration value alone is not an admitted selection.
    package func admitSelection(_ wanted: Registration, budget: _ContentBudgetLedger) throws -> _ContentAdmittedSourceRegistration {
        guard try contains(wanted,budget:budget) else { throw budget.observe(.incompatibleAdapterProfile,phase:.admission) }
        let region = try admit(budget:budget)
        try region.check(budget:budget); try budget.checkCancellation()
        return .init(registration:wanted,region:region,budget:budget)
    }
}

package final class _ContentAdmittedSourceRegistration: Sendable {
    private let registration: ContentSourceRegistry.Registration
    private let region: _ContentResidentRegion
    private let budget: _ContentBudgetLedger
    fileprivate init(registration: ContentSourceRegistry.Registration, region: _ContentResidentRegion, budget: _ContentBudgetLedger) {
        self.registration = registration; self.region = region; self.budget = budget
    }
    package func check(budget receiving: _ContentBudgetLedger) throws {
        guard receiving === budget else { throw receiving.observe(.evidenceMismatch,phase:.admission) }
        try region.check(budget:receiving); try receiving.checkCancellation()
    }
    package var retainedRegistration: ContentSourceRegistry.Registration { registration.retaining(region) }
    package func matches(_ wanted: ContentSourceRegistry.Registration, budget receiving: _ContentBudgetLedger) throws -> Bool {
        try check(budget:receiving)
        return try ContentSourceRegistry(registrations:[registration]).contains(wanted,budget:receiving)
    }
}
