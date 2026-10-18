import Foundation
import _ContentDigestSupport

func require(_ condition: @autoclosure () throws -> Bool, _ message: String) throws {
    if try !condition() { throw DriverFailure(message: message) }
}
struct DriverFailure: Error { let message: String }
func hex(_ bytes: [UInt8]) -> String { bytes.map { String(format: "%02x", $0) }.joined() }
func bytes(_ text: String) throws -> [UInt8] {
    let chars = Array(text.utf8)
    try require(chars.count % 2 == 0, "hex length")
    return try stride(from: 0, to: chars.count, by: 2).map { i in
        guard let byte = UInt8(String(decoding: chars[i..<i+2], as: UTF8.self), radix: 16) else { throw DriverFailure(message: "hex") }
        return byte
    }
}
func emit(_ id: String, _ extra: [String: Any] = [:]) throws {
    var row = extra; row["assertion"] = id; row["passed"] = true
    print(String(decoding: try JSONSerialization.data(withJSONObject: row, options: [.sortedKeys]), as: UTF8.self))
}
func limits(_ cap: UInt64 = 100000, parts: UInt64 = 10, chunk: UInt64 = 1024) throws -> SCCDigestLimits {
    try .init(frameBytes: cap, parts: parts, labelBytes: 1024, chunkBytes: chunk)
}
func feed(_ hash: SCCDigest, _ data: [UInt8], _ chunk: Int) throws {
    if data.isEmpty { try hash.update(data[...]) }
    for start in stride(from: 0, to: data.count, by: chunk) { try hash.update(data[start..<min(start + chunk, data.count)]) }
}
func negative(_ id: String, _ expected: SCCDigestFailure, _ body: () throws -> Void) throws {
    do { try body(); throw DriverFailure(message: id + " accepted") }
    catch let actual as SCCDigestFailure { try require(actual == expected, id + " wrong refusal: \(actual)"); try emit("CC02-REFUSAL-" + id, ["expectedFailure": String(describing: expected), "observedFailure": String(describing: actual)]) }
}
func terminal(_ digest: SCCDigest) throws {
    try negative("terminal-finalize", .state) { _ = try digest.finalize() }
    try negative("terminal-update", .state) { try digest.update([]) }
}
struct Vector: Decodable {
    let id: String?, operation: String?, rawHex: String?, label: String?, partsHex: [String]?
    let expectedFrameHex: String?, expectedBytes: Int?, expectedSHA256: String
    let chunkByteCeilings: [Int]?
}
struct Vectors: Decodable { let vectors: [Vector] }
func runVectors(_ path: String, prefix: String) throws {
    let vectors = try JSONDecoder().decode(Vectors.self, from: Data(contentsOf: URL(fileURLWithPath: path)))
    for (index, v) in vectors.vectors.enumerated() {
        for requestedChunk in v.chunkByteCeilings ?? [1,7,64,65536] {
            // A caller ceiling above our owned-work quantum is tightened, never
            // silently widened; record both requested and effective chunk plan.
            let chunk = min(requestedChunk, 1024)
            var observedBytes: UInt64 = 0, calls = 0, events: [String] = []
            let hook: (SCCDigestBoundary) throws -> Void = { event in
                switch event {
                case .bytes(let n): try require(n <= UInt64(chunk), "chunk overrun"); observedBytes += n; calls += 1
                case .begin: events.append("begin")
                case .finalize: events.append("finalize")
                case .result: events.append("result")
                }
            }
            let digest: SCCDigest
            let frame: [UInt8]
            if let raw = v.rawHex {
                frame = try bytes(raw)
                digest = try SCCDigest(rawByteCount: UInt64(frame.count), limits: limits(UInt64(frame.count), chunk: UInt64(chunk)), boundary: hook)
                try feed(digest, frame, chunk)
            } else {
                frame = try bytes(v.expectedFrameHex!)
                digest = try SCCDigest(label: v.label!, partCount: UInt64(v.partsHex!.count), limits: limits(UInt64(frame.count), chunk: UInt64(chunk)), boundary: hook)
                for part in v.partsHex! {
                    let payload = try bytes(part)
                    try digest.beginPart(byteCount: UInt64(payload.count)); try feed(digest, payload, chunk); try digest.endPart()
                }
            }
            let result = try digest.finalize()
            try require(result.count == 32 && hex(result) == v.expectedSHA256, "vector \(index) digest")
            try require(observedBytes == UInt64(frame.count), "actual framing byte count")
            try require(events == ["begin","finalize","result"], "boundary order")
            if let n = v.expectedBytes { try require(n == frame.count, "fixture preimage length") }
            // Compare the expected complete framed byte fixture through the same
            // actual raw hash primitive as a separate invocation. Production SCCD
            // still builds its framing incrementally, never from this fixture.
            let raw = try SCCDigest(rawByteCount: UInt64(frame.count), limits: limits(), boundary: { _ in })
            try feed(raw, frame, 1024)
            try require(try raw.finalize() == result, "framed fixture versus streamed domain")
            try terminal(digest)
            try emit(prefix + "_" + (v.id ?? String(index + 1)) + "_chunk\(requestedChunk)", [
                "digestHex": hex(result), "digestBytes": result.count, "expectedSHA256": v.expectedSHA256,
                "frameBytes": observedBytes, "expectedFrameBytes": frame.count,
                "requestedChunkCeiling": requestedChunk, "effectiveChunkCeiling": chunk, "absorbCalls": calls])
        }
    }
}
func runNegatives() throws {
    func domain(_ count: UInt64 = 1, cap: UInt64 = 1000, hook: @escaping (SCCDigestBoundary) throws -> Void = { _ in }) throws -> SCCDigest {
        try .init(label: "scc.test.v1", partCount: count, limits: limits(cap), boundary: hook)
    }
    let under = try domain(); try under.beginPart(byteCount: 3); try under.update([1,2])
    try negative("N01", .lengthMismatch) { try under.endPart() }; try terminal(under); try emit("CC02-N01")
    let over = try domain(); try over.beginPart(byteCount: 3)
    try negative("N02", .lengthMismatch) { try over.update([1,2,3,4]) }; try terminal(over); try emit("CC02-N02")
    let extra = try domain(); try extra.beginPart(byteCount: 0); try extra.endPart()
    try negative("N03", .partCount) { try extra.beginPart(byteCount: 0) }; try terminal(extra); try emit("CC02-N03")
    let missing = try domain(2); try missing.beginPart(byteCount: 0); try missing.endPart()
    try negative("N04", .lengthMismatch) { _ = try missing.finalize() }; try terminal(missing); try emit("CC02-N04")
    let overflow = try domain()
    try negative("N05", .overflow) { try overflow.beginPart(byteCount: UInt64.max) }; try terminal(overflow); try emit("CC02-N05")
    try negative("N06-count", .overflow) { _ = try SCCDigest(label: "", partCount: UInt64(Int.max), limits: limits(UInt64(Int.max), parts: UInt64(Int.max)), boundary: { _ in }) }
    try negative("N06-width", .invalidPolicy) { _ = try limits(UInt64.max) }
    let capacity = try domain(cap: 41)
    try negative("N06-length", .capacity) { try capacity.beginPart(byteCount: UInt64(Int.max)) }; try terminal(capacity)
    try emit("CC02-N06")
    let finished = try domain(0); _ = try finished.finalize(); try terminal(finished); try emit("CC02-N07")
    let failed = try domain(); try negative("N08", .state) { try failed.update([]) }; try terminal(failed); try emit("CC02-N08")
    for stop in [SCCDigestBoundary.begin, .bytes(1), .finalize, .result] {
        var called = false
        do {
            let cancelled = try SCCDigest(rawByteCount: 1, limits: limits(), boundary: { event in
                if event == stop { called = true; throw SCCDigestFailure.cancelled }
            })
            do { try cancelled.update([1]); _ = try cancelled.finalize(); throw DriverFailure(message: "cancellation escaped") }
            catch SCCDigestFailure.cancelled { try terminal(cancelled) }
        } catch SCCDigestFailure.cancelled { /* initializer failed, no usable invocation */ }
        try require(called, "cancellation hook not reached")
    }
    try emit("CC02-N09")
    let empty = try SCCDigest(rawByteCount: 0, limits: limits(0), boundary: { _ in })
    try require(try empty.finalize().count == 32, "zero raw capacity")
    try negative("N10-header", .capacity) { _ = try domain(0, cap: 32) }
    let exact = try domain(0, cap: 33); try require(try exact.finalize().count == 32, "exact header capacity")
    try negative("N10-zero-chunk", .invalidPolicy) { _ = try limits(chunk: 0) }
    try emit("CC02-N10")
    let chunkCap = try SCCDigest(rawByteCount: 2, limits: limits(chunk: 1), boundary: { _ in })
    try negative("chunk cap", .capacity) { try chunkCap.update([1,2]) }; try terminal(chunkCap); try emit("CC02-EXTRA-chunk-cap")
    let rawUnder = try SCCDigest(rawByteCount: 1, limits: limits(), boundary: { _ in })
    try negative("raw under", .lengthMismatch) { _ = try rawUnder.finalize() }; try terminal(rawUnder)
    try negative("label cap", .capacity) { _ = try SCCDigest(label: String(repeating: "a", count: 1025), partCount: 0, limits: limits(), boundary: { _ in }) }
    try emit("CC02-EXTRA-raw-length-and-label-cap")
    let noParts = try domain(0)
    try negative("zero count", .partCount) { try noParts.beginPart(byteCount: 0) }; try terminal(noParts)
    let unterminated = try domain(); try unterminated.beginPart(byteCount: 0)
    try negative("open part", .lengthMismatch) { _ = try unterminated.finalize() }; try terminal(unterminated)
    let rawOver = try SCCDigest(rawByteCount: 0, limits: limits(), boundary: { _ in })
    try negative("raw over", .lengthMismatch) { try rawOver.update([1]) }; try terminal(rawOver)
    try negative("count cap", .capacity) { _ = try domain(11) }
    var reference: SCCDigest?
    reference = try SCCDigest(rawByteCount: 1, limits: limits(), boundary: { event in
        if case .bytes = event, let reference { try? reference.update([]) }
    })
    try negative("reentry", .state) { try reference!.update([1]) }; try terminal(reference!)
    try emit("CC02-EXTRA-count-open-part-reentry")
    final class OwnedInput { let bytes: [UInt8] = [1] }
    var owner: OwnedInput? = OwnedInput()
    weak var weakOwner = owner
    var held: SCCDigest? = try SCCDigest(rawByteCount: 1, limits: limits(), boundary: { [input = owner!] event in
        _ = input.bytes.count
        if case .bytes = event { throw SCCDigestFailure.cancelled }
    })
    owner = nil; try require(weakOwner != nil, "owner released before invocation")
    try negative("owned input cancel", .cancelled) { try held!.update([1]) }
    try require(weakOwner != nil, "conservative ownership lost on failure")
    held = nil; try require(weakOwner == nil, "owner retained after invocation deinit")
    let emptyCancel = try SCCDigest(rawByteCount: 0, limits: limits(0), boundary: { event in
        if event == .bytes(0) { throw SCCDigestFailure.cancelled }
    })
    try negative("empty cancel", .cancelled) { try emptyCancel.update([]) }; try terminal(emptyCancel)
    try emit("CC02-EXTRA-retention-and-empty-cancel")
    var ownedBytes: UInt64 = 0, pendingAllowance: UInt64 = 99
    let ownerFailure = try SCCDigest(rawByteCount: 2, limits: limits(), boundary: { event in
        if case .bytes(let n) = event { ownedBytes += n; throw SCCDigestFailure.cancelled }
    })
    try negative("owner failure", .cancelled) { try ownerFailure.update([1]) }
    try terminal(ownerFailure)
    // Driver-owned conservative policy: no measured public report exists, so
    // failure consumes all admitted work and retains buffers until actual return.
    let fullDebit = pendingAllowance; pendingAllowance = 0
    try require(fullDebit == 99 && pendingAllowance == 0 && ownedBytes == 1, "owner conservative debit")
    try emit("CC02-EXTRA-owner-policy-example", ["fullDebit": fullDebit, "productionOwnerMappingQualified": false])
}

do {
    try require(CommandLine.arguments.count == 3, "two vector paths required")
    try runVectors(CommandLine.arguments[1], prefix: "CC02-V")
    try runVectors(CommandLine.arguments[2], prefix: "CC02-P")
    try runNegatives()
    try emit("CC02-DRIVER-positive-control", ["module": "_ContentDigestSupport", "privilegedPrivateEvidence": true])
} catch { FileHandle.standardError.write(Data("Digest driver failed: \(error)\n".utf8)); exit(1) }
