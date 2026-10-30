import ContentCollectionsCore

/// Finite SCCC-1 bytes and checksum only. An independently supplied binding and
/// population are mandatory: neither the checksum nor this codec is a pin,
/// reader, authenticated catalog or accepted-generation authority.
package final class _SCCContinuationCodec {
    private let owner: _SCCKOwner
    package init(budget: _ContentBudgetLedger) throws { owner = try _SCCKOwner(budget: budget) }
    #if DEBUG
    package func _installProbe(_ probe: @escaping (_SCCKEvent) -> Void) { owner._probe = probe }
    #endif
    private var budget: _ContentBudgetLedger { owner.budget }
    private func invalid() -> ContentFailure { owner.fail(.continuationInvalid) }
    private func textCount(_ text: String) throws -> UInt64 {
        var count: UInt64 = 0
        let limit = budget.snapshot().caps[.logicalIdentifierUTF8Bytes]!
        for _ in text.utf8 {
            try owner.work(1); count = try owner.add(count, 1)
            guard count <= limit else { throw owner.fail(.limitExceeded) }
        }
        return count
    }
    private func shape(_ binding: _ContentPageBinding) throws -> (String, UInt8, String, UInt64, UInt64, UInt64) {
        let scope = binding.scopeID.exact.string
        let kind: UInt8, name: String
        switch binding.selection {
        case .catalog: kind = 0; name = ""
        case .records(let id): kind = 1; name = id.exact.string
        case .view(let id): kind = 2; name = id.exact.string
        }
        let scopeLength = try textCount(scope), nameLength = try textCount(name)
        // 6 header + two IDs + two T headers + kind + three digests + position + checksum.
        let total = try owner.add(try owner.add(191, scopeLength), nameLength)
        guard total <= 65536 else { throw owner.fail(.limitExceeded) }
        return (scope, kind, name, scopeLength, nameLength, total)
    }
    private func token(_ binding: _ContentPageBinding, position: UInt64, population: UInt64,
                       actual: [UInt8]?) throws -> ContentPageContinuation {
        do {
            try owner.invocation(); try budget.checkCancellation()
            guard position < population else { throw invalid() }
            let (scope, kind, name, scopeLength, nameLength, total) = try shape(binding)
            if let actual { guard UInt64(actual.count) == total else { throw invalid() } }
            // Covers the generated frame, borrowed input overlap, header/IDs and
            // retained binding. The resulting token keeps the transferred lease.
            let reserve = try owner.add(try owner.add(total * 2, scopeLength), try owner.add(nameLength, 1024))
            let lease = try budget.reserve(.retainedBytes, amount: reserve)
            var wire: [UInt8] = []; wire.reserveCapacity(Int(total))
            func append(_ bytes: some Sequence<UInt8>) throws {
                for b in bytes { try owner.work(1); wire.append(b) }
            }
            func integer(_ n: UInt64) throws {
                for shift in stride(from: 56, through: 0, by: -8) { try owner.work(1); wire.append(UInt8(truncatingIfNeeded: n >> shift)) }
            }
            try append([83,67,67,67,0,1]); try append(binding.storeID.bytes); try append(binding.generationID.bytes)
            try integer(scopeLength); try append(scope.utf8); try append([kind]); try integer(nameLength); try append(name.utf8)
            try append(binding.definitionRevision.bytes); try append(binding.orderRevision.bytes); try integer(position)
            try append(binding.readProfileRevision.bytes)
            let checksum = try owner.continuationChecksum(wire)
            try append(checksum)
            guard UInt64(wire.count) == total else { throw owner.fail(.accountingFailure) }
            if let actual {
                for i in wire.indices { try owner.work(1); guard wire[i] == actual[i] else { throw invalid() } }
            }
            try budget.checkCancellation()
            return try .init(verifiedBytes: wire, binding: binding, nextPosition: position, population: population,
                             retention: lease, budget: budget)
        } catch { throw owner.map(error) }
    }
    package func encode(binding: _ContentPageBinding, nextPosition: UInt64, population: UInt64) throws -> ContentPageContinuation {
        try token(binding, position: nextPosition, population: population, actual: nil)
    }
    package func decode(_ bytes: [UInt8], expected: _ContentPageBinding, population: UInt64) throws -> ContentPageContinuation {
        do {
            try budget.checkCancellation()
            let (_, _, _, scopeLength, nameLength, total) = try shape(expected)
            guard UInt64(bytes.count) == total else { throw invalid() }
            // Check the generation separately so a foreign generation remains a
            // typed mismatch. Remaining fields are verified by canonical replay.
            for i in 0..<6 { try owner.work(1); guard bytes[i] == [83,67,67,67,0,1][i] else { throw invalid() } }
            for i in 0..<16 { try owner.work(1); guard bytes[22+i] == expected.generationID.bytes[i] else { throw owner.fail(.generationMismatch) } }
            let offset = Int(6 + 16 + 16 + 8 + scopeLength + 1 + 8 + nameLength + 32 + 32)
            var position: UInt64 = 0
            for i in offset..<(offset + 8) { try owner.work(1); position = (position << 8) | UInt64(bytes[i]) }
            return try token(expected, position: position, population: population, actual: bytes)
        } catch { throw owner.map(error) }
    }
}
