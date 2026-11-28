import JSON

/// The declared reference remains authoritative for target and nullability.
struct ReferenceBindingPlan: Sendable {
    let binding: ContentReferenceBinding
    let reference: ContentReference
    let arrayPointer: String?
}

func referenceBindingPlans(_ definition: ContentMaterializationDefinition,
                           source: ContentCollectionDefinition) throws -> [ReferenceBindingPlan] {
    try definition.bindings.map { binding in
        guard let pattern = ReferencePattern(binding.pattern),
              let reference = source.references.first(where: { ReferencePattern($0.pattern)?.segments == pattern.segments }) else {
            throw ContentError(.configuration, "binding does not select a declared source reference", collection: definition.name)
        }
        let arrayPointer: String?
        if case .any? = pattern.segments.last {
            let parts = pattern.segments.dropLast().compactMap { segment -> String? in
                guard case .key(let key) = segment else { return nil }
                return ContentPointer.escape(key.string)
            }
            arrayPointer = parts.isEmpty ? "" : "/" + parts.joined(separator: "/")
        } else {
            arrayPointer = nil
        }
        return ReferenceBindingPlan(binding: binding, reference: reference, arrayPointer: arrayPointer)
    }
}

/// Resolve exact native values from the validated base indexes. Counters charge occurrences,
/// including repeated IDs and null elements, before arrays are allocated or appended.
/// The internal checkpoint parameter allows a deterministic cancellation witness.
func resolveReferenceBindings(_ plans: [ReferenceBindingPlan], entry: ContentEntry,
                              targets: [String: ContentRecords], output: String,
                              limits: ContentMaterializationLimits, totalItems: inout UInt64,
                              checkpoint: () throws -> Void = { try Task.checkCancellation() }) throws -> [String: JSON] {
    var entryItems: UInt64 = 0
    var result: [String: JSON] = [:]
    result.reserveCapacity(plans.count)
    func charge(_ amount: UInt64, pointer: String) throws {
        let (nextEntry, entryOverflow) = entryItems.addingReportingOverflow(amount)
        let (nextTotal, totalOverflow) = totalItems.addingReportingOverflow(amount)
        guard !entryOverflow, nextEntry <= limits.maxReferenceItemsPerEntry else {
            throw ContentError(.limitExceeded, "binding occurrences exceed maxReferenceItemsPerEntry", collection: output,
                               location: entry.location, pointer: pointer)
        }
        guard !totalOverflow, nextTotal <= limits.maxReferenceItems else {
            throw ContentError(.limitExceeded, "binding occurrences exceed maxReferenceItems", collection: output,
                               location: entry.location, pointer: pointer)
        }
        entryItems = nextEntry; totalItems = nextTotal
    }
    for plan in plans {
        try checkpoint()
        let pointer = plan.arrayPointer ?? plan.binding.pattern
        let presence = try ContentPointer.lookup(pointer, in: entry.data, collection: output, location: entry.location)
        guard let target = targets[plan.reference.collection] else {
            throw ContentError(.configuration, "binding target is unavailable", collection: output, location: entry.location)
        }
        func resolve(_ value: JSON) throws -> JSON {
            if case .null = value {
                guard plan.reference.nullable else {
                    throw ContentError(.invalidReference, "binding reference does not allow null", collection: output,
                                       location: entry.location, pointer: plan.binding.pattern)
                }
                return .null
            }
            guard let id = idText(of: value) else {
                throw ContentError(.invalidReference, "binding reference must be a string or integer ID", collection: output,
                                   location: entry.location, pointer: plan.binding.pattern)
            }
            guard let item = target[id: id] else {
                throw ContentError(.danglingReference, "binding reference target is absent", collection: output,
                                   location: entry.location, pointer: plan.binding.pattern)
            }
            return item.data
        }
        switch presence {
        case .absent:
            switch plan.binding.missing {
            case .null: result[plan.binding.name] = .null
            case .error:
                throw ContentError(.materialization, "binding '\(LoadRunExcerpt.text(plan.binding.name))' refers to a missing field", collection: output,
                                   location: entry.location, pointer: plan.binding.pattern)
            }
        case .null:
            guard plan.arrayPointer == nil else {
                throw ContentError(.invalidReference, "binding reference array is null", collection: output,
                                   location: entry.location, pointer: plan.binding.pattern)
            }
            try charge(1, pointer: plan.binding.pattern)
            result[plan.binding.name] = try resolve(.null)
        case .value(let value):
            if plan.arrayPointer != nil {
                guard case .array(let items) = value else {
                    throw ContentError(.invalidReference, "binding reference must be an array", collection: output,
                                       location: entry.location, pointer: plan.binding.pattern)
                }
                try charge(UInt64(items.count), pointer: plan.binding.pattern)
                var values: [JSON] = []
                values.reserveCapacity(items.count)
                for (index, item) in items.enumerated() {
                    if index % 1024 == 0 { try checkpoint() }
                    values.append(try resolve(item))
                }
                result[plan.binding.name] = .array(values)
            } else {
                try charge(1, pointer: plan.binding.pattern)
                result[plan.binding.name] = try resolve(value)
            }
        }
    }
    try checkpoint()
    return result
}
