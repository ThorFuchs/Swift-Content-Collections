import ContentCollectionsCore

private func ledger(_ restrictions: [ContentBudgetMetric:UInt64] = [:], quantum: UInt64 = 7) throws -> _ContentBudgetLedger {
    var caps = ContentOperationalPolicy.defaults(for:.build).caps
    for (metric,value) in restrictions { caps[metric] = value }
    return .init(policy:try .init(caps:caps,deadlineMilliseconds:300000,cancellationQuantum:quantum),phase:.representation)
}
private func append(_ bytes: [UInt8], to owner: _ContentHTMLBoundedOutput) throws {
    try bytes.withUnsafeBufferPointer { try owner.append($0) }
}
private func require(_ condition: @autoclosure () -> Bool, _ name: String) {
    if !condition() { fatalError(name) }
}

@main struct HTMLOutputOwnerProbe {
    static func main() throws {
        do {
            let budget = try ledger()
            var owner: _ContentHTMLBoundedOutput? = try .init(limit:5,budget:budget)
            try append(Array("hello".utf8),to:owner!)
            var result: _ContentHTMLSerializedBytes? = try owner!.finish()
            require(result!.withBytes { Array($0) } == Array("hello".utf8),"bytes")
            require(budget.snapshot().spent[.outputBytes,default:0] == 5,"output debit")
            require(budget.snapshot().live[.retainedBytes,default:0] == 133,"live reservation")
            budget.close(); owner = nil
            require(result!.withBytes { Array($0) } == Array("hello".utf8),"retained after close")
            require(budget.snapshot().live[.retainedBytes,default:0] == 133,"retained lease")
            result = nil; require(budget.snapshot().live[.retainedBytes,default:0] == 0,"released lease")
            print("HTML_OWNER_001 real ledger output and retained lifetime")
        }
        do {
            let budget = try ledger([.retainedBytes:127])
            do { _ = try _ContentHTMLBoundedOutput(limit:0,budget:budget); fatalError("underreservation") }
            catch let failure as ContentFailure { require(failure.code == .limitExceeded,"retained failure") }
            require(budget.snapshot().live[.retainedBytes,default:0] == 0,"no retained allocation")
            let exact = try ledger([.retainedBytes:128])
            let owner = try _ContentHTMLBoundedOutput(limit:0,budget:exact)
            try append([],to:owner); let value = try owner.finish()
            require(value.count == 0 && exact.snapshot().live[.retainedBytes,default:0] == 128,"zero exact")
            print("HTML_OWNER_002 zero and inclusive retained bounds")
        }
        do {
            let budget = try ledger([.outputBytes:3])
            let owner = try _ContentHTMLBoundedOutput(limit:8,budget:budget)
            var sequence: UInt64?
            do { try append([1,2,3,4],to:owner); fatalError("output cap") }
            catch let failure as ContentFailure { require(failure.code == .limitExceeded,"output limit"); sequence = failure.sequence }
            do { _ = try owner.finish(); fatalError("failed result") }
            catch let failure as ContentFailure { require(failure.sequence == sequence,"first cause") }
            require(budget.snapshot().spent[.outputBytes,default:0] == 0,"atomic charge")
            print("HTML_OWNER_003 ancestor output cap and first cause")
        }
        do {
            let budget = try ledger(), owner = try _ContentHTMLBoundedOutput(limit:30,budget:budget)
            var checks = 0
            owner._setCheckpointHook {
                checks += 1
                if checks == 3 { _ = budget.observe(.cancelled,phase:.representation,signal:.sigterm) }
            }
            do { try append(Array(repeating:65,count:30),to:owner); fatalError("cancelled output") }
            catch let failure as ContentFailure { require(failure.code == .cancelled && failure.signal == .sigterm,"signal") }
            require(checks == 3 && budget.snapshot().spent[.outputBytes,default:0] == 30,"full attempted debit")
            do { _ = try owner.finish(); fatalError("cancelled finish") }
            catch let failure as ContentFailure { require(failure.code == .cancelled && failure.signal == .sigterm,"retained signal") }
            print("HTML_OWNER_004 quantum cancellation and full debit")
        }
        do {
            let root = try ledger([.retainedBytes:16516])
            let one = try root.child([:]), two = try root.child([:])
            let first = try _ContentHTMLBoundedOutput(limit:4,budget:one)
            require(root.snapshot().live[.retainedBytes,default:0] == 16516,"ancestor exact")
            do { _ = try _ContentHTMLBoundedOutput(limit:1,budget:two); fatalError("sibling overadmission") }
            catch let failure as ContentFailure { require(failure.code == .limitExceeded,"sibling limit") }
            require(root.snapshot().primary?.code == .limitExceeded,"ancestor failure")
            withExtendedLifetime(first) {}
            print("HTML_OWNER_005 sibling atomicity")
        }
    }
}
