import JSON

public enum ContentBudgetMetric: String, Sendable, CaseIterable {
    case workUnits
    case numericWorkUnits
    case operations
    case sourceBytes
    case networkIngressBytes
    case httpWireBytes
    case records
    case deliveredBytes
    case artifactBytesWritten
    case controlBytes
    case evidenceBytes
    case diagnosticBytes
    case outputBytes
    case visitedEntries
    case sources
    case stages
    case pages
    case reportItems
    case attempts
    case redirects
    case retainedBytes
    case stagingBytes
    case nativeWorkers
    case queuedOperations
    case storeConnections
    case openReadScopes
    case preparedHandles
    case valueDepth
    case persistedJSONKeyBytes
    case typedPathEncodedBytes
    case logicalIdentifierUTF8Bytes
    case physicalTableKeyBytes
    case coordinationRecordBytes
    case sqliteMinimumLimitLength
    case diagnosticObservations

    public enum Kind: Sendable { case cumulative, live, capacity }
    public var kind: Kind {
        switch self {
        case .workUnits, .numericWorkUnits, .operations, .sourceBytes, .networkIngressBytes, .httpWireBytes, .records, .deliveredBytes, .artifactBytesWritten, .controlBytes, .evidenceBytes, .diagnosticBytes, .outputBytes, .visitedEntries, .sources, .stages, .pages, .reportItems, .attempts, .redirects: return .cumulative
        case .retainedBytes, .stagingBytes, .nativeWorkers, .queuedOperations, .storeConnections, .openReadScopes, .preparedHandles: return .live
        case .valueDepth, .persistedJSONKeyBytes, .typedPathEncodedBytes, .logicalIdentifierUTF8Bytes, .physicalTableKeyBytes, .coordinationRecordBytes, .sqliteMinimumLimitLength, .diagnosticObservations: return .capacity
        }
    }
}

/// Trusted host port; implementations must linearize through one shared operation ledger.
public protocol ContentBudgetContext: Sendable {
    func charge(_ metric: ContentBudgetMetric, amount: UInt64) throws
    func reserve(_ metric: ContentBudgetMetric, amount: UInt64) throws -> ContentBudgetLease
    func checkCancellation() throws
    func scoped(_ caps: [ContentBudgetMetric: UInt64]) throws -> any ContentBudgetContext
    func beginAllowance(_ caps: [ContentBudgetMetric: UInt64]) throws -> ContentBudgetAllowance
    func snapshot() -> ContentBudgetSnapshot
}

