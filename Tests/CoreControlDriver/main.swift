import ContentCollectionsCore
import JSON

// Privileged same-package driver of the actual optimized root module. This is
// deliberately separate from both Swift Testing and the ordinary public client.
enum DriverFailure: Error { case assertion(String) }
func require(_ condition: Bool, _ id: String) throws {
    if !condition { throw DriverFailure.assertion(id) }
}
func root(_ caps: [ContentBudgetMetric:UInt64] = [:], quantum: UInt64 = 1024) throws -> _ContentBudgetLedger {
    var values = ContentOperationalPolicy.defaults(for:.build).caps
    for (key,value) in caps { values[key] = value }
    return _ContentBudgetLedger(policy:try .init(caps:values,deadlineMilliseconds:300000,cancellationQuantum:quantum),phase:.reading)
}
func refused(_ body: () throws -> Void) -> ContentFailure? {
    do { try body(); return nil } catch { return error as? ContentFailure }
}
@main struct CoreControlDriver {
    static func main() async throws {
        var reached = 0
        func passed(_ id: String) { print(id); reached += 1 }
        for metric in [ContentBudgetMetric.workUnits,.operations,.retainedBytes] {
            let b=try root([metric:0])
            try require(refused {_ = try b.child([:])}?.code == .limitExceeded,"zero")
            try require(b.snapshot().spent.isEmpty && b.snapshot().live.isEmpty,"zeroAtomic")
        }
        passed("M0_OPT_001_zeroAtomic")
        let exact=try root([.workUnits:1,.operations:1,.retainedBytes:8192])
        var child:_ContentBudgetLedger?=try exact.child([:])
        try require(exact.snapshot().live[.retainedBytes] == 8192 && child!.snapshot().live[.retainedBytes] == 8192,"exact")
        child=nil
        try require(exact.snapshot().live[.retainedBytes] == 0 && exact.snapshot().spent[.workUnits] == 1,"releaseIrreversible")
        passed("M0_OPT_002_exactAndRelease")
        let deep=try root();var tip:_ContentBudgetLedger?=deep
        for _ in 1..<128 {tip=try tip!.child([:])}
        try require(refused {_ = try tip!.child([:])}?.code == .limitExceeded,"depth")
        try require(deep.snapshot().live[.retainedBytes] == 1040384,"deepLive")
        tip=nil;try require(deep.snapshot().live[.retainedBytes] == 0,"deepRelease")
        passed("M0_OPT_003_boundedAncestry")
        let concurrent=try root([.retainedBytes:32768])
        var owners=await withTaskGroup(of:_ContentBudgetLedger?.self,returning:[_ContentBudgetLedger].self) {group in
            for _ in 0..<8 {group.addTask {try? concurrent.child([:])}}
            var result:[_ContentBudgetLedger]=[]
            for await value in group {if let value {result.append(value)}}
            return result
        }
        try require(concurrent.snapshot().spent[.operations] == 4 && concurrent.snapshot().peaks[.retainedBytes] == 32768,"concurrentAdmission")
        try require(concurrent.snapshot().live[.retainedBytes] == UInt64(owners.count)*8192,"concurrentLifetime")
        owners.removeAll();try require(concurrent.snapshot().live[.retainedBytes] == 0,"concurrentRelease")
        passed("M0_OPT_004_concurrentAdmission")
        let retained=try root();var lease:ContentBudgetLease?
        do {let c=try retained.child([:]);lease=try c.reserve(.retainedBytes,amount:12);c.close()}
        retained.close();try require(retained.snapshot().live[.retainedBytes] == 8204,"retainedAfterClose")
        lease!.release();try require(retained.snapshot().live[.retainedBytes] == 8192,"controllerStillOwned")
        lease=nil;try require(retained.snapshot().live[.retainedBytes] == 0,"finalOwnerRelease")
        passed("M0_OPT_005_retainedAncestry")
        let q=try root(quantum:17),narrow=try q.child([:],cancellationQuantum:3)
        let allowance=try narrow.beginAllowance([.workUnits:10000,.numericWorkUnits:4096])
        var options=JSONLimits.balanced;options[.retainedBytes]=65536;options[.cancellationQuantum]=3;options[.workUnits]=10000;options[.numericWorkUnits]=4096
        let value=try allowance.parseJSON(Array("12345678901234567890".utf8),limits:options)
        let report=try JSONParser(options:.init(limits:options)).parseWithReport(Array("12345678901234567890".utf8))
        try require(narrow.snapshot().cancellationQuantum == 3 && value.value == report.result,"effectiveQuantum")
        try require(narrow.snapshot().spent[.workUnits] == report.statistics[.workUnits],"actualReport")
        value.retention.release();passed("M0_OPT_006_quantumAndActualReport")
        let failure=try root(quantum:1),failed=try failure.beginAllowance([.workUnits:1000,.numericWorkUnits:1000])
        try require(refused {_ = try failed.parseJSON(Array("{".utf8),limits:options)}?.code == .sourceDataRejected,"failedCall")
        try require(failure.snapshot().spent[.workUnits] == 1000 && failure.snapshot().pending[.workUnits] == 0,"fullDebit")
        passed("M0_OPT_007_failedFullDebit")
        let cleanup=try narrow.beginCleanup()
        try require(cleanup.snapshot().cancellationQuantum == 3,"cleanupQuantum")
        try require(cleanup.finish(.completed,pendingNative:false) == .completed,"cleanupFinish")
        passed("M0_OPT_008_cleanupQuantum")
        let handoff=try root(),token=try handoff.reserve(.retainedBytes,amount:128)
        var resident:_ContentRetainedLease?=try token.transferToResident(minimumBytes:128,budget:handoff)
        token.release();handoff.close()
        try require(handoff.snapshot().live[.retainedBytes] == 128,"transferredAlias")
        withExtendedLifetime(resident){};resident=nil
        try require(handoff.snapshot().live[.retainedBytes] == 0,"transferredFinalOwner")
        passed("F04_OPT_001_exclusiveHandoff")
        let donor=try root(),receiver=try root(),foreign=try donor.reserve(.retainedBytes,amount:128)
        try require(refused {_ = try foreign.transferToResident(minimumBytes:128,budget:receiver)}?.code == .accountingFailure,"foreignLease")
        try require(donor.snapshot().primary == nil,"foreignDonorHealth")
        foreign.release()
        passed("F04_OPT_002_foreignLease")
        let recordBudget=try root(),call=try recordBudget.beginAllowance([.workUnits:10000,.numericWorkUnits:4096])
        var recordOptions=JSONLimits.balanced;recordOptions[.retainedBytes]=65536
        let parsed=try call.parseJSON(Array("null".utf8),limits:recordOptions)
        let revision=try ContentRevisionID(verifiedBytes:Array(repeating:1,count:32))
        var record:ContentArtifactRecord?=try .init(verifiedRevision:revision,blobID:.init(verifiedBytes:Array(repeating:2,count:32)),kind:.exactRoot,format:"sccv-1",byteLength:0,context:parsed.value,dependencies:[],retention:parsed.retention,lifetime:.init(onRelease:{}),budget:recordBudget)
        parsed.retention.release();recordBudget.close()
        try require(record?.context == .null && recordBudget.snapshot().live[.retainedBytes] == 65536,"recordOwner")
        withExtendedLifetime(record){};record=nil
        try require(recordBudget.snapshot().live[.retainedBytes] == 0,"recordFinalOwner")
        passed("F04_OPT_003_actualContextRetention")
        try require(reached == 11,"nonemptyDiscovery")
        print("M0_OPT_TOTAL 11 profile=\(q.snapshot().accountingProfile)")
    }
}
