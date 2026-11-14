import ContentCollectionsCore
import JSON

/// Borrowed stage declarations. This helper does not resolve typed plan
/// references or establish that these are the complete execution graph.
package struct _ContentPlanStageNode: Sendable {
    package let id: JSONKey
    package let dependencies: [JSONKey]
    package init(id: JSONKey, dependencies: [JSONKey]) {
        self.id = id; self.dependencies = dependencies
    }
}

/// A finite scheduling observation, not an admitted plan or plan revision.
/// The retained result is bound to the ledger which admitted its backing.
package final class _ContentPlanStageSchedule: Sendable {
    private let order: [JSONKey]
    private let region: _ContentResidentRegion
    private init(order: [JSONKey], region: _ContentResidentRegion) {
        self.order = order; self.region = region
    }
    package var count: Int { order.count }
    /// The buffer is a synchronous borrow; any independently retained copy
    /// must be separately admitted by its receiving owner.
    package func withBorrowedOrder(_ body: (UnsafeBufferPointer<JSONKey>) throws -> Void) rethrows {
        try order.withUnsafeBufferPointer(body)
    }

    package static func build(_ nodes: [_ContentPlanStageNode], budget: _ContentBudgetLedger) throws -> Self {
        try build(nodes, budget: budget, checkpoint: nil)
    }

    #if DEBUG
    package static func _buildForTest(_ nodes: [_ContentPlanStageNode], budget: _ContentBudgetLedger,
                                      checkpoint: @escaping () -> Void) throws -> Self {
        try build(nodes, budget: budget, checkpoint: checkpoint)
    }
    #endif

    private static func build(_ nodes: [_ContentPlanStageNode], budget: _ContentBudgetLedger,
                              checkpoint: (() -> Void)?) throws -> Self {
        func work() throws {
            try budget.checkCancellation(); try budget.charge(.workUnits, amount: 1)
            checkpoint?(); try budget.checkCancellation()
        }
        func add(_ a: UInt64, _ b: UInt64) throws -> UInt64 {
            let (v, overflow) = a.addingReportingOverflow(b)
            guard !overflow, Int(exactly: v) != nil else { throw budget.observe(.counterOverflow, phase: .admission) }
            return v
        }
        func multiply(_ a: UInt64, _ b: UInt64) throws -> UInt64 {
            let (v, overflow) = a.multipliedReportingOverflow(by: b)
            guard !overflow, Int(exactly: v) != nil else { throw budget.observe(.counterOverflow, phase: .admission) }
            return v
        }
        func compare(_ a: JSONKey, _ b: JSONKey) throws -> Int {
            var left = a.string.utf8.makeIterator(), right = b.string.utf8.makeIterator()
            while true {
                try work()
                let x = left.next(), y = right.next()
                switch (x,y) {
                case (nil,nil): return 0
                case (nil,_): return -1
                case (_,nil): return 1
                case let (x?,y?): if x != y { return x < y ? -1 : 1 }
                }
            }
        }
        do {
            try work()
            // S13 authoring profile limits apply even if an ancestor is wider.
            guard nodes.count <= 65_536 else { throw budget.observe(.limitExceeded, phase: .admission) }
            try budget.charge(.stages, amount: UInt64(nodes.count))
            let nameCap = min(256, budget.snapshot().caps[.logicalIdentifierUTF8Bytes, default: 0])
            var keyBytes: UInt64 = 0, edgeCount: UInt64 = 0
            func inspect(_ key: JSONKey) throws {
                var length: UInt64 = 0
                for _ in key.string.utf8 {
                    try work(); length = try add(length, 1)
                    guard length <= nameCap else { throw budget.observe(.limitExceeded, phase: .admission) }
                }
                guard length > 0 else { throw budget.observe(.invalidAuthoredPlan, phase: .admission) }
                keyBytes = try add(keyBytes, length)
            }
            for node in nodes {
                try work(); try inspect(node.id)
                edgeCount = try add(edgeCount, UInt64(node.dependencies.count))
                guard edgeCount <= 262_144 else { throw budget.observe(.limitExceeded, phase: .admission) }
                for dependency in node.dependencies { try inspect(dependency) }
            }
            let count = UInt64(nodes.count)
            // Reserve all graph scratch and the returned IDs before allocation.
            // The estimates deliberately include array and per-item overhead.
            let scratchBytes = try add(4096, add(multiply(count, 128), multiply(edgeCount, 16)))
            let resultBytes = try add(512, add(multiply(count, 64), keyBytes))
            let scratch = try _ContentResidentRegion.admit(bytes: scratchBytes, lifetime: .init(onRelease: {}), budget: budget)
            let resultRegion = try _ContentResidentRegion.admit(bytes: resultBytes, lifetime: .init(onRelease: {}), budget: budget)
            var edges: [[Int]] = []; edges.reserveCapacity(nodes.count)
            for i in nodes.indices {
                try work()
                for j in 0..<i {
                    if try compare(nodes[i].id, nodes[j].id) == 0 { throw budget.observe(.duplicatePlanName, phase: .admission) }
                }
                var resolved: [Int] = []; resolved.reserveCapacity(nodes[i].dependencies.count)
                for dependency in nodes[i].dependencies {
                    var index: Int?
                    for j in nodes.indices {
                        if try compare(dependency, nodes[j].id) == 0 { index = j; break }
                    }
                    guard let index else { throw budget.observe(.unresolvedPlanReference, phase: .admission) }
                    resolved.append(index)
                }
                edges.append(resolved)
            }
            var emitted = Array(repeating: false, count: nodes.count)
            var order: [JSONKey] = []; order.reserveCapacity(nodes.count)
            while order.count < nodes.count {
                var best: Int?
                for i in nodes.indices {
                    try work()
                    if emitted[i] { continue }
                    var ready = true
                    for dependency in edges[i] {
                        try work()
                        if !emitted[dependency] { ready = false; break }
                    }
                    if ready {
                        if let prior = best {
                            if try compare(nodes[i].id, nodes[prior].id) < 0 { best = i }
                        } else { best = i }
                    }
                }
                guard let selected = best else { throw budget.observe(.planDependencyCycle, phase: .admission) }
                emitted[selected] = true; order.append(nodes[selected].id)
            }
            try scratch.check(budget: budget); try resultRegion.check(budget: budget); try budget.checkCancellation()
            return .init(order: order, region: resultRegion)
        } catch let failure as ContentFailure { throw budget.forward(failure) }
        catch let failure as ContentBudgetFailure { throw budget.forward(failure.failure) }
        catch is CancellationError { throw budget.observe(.cancelled, phase: .admission) }
        catch { throw budget.observe(.upstreamFailure, phase: .admission) }
    }
}
