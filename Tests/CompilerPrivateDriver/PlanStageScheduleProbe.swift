import ContentCollectionsCore
import JSON

private func ledger(_ restrictions: [ContentBudgetMetric: UInt64] = [:]) throws -> _ContentBudgetLedger {
    var caps = ContentOperationalPolicy.defaults(for: .admit).caps
    for (key, value) in restrictions { caps[key] = value }
    return .init(policy: try .init(caps: caps, deadlineMilliseconds: 300000, cancellationQuantum: 7), phase: .admission)
}
private func check(_ condition: @autoclosure () -> Bool, _ reason: String) {
    if !condition() { fatalError(reason) }
}
private func node(_ id: JSONKey, _ deps: [JSONKey] = []) -> _ContentPlanStageNode { .init(id: id, dependencies: deps) }
private func expectFailure(_ code: ContentFailureCode, budget: _ContentBudgetLedger, nodes: [_ContentPlanStageNode]) {
    do { _ = try _ContentPlanStageSchedule.build(nodes, budget: budget); fatalError("unexpected schedule") }
    catch let f as ContentFailure { check(f.code == code && budget.snapshot().primary?.sequence == f.sequence, "wrong failure") }
    catch { fatalError("wrong failure type") }
}

@main struct PlanStageScheduleProbe {
    static func main() throws {
        do {
            let budget = try ledger()
            let nodes = [node("a", ["z"]), node("z"), node("b"), node("é"), node("e\u{301}")]
            let first = try _ContentPlanStageSchedule.build(nodes, budget: budget)
            let second = try _ContentPlanStageSchedule.build(Array(nodes.reversed()), budget: budget)
            let expected = ["b", "e\u{301}", "z", "a", "é"].map { Array($0.utf8) }
            first.withBorrowedOrder { check($0.map { Array($0.string.utf8) } == expected, "topological byte order") }
            second.withBorrowedOrder { check($0.map { Array($0.string.utf8) } == expected, "declaration order") }
            print("PLAN_SCHEDULE_001 deterministic dynamic readiness and exact Unicode")
        }
        do {
            expectFailure(.duplicatePlanName, budget: try ledger(), nodes: [node("same"), node("same")])
            expectFailure(.unresolvedPlanReference, budget: try ledger(), nodes: [node("a", ["missing"])])
            expectFailure(.planDependencyCycle, budget: try ledger(), nodes: [node("a", ["b"]), node("b", ["a"])])
            expectFailure(.planDependencyCycle, budget: try ledger(), nodes: [node("a", ["a"])])
            print("PLAN_SCHEDULE_002 duplicate missing cyclic and self references")
        }
        do {
            let nodes = [node("b", ["a", "a"]), node("a")]
            let budget = try ledger()
            let actual = try _ContentPlanStageSchedule.build(nodes, budget: budget)
            actual.withBorrowedOrder { check($0.map(\.string) == ["a", "b"], "repeat dependency") }
            let empty = try _ContentPlanStageSchedule.build([], budget: try ledger())
            check(empty.count == 0, "empty graph")
            expectFailure(.invalidAuthoredPlan, budget: try ledger(), nodes: [node("")])
            expectFailure(.limitExceeded, budget: try ledger([.logicalIdentifierUTF8Bytes: 1]), nodes: [node("é")])
            print("PLAN_SCHEDULE_003 repeated edges empty graph and identifier bounds")
        }
        do {
            let nodes = [node("a"), node("b", ["a"])]
            let baseline = try ledger()
            var schedule: _ContentPlanStageSchedule? = try .build(nodes, budget: baseline)
            let peak = baseline.snapshot().peaks[.retainedBytes, default: 0]
            let live = baseline.snapshot().live[.retainedBytes, default: 0]
            check(peak > live && live > 0, "scratch release")
            baseline.close(); check(schedule!.count == 2 && baseline.snapshot().live[.retainedBytes] == live, "retained after close")
            schedule = nil; check(baseline.snapshot().live[.retainedBytes, default: 0] == 0, "release")
            let exact = try ledger([.retainedBytes: peak]); let exactResult = try _ContentPlanStageSchedule.build(nodes, budget: exact)
            check(exactResult.count == 2, "exact admission")
            let small = try ledger([.retainedBytes: peak - 1])
            expectFailure(.limitExceeded, budget: small, nodes: nodes)
            check(small.snapshot().live[.retainedBytes, default: 0] == 0, "no partial retention")
            print("PLAN_SCHEDULE_004 exact retained cap and result lifetime")
        }
        do {
            let parent = try ledger([.stages: 1]); let child = try parent.child([:])
            expectFailure(.limitExceeded, budget: child, nodes: [node("a"), node("b")])
            check(parent.snapshot().spent[.stages, default: 0] == 0 && parent.snapshot().primary?.code == .limitExceeded, "ancestor atomicity")
            let zero = try ledger([.workUnits: 0])
            expectFailure(.limitExceeded, budget: zero, nodes: [node("a")])
            print("PLAN_SCHEDULE_005 ancestor stage cap and zero work")
        }
        do {
            let budget = try ledger(); var calls = 0
            do {
                _ = try _ContentPlanStageSchedule._buildForTest([node("a"), node("b", ["a"])], budget: budget) {
                    calls += 1
                    if budget.snapshot().live[.retainedBytes, default: 0] > 0 { _ = budget.observe(.cancelled, phase: .admission, signal: .sigterm) }
                }
                fatalError("cancelled schedule escaped")
            } catch let failure as ContentFailure { check(failure.code == .cancelled && failure.signal == .sigterm, "cancel signal") }
            check(calls > 0 && budget.snapshot().live[.retainedBytes, default: 0] == 0, "cancel cleanup")
            print("PLAN_SCHEDULE_006 cancellation first cause and no result")
        }
        do {
            let wideName = try ledger([.logicalIdentifierUTF8Bytes: 512])
            expectFailure(.limitExceeded, budget: wideName, nodes: [node(JSONKey(String(repeating: "a", count: 257)))])
            let exact = try _ContentPlanStageSchedule.build([node(JSONKey(String(repeating: "a", count: 256)))], budget: try ledger())
            check(exact.count == 1, "exact name limit")
            expectFailure(.limitExceeded, budget: try ledger(), nodes: Array(repeating: node("a"), count: 65_537))
            let edges = Array(repeating: JSONKey("a"), count: 262_145)
            expectFailure(.limitExceeded, budget: try ledger(), nodes: [node("a", edges)])
            print("PLAN_SCHEDULE_007 fixed graph and name profile caps")
        }
    }
}
