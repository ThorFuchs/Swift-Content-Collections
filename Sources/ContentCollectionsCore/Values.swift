import JSON

public enum ContentValueKind: String, Sendable { case null, boolean, number, string, array, object }

/// Shared synchronous ownership hook supplied by the pinning Storage owner.
package final class _ContentLifetime: Sendable {
    private let onRelease: @Sendable () -> Void
    package init(onRelease: @escaping @Sendable () -> Void) { self.onRelease = onRelease }
    deinit { onRelease() }
}
package struct _ContentNodeMetadata: Sendable {
    package let descriptor: ContentDescriptor
    package let facets: ContentSemanticFacets
    package let representations: [JSONKey: ContentRepresentationAvailability]
    package init(descriptor: ContentDescriptor, facets: ContentSemanticFacets = .init(),
                 representations: [JSONKey: ContentRepresentationAvailability] = [:]) {
        self.descriptor = descriptor; self.facets = facets; self.representations = representations
    }
}
private final class ValueRegion: Sendable {
    let metadata: [ContentValuePath: _ContentNodeMetadata]
    let ownership: _ContentResidentRegion
    init(metadata: [ContentValuePath: _ContentNodeMetadata], ownership: _ContentResidentRegion) {
        self.metadata = metadata; self.ownership = ownership
    }
}

/// A complete resident subtree. Child handles share immutable metadata and lifetime.
public struct ContentValue: Sendable {
    public let address: ContentValueAddress
    public let json: JSON
    private let region: ValueRegion
    public var kind: ContentValueKind {
        switch json {
        case .null: .null
        case .boolean: .boolean
        case .number: .number
        case .string: .string
        case .array: .array
        case .object: .object
        }
    }
    private var metadata: _ContentNodeMetadata { region.metadata[address.path]! }
    public var descriptor: ContentDescriptor { metadata.descriptor.retaining(region.ownership) }
    public var semanticFacets: ContentSemanticFacets { metadata.facets.retaining(region.ownership) }

