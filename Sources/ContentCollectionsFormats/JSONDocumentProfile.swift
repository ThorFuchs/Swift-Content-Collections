import ContentCollectionsCore
import ContentCollectionsAcquisition
import JSON

/// Local definition fingerprint for all actual public JSON limit fields. It is
/// configuration identity, not proof of the loaded binary or source integrity.
package enum _ContentJSONDocumentProfile {
    private static let definition: StaticString = "json-document-v1|Swift-JSON:1a0306d076a08c8c43281f91412a11cd744ff3f6|JSONValueSequence|singleDocument|all-public-limits-v2|numeric-and-quantum-ceilings"
    private static let effectiveDefinition: StaticString = "json-document-v1|Swift-JSON:1a0306d076a08c8c43281f91412a11cd744ff3f6|JSONValueSequence|singleDocument|all-public-limits|effective-observation"
    private static let definitionJSON19: StaticString = "json-document-v2|Swift-JSON:f2a0d12da7028edfbcb0cb307f19a921a3a12d03|JSONValueSequence|singleDocument|all-public-limits-v2|numeric-and-quantum-ceilings"
    private static let effectiveDefinitionJSON19: StaticString = "json-document-v2|Swift-JSON:f2a0d12da7028edfbcb0cb307f19a921a3a12d03|JSONValueSequence|singleDocument|all-public-limits|effective-observation"
    package static func revision(budget: _ContentBudgetLedger) throws -> [UInt8] {
        let limits = _ContentJSONDocumentDefinition.limits(work:8_000_000,numeric:4096,live:33_554_432,quantum:1024)
        return try revision(limits:limits,budget:budget)
    }
    package static func revision(limits: JSONLimits,budget: _ContentBudgetLedger) throws -> [UInt8] {
        try hash(limits:limits,scope:.definition,budget:budget)
    }
    package static func effectiveRevision(limits: JSONLimits,budget: _ContentBudgetLedger) throws -> [UInt8] {
        try hash(limits:limits,scope:.effective,budget:budget)
    }
    private static func hash(limits: JSONLimits,scope: _ContentSourceProfileDigest.OptionScope,
                             budget: _ContentBudgetLedger) throws -> [UInt8] {
        let region = try _ContentResidentRegion.admit(bytes:8192,lifetime:.init(onRelease:{}),budget:budget)
        var data: [UInt8] = []; data.reserveCapacity(8192)
        let metrics = JSONResourceMetric.allCases
        guard metrics.count <= 256 else { throw budget.observe(.invalidProfileConfiguration,phase:.admission) }
        for metric in metrics {
            try budget.checkCancellation(); try budget.charge(.workUnits,amount:1)
            let count = metric.rawValue.utf8.count
            guard count > 0, count <= 255, data.count + 1 + count + 8 <= 8192 else {
                throw budget.observe(.invalidProfileConfiguration,phase:.admission)
            }
            data.append(UInt8(count))
            for byte in metric.rawValue.utf8 { try budget.checkCancellation(); try budget.charge(.workUnits,amount:1); data.append(byte) }
            var value = limits[metric].bigEndian
            withUnsafeBytes(of:&value) { data.append(contentsOf:$0) }
        }
        let descriptor: StaticString
        switch (_ContentJSONEngineProfile.selected, scope) {
        case (.legacy,.definition): descriptor = definition
        case (.legacy,.effective): descriptor = effectiveDefinition
        case (.json19,.definition): descriptor = definitionJSON19
        case (.json19,.effective): descriptor = effectiveDefinitionJSON19
        }
        let revision = try _ContentSourceProfileDigest.hashOptions(descriptor:descriptor,detail:data,scope:scope,budget:budget)
        try region.check(budget:budget); try budget.checkCancellation(); return revision
    }
}
