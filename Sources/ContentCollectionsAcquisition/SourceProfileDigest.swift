import ContentCollectionsCore
import _ContentDigestSupport

/// A local profile-definition fingerprint, not a persistent artifact revision,
/// executable attestation, source receipt, or authority to open a provider.
package enum _ContentSourceProfileDigest {
    package static func hash(descriptor: StaticString, budget: _ContentBudgetLedger) throws -> [UInt8] {
        guard descriptor.utf8CodeUnitCount <= 512 else { throw budget.observe(.invalidProfileConfiguration,phase:.admission) }
        let region = try _ContentResidentRegion.admit(bytes:1024,lifetime:.init(onRelease:{}),budget:budget)
        let bytes = Array(UnsafeBufferPointer(start:descriptor.utf8Start,count:descriptor.utf8CodeUnitCount))
        let count = UInt64(bytes.count), quantum = min(budget.cancellationQuantum,1024)
        let call = try budget.admitUnreportedCall(work:1024,numeric:nil,live:5152,minimumWork:1024,minimumLive:5152)
        defer { call.allowance.consumeRemaining(); call.retention.release() }
        let limits = try SCCDigestLimits(frameBytes:count+128,parts:1,labelBytes:64,chunkBytes:quantum)
        let digest = try SCCDigest(label:"scc.source-profile-definition.v1",partCount:1,limits:limits) { event in
            try budget.checkCancellation()
            switch event {
            case .bytes(let n): try budget.charge(.workUnits,amount:n)
            case .begin,.finalize,.result: try budget.charge(.operations,amount:1)
            }
        }
        try digest.beginPart(byteCount:count)
        for start in stride(from:0,to:bytes.count,by:Int(quantum)) {
            try digest.update(bytes[start..<min(start+Int(quantum),bytes.count)])
        }
        try digest.endPart(); let result = try digest.finalize()
        try region.check(budget:budget); try budget.checkCancellation(); return result
    }
}