    /// Owners supply already admitted JSON and complete verified side metadata. This
    /// checks coverage/addresses; it does not qualify schema/facets or mint a seal.
    package static func prepare(verifiedJSON: JSON, address: ContentValueAddress,
                                metadata: [ContentValuePath: _ContentNodeMetadata], retention: ContentBudgetLease,
                                generationLifetime: _ContentLifetime, budget: any ContentBudgetContext) throws -> Self {
        // Claim before traversing metadata or allocating validation scratch.
        // The owning preparer has already admitted the full JSON+semantics
        // region; this gate does not replace that producer's footprint bound.
        let ownership = try _ContentResidentRegion(lease: retention, lifetime: generationLifetime, budget: budget)
        var pending: [(JSON, ContentValuePath)] = [(verifiedJSON, address.path)]
        var visited: UInt64 = 0
        while let (value, path) = pending.popLast() {
            try budget.checkCancellation(); try budget.charge(.workUnits, amount: 1)
            guard let m = metadata[path], m.descriptor.id.generationID == address.generationID else {
                throw ContentFailure(code: .artifactIntegrityFailure, phase: .reading)
            }
            let owner = ContentValueAddress(generationID: address.generationID, collectionID: address.collectionID, path: path)
            guard m.facets.temporal.map({ $0.owner == owner }) ?? true,
                  m.facets.url.map({ $0.owner == owner }) ?? true else {
                throw ContentFailure(code: .artifactIntegrityFailure, phase: .reading)
            }
            for body in m.facets.bodies {
                try budget.charge(.workUnits, amount: 1); try budget.checkCancellation()
                guard body.owner == owner else { throw ContentFailure(code: .artifactIntegrityFailure, phase: .reading) }
            }
            for resource in m.facets.resources {
                try budget.charge(.workUnits, amount: 1); try budget.checkCancellation()
                guard resource.owner == owner else { throw ContentFailure(code: .artifactIntegrityFailure, phase: .reading) }
            }
            for (_, relation) in m.facets.references {
                try budget.charge(.workUnits, amount: 1); try budget.checkCancellation()
                if case .resolved(let reference) = relation, reference.source != owner {
                    throw ContentFailure(code: .artifactIntegrityFailure, phase: .reading)
                }
            }
            for (name, status) in m.representations {
                try budget.charge(.workUnits, amount: 1); try budget.checkCancellation()
                if case .qualified(let representation) = status {
                    guard representation.owner == owner, representation.name.exact == name else {
                        throw ContentFailure(code: .artifactIntegrityFailure, phase: .reading)
                    }
                }
                if case .optionalFailure(let failure) = status {
                    guard failure.code == .representationDataRejected || failure.code == .representationQualificationRejected else {
                        throw ContentFailure(code: .artifactIntegrityFailure, phase: .reading)
                    }
                }
            }
            let (next, overflow) = visited.addingReportingOverflow(1)
            guard !overflow else { throw ContentFailure(code: .counterOverflow, phase: .reading) }; visited = next
            switch value {
            case .object(let object):
                for member in object.reversed() {
                    try budget.charge(.workUnits, amount: 1); try budget.checkCancellation()
                    pending.append((member.value, path.appending(.property(member.key))))
                }
            case .array(let array):
                for i in array.indices.reversed() {
                    try budget.charge(.workUnits, amount: 1); try budget.checkCancellation()
                    pending.append((array[i], path.appending(.index(UInt64(i)))))
                }
            default: break
            }
        }
        guard visited == UInt64(metadata.count) else { throw ContentFailure(code: .artifactIntegrityFailure, phase: .reading) }
        try budget.checkCancellation()
        let region = ValueRegion(metadata: metadata, ownership: ownership)
        return .init(address: address, json: verifiedJSON, region: region)
    }
    private func child(_ json: JSON, segment: ContentPathSegment) -> Self {
        .init(address: .init(generationID: address.generationID, collectionID: address.collectionID,
                            path: address.path.appending(segment)), json: json, region: region)
    }
    public func member(_ key: JSONKey) throws -> ContentPresence<ContentValue> {
        guard case .object(let object) = json else { throw ContentFailure(code: .wrongValueKind, phase: .reading) }
        guard let value = object[key] else { return .missing }
        return .present(child(value, segment: .property(key)))
    }
    public func field(_ key: JSONKey) throws -> ContentPresence<ContentField> {
        switch try member(key) {
        case .missing: return .missing
        case .present(let value): return .present(ContentField(key: key, value: value))
        }
    }
    public func element(at index: UInt64) throws -> ContentPresence<ContentValue> {
        guard case .array(let array) = json else { throw ContentFailure(code: .wrongValueKind, phase: .reading) }
        guard let position = Int(exactly: index) else { throw ContentFailure(code: .readLimitExceeded, phase: .reading) }
        guard position < array.count else { return .missing }
        return .present(child(array[position], segment: .index(index)))
    }
    public func stringValue() throws -> String {
        guard case .string(let value) = json else { throw ContentFailure(code: .wrongValueKind, phase: .reading) }; return value
    }
    public func booleanValue() throws -> Bool {
        guard case .boolean(let value) = json else { throw ContentFailure(code: .wrongValueKind, phase: .reading) }; return value
    }
    public func numberValue() throws -> JSONNumber {
        guard case .number(let value) = json else { throw ContentFailure(code: .wrongValueKind, phase: .reading) }; return value
    }
    public func equalsJSON(_ other: ContentValue, limits: JSONLimits) throws -> Bool {
        try JSONComparison.equals(json, other.json, limits: limits)
    }
    public func representation(named name: JSONKey) throws -> ContentRepresentationAvailability {
        guard let status = metadata.representations[name] else { throw ContentFailure(code: .unknownRepresentation, phase: .reading) }
        if case .qualified(let representation) = status {
            return .qualified(representation.retaining(region.ownership))
        }
        return status
    }
}
public struct ContentField: Sendable {
    public let key: JSONKey
    public let value: ContentValue
    public var descriptor: ContentDescriptor { value.descriptor }
    public var address: ContentValueAddress { value.address }
    package init(key: JSONKey, value: ContentValue) { self.key = key; self.value = value }
}
public struct ContentEntry: Sendable {
    public let locator: ContentEntryLocator
    public let stableID: ContentEntryID?
    public let value: ContentValue
    package init(locator: ContentEntryLocator, stableID: ContentEntryID?, value: ContentValue) throws {
        guard value.kind == .object else { throw ContentFailure(code: .wrongValueKind, phase: .reading) }
        guard value.address.generationID == locator.generationID, value.address.collectionID == locator.collectionID,
              value.address.path.segments == [.index(locator.ordinal)] else {
            throw ContentFailure(code: .artifactIntegrityFailure, phase: .reading)
        }
        self.locator = locator; self.stableID = stableID; self.value = value
    }
}
public struct ContentViewItem: Sendable {
    public let viewOrdinal: UInt64
    public let reference: ContentViewEntryReference
    public let entry: ContentEntry
    package init(viewOrdinal: UInt64, reference: ContentViewEntryReference, entry: ContentEntry) throws {
        guard reference.locator == entry.locator, reference.stableTarget.map({ $0.entryID == entry.stableID }) ?? true else {
            throw ContentFailure(code: .artifactIntegrityFailure, phase: .reading)
        }
        self.viewOrdinal = viewOrdinal; self.reference = reference; self.entry = entry
    }
}