public struct ContentOperationalPolicy: Sendable {
    public static let profile = "scc-operational-v1"
    public enum Root: String, Sendable, CaseIterable { case admit, build, read, hostRequest, export, maintenance, cleanup }
    public let caps: [ContentBudgetMetric: UInt64]
    public let root: Root?
    public let localProfiles: [JSONKey: ContentRevisionID]
    public let deadlineMilliseconds: UInt64
    public let cancellationQuantum: UInt64
    /// Ordinary host configuration. Admission does not make a capability attestation.
    public init(caps: [ContentBudgetMetric: UInt64], deadlineMilliseconds: UInt64, cancellationQuantum: UInt64 = 1024,
                root: Root? = nil, localProfiles: [JSONKey: ContentRevisionID] = [:]) throws {
        guard ContentBudgetMetric.allCases.allSatisfy({ caps[$0] != nil }),
              deadlineMilliseconds > 0, deadlineMilliseconds <= UInt64(Int64.max),
              (1...1024).contains(cancellationQuantum), caps[.valueDepth, default: 0] > 0,
              (1...128).contains(caps[.diagnosticObservations, default: 0]) else {
            throw ContentFailure(code: .invalidOperationalPolicy, phase: .admission)
        }
        for metric in ContentBudgetMetric.allCases where metric.kind != .cumulative {
            guard let amount = caps[metric], Int(exactly: amount) != nil else {
                throw ContentFailure(code: .invalidOperationalPolicy, phase: .admission)
            }
        }
        guard caps.values.allSatisfy({ $0 < UInt64.max }) else {
            throw ContentFailure(code: .invalidOperationalPolicy, phase: .admission)
        }
        guard localProfiles.keys.allSatisfy({ !$0.string.isEmpty && $0.string.utf8.count <= 256 }) else {
            throw ContentFailure(code: .invalidOperationalPolicy, phase: .admission)
        }
        self.caps = caps; self.deadlineMilliseconds = deadlineMilliseconds; self.cancellationQuantum = cancellationQuantum
        self.root = root; self.localProfiles = localProfiles
    }
    public func tightened(caps restrictions: [ContentBudgetMetric: UInt64] = [:], deadlineMilliseconds: UInt64? = nil,
                          cancellationQuantum: UInt64? = nil) throws -> Self {
        var effective = caps
        for (metric, cap) in restrictions { effective[metric] = min(cap, effective[metric]!) }
        return try .init(caps: effective, deadlineMilliseconds: min(deadlineMilliseconds ?? self.deadlineMilliseconds, self.deadlineMilliseconds),
                         cancellationQuantum: min(cancellationQuantum ?? self.cancellationQuantum, self.cancellationQuantum),
                         root: root, localProfiles: localProfiles)
    }
    public static func defaults(for root: Root) -> Self {
        // Exact S14 aggregate defaults. Local owner profiles remain additional bounds.
        switch root {
        case .admit:
            return try! .init(caps: [
                .workUnits: 100000000,
                .numericWorkUnits: 10000000,
                .operations: 100000,
                .sourceBytes: 0,
                .networkIngressBytes: 0,
                .httpWireBytes: 0,
                .records: 0,
                .deliveredBytes: 0,
                .artifactBytesWritten: 0,
                .controlBytes: 33554432,
                .evidenceBytes: 33554432,
                .diagnosticBytes: 65536,
                .outputBytes: 0,
                .visitedEntries: 0,
                .sources: 0,
                .stages: 65536,
                .pages: 0,
                .reportItems: 10000,
                .attempts: 0,
                .redirects: 0,
                .retainedBytes: 134217728,
                .stagingBytes: 0,
                .nativeWorkers: 4,
                .queuedOperations: 4,
                .storeConnections: 0,
                .openReadScopes: 0,
                .preparedHandles: 0,
                .valueDepth: 128,
                .persistedJSONKeyBytes: 1024,
                .typedPathEncodedBytes: 4096,
                .logicalIdentifierUTF8Bytes: 256,
                .physicalTableKeyBytes: 8192,
                .coordinationRecordBytes: 65536,
                .sqliteMinimumLimitLength: 262144,
                .diagnosticObservations: 128,
            ], deadlineMilliseconds: 300000, root: root)
        case .build:
            return try! .init(caps: [
                .workUnits: 1000000000,
                .numericWorkUnits: 100000000,
                .operations: 100000,
                .sourceBytes: 536870912,
                .networkIngressBytes: 671088640,
                .httpWireBytes: 603979776,
                .records: 1000000,
                .deliveredBytes: 268435456,
                .artifactBytesWritten: 1073741824,
                .controlBytes: 33554432,
                .evidenceBytes: 134217728,
                .diagnosticBytes: 65536,
                .outputBytes: 67108864,
                .visitedEntries: 524288,
                .sources: 256,
                .stages: 65536,
                .pages: 4096,
                .reportItems: 10000,
                .attempts: 4096,
                .redirects: 1024,
                .retainedBytes: 268435456,
                .stagingBytes: 1073741824,
                .nativeWorkers: 4,
                .queuedOperations: 4,
                .storeConnections: 4,
                .openReadScopes: 64,
                .preparedHandles: 1024,
                .valueDepth: 128,
                .persistedJSONKeyBytes: 1024,
                .typedPathEncodedBytes: 4096,
                .logicalIdentifierUTF8Bytes: 256,
                .physicalTableKeyBytes: 8192,
                .coordinationRecordBytes: 65536,
                .sqliteMinimumLimitLength: 262144,
                .diagnosticObservations: 128,
            ], deadlineMilliseconds: 300000, root: root)
        case .read:
            return try! .init(caps: [
                .workUnits: 100000000,
                .numericWorkUnits: 10000000,
                .operations: 100000,
                .sourceBytes: 0,
                .networkIngressBytes: 0,
                .httpWireBytes: 0,
                .records: 100000,
                .deliveredBytes: 268435456,
                .artifactBytesWritten: 0,
                .controlBytes: 33554432,
                .evidenceBytes: 33554432,
                .diagnosticBytes: 65536,
                .outputBytes: 67108864,
                .visitedEntries: 0,
                .sources: 0,
                .stages: 0,
                .pages: 1000,
                .reportItems: 10000,
                .attempts: 0,
                .redirects: 0,
                .retainedBytes: 134217728,
                .stagingBytes: 0,
                .nativeWorkers: 4,
                .queuedOperations: 4,
                .storeConnections: 4,
                .openReadScopes: 64,
                .preparedHandles: 1024,
                .valueDepth: 128,
                .persistedJSONKeyBytes: 1024,
                .typedPathEncodedBytes: 4096,
                .logicalIdentifierUTF8Bytes: 256,
                .physicalTableKeyBytes: 8192,
                .coordinationRecordBytes: 65536,
                .sqliteMinimumLimitLength: 262144,
                .diagnosticObservations: 128,
            ], deadlineMilliseconds: 300000, root: root)
        case .hostRequest:
            return try! .init(caps: [
                .workUnits: 100000000,
                .numericWorkUnits: 10000000,
                .operations: 100000,
                .sourceBytes: 0,
                .networkIngressBytes: 0,
                .httpWireBytes: 0,
                .records: 100000,
                .deliveredBytes: 268435456,
                .artifactBytesWritten: 0,
                .controlBytes: 33554432,
                .evidenceBytes: 33554432,
                .diagnosticBytes: 65536,
                .outputBytes: 67108864,
                .visitedEntries: 0,
                .sources: 0,
                .stages: 0,
                .pages: 1000,
                .reportItems: 10000,
                .attempts: 0,
                .redirects: 0,
                .retainedBytes: 268435456,
                .stagingBytes: 0,
                .nativeWorkers: 4,
                .queuedOperations: 4,
                .storeConnections: 4,
                .openReadScopes: 64,
                .preparedHandles: 1024,
                .valueDepth: 128,
                .persistedJSONKeyBytes: 1024,
                .typedPathEncodedBytes: 4096,
                .logicalIdentifierUTF8Bytes: 256,
                .physicalTableKeyBytes: 8192,
                .coordinationRecordBytes: 65536,
                .sqliteMinimumLimitLength: 262144,
                .diagnosticObservations: 128,
            ], deadlineMilliseconds: 300000, root: root)
        case .export:
            return try! .init(caps: [
                .workUnits: 100000000,
                .numericWorkUnits: 10000000,
                .operations: 100000,
                .sourceBytes: 0,
                .networkIngressBytes: 0,
                .httpWireBytes: 0,
                .records: 100000,
                .deliveredBytes: 268435456,
                .artifactBytesWritten: 0,
                .controlBytes: 33554432,
                .evidenceBytes: 33554432,
                .diagnosticBytes: 65536,
                .outputBytes: 67108864,
                .visitedEntries: 0,
                .sources: 0,
                .stages: 0,
                .pages: 1000,
                .reportItems: 10000,
                .attempts: 0,
                .redirects: 0,
                .retainedBytes: 134217728,
                .stagingBytes: 0,
                .nativeWorkers: 4,
                .queuedOperations: 4,
                .storeConnections: 4,
                .openReadScopes: 64,
                .preparedHandles: 1024,
                .valueDepth: 128,
                .persistedJSONKeyBytes: 1024,
                .typedPathEncodedBytes: 4096,
                .logicalIdentifierUTF8Bytes: 256,
                .physicalTableKeyBytes: 8192,
                .coordinationRecordBytes: 65536,
                .sqliteMinimumLimitLength: 262144,
                .diagnosticObservations: 128,
            ], deadlineMilliseconds: 300000, root: root)
        case .maintenance:
            return try! .init(caps: [
                .workUnits: 100000000,
                .numericWorkUnits: 10000000,
                .operations: 100000,
                .sourceBytes: 0,
                .networkIngressBytes: 0,
                .httpWireBytes: 0,
                .records: 0,
                .deliveredBytes: 268435456,
                .artifactBytesWritten: 268435456,
                .controlBytes: 33554432,
                .evidenceBytes: 33554432,
                .diagnosticBytes: 65536,
                .outputBytes: 0,
                .visitedEntries: 0,
                .sources: 0,
                .stages: 0,
                .pages: 1000,
                .reportItems: 10000,
                .attempts: 0,
                .redirects: 0,
                .retainedBytes: 134217728,
                .stagingBytes: 268435456,
                .nativeWorkers: 4,
                .queuedOperations: 4,
                .storeConnections: 4,
                .openReadScopes: 64,
                .preparedHandles: 1024,
                .valueDepth: 128,
                .persistedJSONKeyBytes: 1024,
                .typedPathEncodedBytes: 4096,
                .logicalIdentifierUTF8Bytes: 256,
                .physicalTableKeyBytes: 8192,
                .coordinationRecordBytes: 65536,
                .sqliteMinimumLimitLength: 262144,
                .diagnosticObservations: 128,
            ], deadlineMilliseconds: 300000, root: root)
        case .cleanup:
            return try! .init(caps: [
                .workUnits: 1000000,
                .numericWorkUnits: 0,
                .operations: 1024,
                .sourceBytes: 0,
                .networkIngressBytes: 0,
                .httpWireBytes: 0,
                .records: 0,
                .deliveredBytes: 0,
                .artifactBytesWritten: 0,
                .controlBytes: 0,
                .evidenceBytes: 65536,
                .diagnosticBytes: 65536,
                .outputBytes: 0,
                .visitedEntries: 0,
                .sources: 0,
                .stages: 0,
                .pages: 0,
                .reportItems: 128,
                .attempts: 0,
                .redirects: 0,
                .retainedBytes: 1048576,
                .stagingBytes: 0,
                .nativeWorkers: 0,
                .queuedOperations: 0,
                .storeConnections: 0,
                .openReadScopes: 0,
                .preparedHandles: 0,
                .valueDepth: 128,
                .persistedJSONKeyBytes: 1024,
                .typedPathEncodedBytes: 4096,
                .logicalIdentifierUTF8Bytes: 256,
                .physicalTableKeyBytes: 8192,
                .coordinationRecordBytes: 65536,
                .sqliteMinimumLimitLength: 262144,
                .diagnosticObservations: 128,
            ], deadlineMilliseconds: 2000, root: root)
        }
    }
}

public struct ContentBudgetSnapshot: Sendable {
    public enum ControlState: String, Sendable { case admitted, running, stopping, cleaning, quiescent, quarantined }
    public let spent: [ContentBudgetMetric: UInt64]
    public let pending: [ContentBudgetMetric: UInt64]
    public let live: [ContentBudgetMetric: UInt64]
    public let peaks: [ContentBudgetMetric: UInt64]
    public let primary: ContentFailure?
    public let secondary: [ContentFailure]
    public let droppedSecondaryCount: UInt64
    public let secondaryOverflow: Bool
    public let closed: Bool
    public let controlState: ControlState
    public let caps: [ContentBudgetMetric: UInt64]
    public let deadlineMilliseconds: UInt64
    /// Logical ledger/control allocation schedule; not a wire or RSS profile.
    public let accountingProfile: String
    /// Inherited minimum used by executing owners and their actual native options.
    public let cancellationQuantum: UInt64
}
