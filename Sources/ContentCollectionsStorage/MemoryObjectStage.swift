import ContentCollectionsCore

/// A finite, single-owner process-resident physical staging session. Stored
/// frames remain unqualified backend data; verification against an independently
/// owned anchor is mandatory. This is not a generation store, seal or pin.
package final class _SCCMemoryObjectStage: _SCCKStage, _SCCKFetch {
    private enum State: Equatable { case open, busy, finished, aborted }
    private let owner: _SCCKOwner
    private let maximumObjects: UInt64
    private let maximumBytes: UInt64
    private let indexLease: ContentBudgetLease
    private var entries: [_SCCKObject] = []
    private var storedBytes: UInt64 = 0
    private var state: State = .open

    package init(owner: _SCCKOwner, maximumObjects: UInt64, maximumBytes: UInt64) throws {
        self.owner = owner; self.maximumObjects = maximumObjects; self.maximumBytes = maximumBytes
        guard maximumObjects <= 4096, maximumBytes <= 33554432,
              let slots = Int(exactly: maximumObjects) else { throw owner.fail(.invalidProfileConfiguration) }
        try owner.invocation()
        let indexBytes = 512 + maximumObjects * 64 // maximumObjects <= 4096
        indexLease = try owner.budget.reserve(.retainedBytes, amount: indexBytes)
        entries.reserveCapacity(slots)
        try owner.budget.checkCancellation()
    }
    private func same(_ a: [UInt8], _ b: [UInt8]) throws -> Bool {
        guard a.count == b.count else { return false }
        for i in a.indices { try owner.work(1); if a[i] != b[i] { return false } }
        return true
    }
    private func run<T>(_ expected: State, _ body: () throws -> T) throws -> T {
        guard state == expected else { throw owner.fail(.preparationClosed) }
        state = .busy
        do {
            try owner.invocation(); let result = try body(); try owner.budget.checkCancellation()
            state = expected; return result
        } catch {
            if expected == .open { entries.removeAll(); storedBytes = 0; state = .aborted }
            else { state = .finished } // A failed read does not erase stored frames.
            throw owner.map(error)
        }
    }
    package func put(_ object: _SCCKObject) throws {
        try run(.open) {
            try owner.cap(UInt64(object.bytes.count), owner.limits.frameBytes)
            for old in entries {
                if try same(old.id.bytes, object.id.bytes) {
                    guard try same(old.bytes, object.bytes) else { throw owner.fail(.artifactIntegrityFailure) }
                    return
                }
            }
            guard UInt64(entries.count) < maximumObjects else { throw owner.fail(.storeCapacityExceeded) }
            let count = UInt64(object.bytes.count), next = try owner.add(storedBytes, count)
            guard next <= maximumBytes else { throw owner.fail(.storeCapacityExceeded) }
            let bytes = 256 + count * 2 // bounded above by the 65559-byte frame cap
            let lease = try owner.budget.reserve(.retainedBytes, amount: bytes)
            var copy: [UInt8] = []; copy.reserveCapacity(object.bytes.count)
            for start in stride(from: 0, to: object.bytes.count, by: Int(owner.quantum)) {
                let end = min(start + Int(owner.quantum), object.bytes.count)
                try owner.work(UInt64(end - start)); copy.append(contentsOf: object.bytes[start..<end])
            }
            try owner.budget.checkCancellation()
            entries.append(_SCCKObject(id: object.id, bytes: copy, lease: lease)); storedBytes = next
        }
    }
    package func finish() throws {
        try run(.open) { try owner.budget.checkCancellation() }
        state = .finished
    }
    package func abort() {
        guard state != .aborted else { return }
        entries.removeAll(); storedBytes = 0; state = .aborted
    }
    package func fetch(_ id: _SCCKID, maximumBytes: UInt64) throws -> _SCCKObject? {
        try run(.finished) {
            for object in entries {
                if try same(object.id.bytes, id.bytes) {
                    guard UInt64(object.bytes.count) <= maximumBytes else { throw owner.fail(.readLimitExceeded) }
                    return object
                }
            }
            return nil
        }
    }
}
