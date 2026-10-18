import Crypto

/// Private byte primitive. No digest returned here is an accepted Content artifact.
package enum SCCDigestFailure: Error, Equatable {
    case invalidPolicy, capacity, overflow, lengthMismatch, partCount, state, cancelled
}

/// Finite invocation admission metadata, supplied by the executing owner. These
/// are logical byte bounds, not CPU measurements, allocator reports or hard RSS.
package struct SCCDigestLimits: Sendable {
    package let frameBytes: UInt64
    package let parts: UInt64
    package let labelBytes: UInt64
    package let chunkBytes: Int
    package init(frameBytes: UInt64, parts: UInt64, labelBytes: UInt64, chunkBytes: UInt64) throws {
        guard frameBytes <= UInt64(Int.max), parts <= UInt64(Int.max), labelBytes <= 1024,
              chunkBytes > 0, chunkBytes <= 1024, let chunk = Int(exactly: chunkBytes) else { throw SCCDigestFailure.invalidPolicy }
        self.frameBytes = frameBytes; self.parts = parts; self.labelBytes = labelBytes; self.chunkBytes = chunk
    }
}

/// The owner pre-admits context/chunk ownership and conservative opaque-call work
/// before construction. Hooks are synchronous, outside locks, before every bounded
/// Crypto update and before/after finalize. A thrown owner failure is terminal;
/// this module neither refunds escrow nor invents a public Crypto operation report.
package enum SCCDigestBoundary: Equatable { case begin, bytes(UInt64), finalize, result }

/// One synchronous, non-Sendable invocation; reference identity prevents a value
/// copy from becoming a free retry. There is no reset or cached-result interface.
package final class SCCDigest {
    private enum State { case open, busy, terminal }
    private var state: State = .open
    private var hash: SHA256? = SHA256()
    private let limits: SCCDigestLimits
    private let boundary: (SCCDigestBoundary) throws -> Void
    private let domain: Bool
    private let declaredParts: UInt64
    private var begunParts: UInt64 = 0
    private var remaining: UInt64? // raw remaining or current domain part
    private var projectedBytes: UInt64

    package init(rawByteCount: UInt64, limits: SCCDigestLimits,
                 boundary: @escaping (SCCDigestBoundary) throws -> Void) throws {
        self.limits = limits; self.boundary = boundary; domain = false; declaredParts = 0
        remaining = rawByteCount; projectedBytes = rawByteCount
        guard rawByteCount <= limits.frameBytes, Int(exactly: rawByteCount) != nil else { throw SCCDigestFailure.capacity }
        try step { try checkpoint(.begin) }
    }
    package init(label: String, partCount: UInt64, limits: SCCDigestLimits,
                 boundary: @escaping (SCCDigestBoundary) throws -> Void) throws {
        self.limits = limits; self.boundary = boundary; domain = true; declaredParts = partCount
        remaining = nil; projectedBytes = 0
        // String is already strict UTF-8. Count/check before creating any label
        // buffer; scalar spelling, including NUL, is preserved without normalization.
        let labelCount = UInt64(label.utf8.prefix(Int(limits.labelBytes) + 1).count)
        guard labelCount <= limits.labelBytes, partCount <= limits.parts else { throw SCCDigestFailure.capacity }
        let (headers, mulOverflow) = partCount.multipliedReportingOverflow(by: 8)
        let (base, baseOverflow) = headers.addingReportingOverflow(22)
        let (minimum, addOverflow) = base.addingReportingOverflow(labelCount)
        guard !mulOverflow && !baseOverflow && !addOverflow else { throw SCCDigestFailure.overflow }
        guard minimum <= limits.frameBytes, Int(exactly: minimum) != nil else { throw SCCDigestFailure.capacity }
        projectedBytes = minimum
        try step {
            try checkpoint(.begin)
            try absorb([0x53, 0x43, 0x43, 0x44, 0, 1][...])
            try integer(labelCount)
            // At most 1024 admitted bytes; split even the label at the selected
            // chunk limit. Never collect a payload or the full SCCD preimage.
            let bytes = Array(label.utf8)
            for start in stride(from: 0, to: bytes.count, by: limits.chunkBytes) {
                try absorb(bytes[start..<min(start + limits.chunkBytes, bytes.count)])
            }
            try integer(partCount)
        }
    }
    private func step<T>(_ body: () throws -> T) throws -> T {
        guard state == .open else { state = .terminal; hash = nil; throw SCCDigestFailure.state }
        state = .busy
        do {
            let result = try body()
            guard state == .busy else { throw SCCDigestFailure.state }
            state = .open; return result
        } catch { state = .terminal; hash = nil; throw error }
    }
    private func checkpoint(_ event: SCCDigestBoundary) throws {
        try boundary(event)
        guard state == .busy else { throw SCCDigestFailure.state }
    }
    private func absorb(_ bytes: ArraySlice<UInt8>) throws {
        // Header buffers are constant <=8 bytes, but must obey the same chunk
        // boundary (including caller-selected 1-byte chunks).
        if bytes.count > limits.chunkBytes {
            var index = bytes.startIndex
            while index < bytes.endIndex {
                let end = min(index + limits.chunkBytes, bytes.endIndex)
                try absorb(bytes[index..<end]); index = end
            }
            return
        }
        try checkpoint(.bytes(UInt64(bytes.count)))
        bytes.withUnsafeBytes { hash!.update(bufferPointer: $0) }
    }
    private func integer(_ value: UInt64) throws {
        var big = value.bigEndian
        let bytes = withUnsafeBytes(of: &big) { Array($0) }
        try absorb(bytes[...])
    }
    package func beginPart(byteCount: UInt64) throws {
        try step {
            guard domain, remaining == nil, begunParts < declaredParts else { throw SCCDigestFailure.partCount }
            let (total, overflow) = projectedBytes.addingReportingOverflow(byteCount)
            guard !overflow else { throw SCCDigestFailure.overflow }
            guard total <= limits.frameBytes, Int(exactly: total) != nil else { throw SCCDigestFailure.capacity }
            try integer(byteCount)
            projectedBytes = total; begunParts += 1; remaining = byteCount
        }
    }
    package func update(_ bytes: ArraySlice<UInt8>) throws {
        try step {
            guard let left = remaining else { throw SCCDigestFailure.state }
            guard bytes.count <= limits.chunkBytes else { throw SCCDigestFailure.capacity }
            guard UInt64(bytes.count) <= left else { throw SCCDigestFailure.lengthMismatch }
            try absorb(bytes); remaining = left - UInt64(bytes.count)
        }
    }
    package func endPart() throws {
        try step {
            guard domain, let left = remaining else { throw SCCDigestFailure.state }
            guard left == 0 else { throw SCCDigestFailure.lengthMismatch }
            try checkpoint(.bytes(0)); remaining = nil
        }
    }
    package func finalize() throws -> [UInt8] {
        let result: [UInt8] = try step {
            guard domain ? (remaining == nil && begunParts == declaredParts) : remaining == 0 else { throw SCCDigestFailure.lengthMismatch }
            try checkpoint(.finalize)
            let bytes = Array(hash!.finalize())
            try checkpoint(.result) // Cancellation on return cannot expose output.
            return bytes
        }
        state = .terminal; hash = nil
        return result
    }
}
