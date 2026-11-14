import ContentCollectionsCore
import CContentHTML
#if canImport(Darwin)
import Darwin
#elseif canImport(Glibc)
import Glibc
#endif

/// Internal retained bytes, not a qualified HTML representation or receipt.
/// Borrowed bytes are valid only while this immutable owner remains alive.
package final class _ContentHTMLSerializedBytes: @unchecked Sendable {
    private let backing: _ContentHTMLBuffer
    package let count: Int
    fileprivate init(backing: _ContentHTMLBuffer, count: Int) { self.backing = backing; self.count = count }
    package func withBytes<T>(_ body: (UnsafeBufferPointer<UInt8>) throws -> T) rethrows -> T {
        try body(UnsafeBufferPointer(start: backing.pointer, count: count))
    }
}

/// Owns the malloc buffer and the real ancestor lease together. Mutable access
/// remains confined to the synchronous builder before publication.
private final class _ContentHTMLBuffer: @unchecked Sendable {
    let pointer: UnsafeMutablePointer<UInt8>?
    private let region: _ContentResidentRegion
    init(pointer: UnsafeMutablePointer<UInt8>?, region: _ContentResidentRegion) {
        self.pointer = pointer; self.region = region
    }
    deinit { free(pointer) }
}

private final class _ContentHTMLCheckpoint {
    let budget: _ContentBudgetLedger
    let quantum: UInt64
    var failure: ContentFailure?
    #if DEBUG
    var hook: (() -> Void)?
    #endif
    init(budget: _ContentBudgetLedger) { self.budget = budget; quantum = budget.cancellationQuantum }
    func check() -> scc_html_output_status {
        do {
            #if DEBUG
            hook?()
            #endif
            try budget.checkCancellation()
            // Charge one whole effective quantum per checkpoint. Initial/final
            // checks are deliberately conservative; no native report is trusted.
            try budget.charge(.workUnits,amount:quantum)
            return SCC_HTML_OUTPUT_OK
        } catch {
            let observed: ContentFailure
            if let value = error as? ContentFailure { observed = budget.forward(value) }
            else if let value = error as? ContentBudgetFailure { observed = budget.forward(value.failure) }
            else if error is CancellationError { observed = budget.observe(.cancelled,phase:.representation) }
            else { observed = budget.observe(.upstreamFailure,phase:.representation) }
            if failure == nil { failure = observed }
            if observed.code == .cancelled { return SCC_HTML_OUTPUT_CANCELLED }
            if observed.category == .resource { return SCC_HTML_OUTPUT_LIMIT }
            return SCC_HTML_OUTPUT_INVALID
        }
    }
}

private func _contentHTMLCheckpoint(_ context: UnsafeMutableRawPointer?) -> scc_html_output_status {
    guard let context else { return SCC_HTML_OUTPUT_INVALID }
    return Unmanaged<_ContentHTMLCheckpoint>.fromOpaque(context).takeUnretainedValue().check()
}

/// Finite package-only output owner. It reserves before malloc, charges actual
/// ancestor output bytes and conservative checkpoint work, and transfers its
/// buffer/lease only after the real C sink finishes. No HTML trust is conferred.
package final class _ContentHTMLBoundedOutput {
    private let budget: _ContentBudgetLedger
    private let backing: _ContentHTMLBuffer
    private let checkpoint: _ContentHTMLCheckpoint
    private var sink = scc_html_output()
    private var closed = false
    private var failure: ContentFailure?
    #if DEBUG
    package func _setCheckpointHook(_ hook: (() -> Void)?) { checkpoint.hook = hook }
    #endif
    package init(limit: UInt64, budget: _ContentBudgetLedger) throws {
        try budget.checkCancellation()
        guard limit <= 8_388_608, let capacity = Int(exactly:limit) else {
            throw budget.observe(.limitExceeded,phase:.representation)
        }
        let region = try _ContentResidentRegion.admit(bytes:limit,lifetime:.init(onRelease:{}),budget:budget)
        let pointer: UnsafeMutablePointer<UInt8>?
        if capacity == 0 { pointer = nil }
        else {
            guard let raw = malloc(capacity) else { throw budget.observe(.upstreamFailure,phase:.representation) }
            pointer = raw.assumingMemoryBound(to:UInt8.self)
        }
        let backing = _ContentHTMLBuffer(pointer:pointer,region:region)
        let checkpoint = _ContentHTMLCheckpoint(budget:budget)
        let status = scc_html_output_init(&sink,pointer,capacity,capacity,Int(checkpoint.quantum),
                                          _contentHTMLCheckpoint,Unmanaged.passUnretained(checkpoint).toOpaque())
        guard status == SCC_HTML_OUTPUT_OK else { throw budget.observe(.accountingFailure,phase:.representation) }
        try budget.checkCancellation()
        self.budget = budget; self.backing = backing; self.checkpoint = checkpoint
    }
    private func begin() throws {
        if let failure { throw failure }
        guard !closed else { throw ContentFailure(code:.preparationClosed,phase:.representation) }
        try budget.checkCancellation()
    }
    private func fail(_ status: scc_html_output_status) -> ContentFailure {
        let result: ContentFailure
        if let observed = checkpoint.failure { result = observed }
        else if let observed = budget.snapshot().primary { result = observed }
        else if status == SCC_HTML_OUTPUT_LIMIT { result = budget.observe(.limitExceeded,phase:.representation) }
        else if status == SCC_HTML_OUTPUT_CANCELLED { result = budget.observe(.cancelled,phase:.representation) }
        else { result = budget.observe(.accountingFailure,phase:.representation) }
        failure = result; closed = true; return result
    }
    package func append(_ bytes: UnsafeBufferPointer<UInt8>) throws {
        do {
            try begin(); try budget.charge(.outputBytes,amount:UInt64(bytes.count))
            let status = scc_html_output_append(&sink,bytes.baseAddress,bytes.count)
            guard status == SCC_HTML_OUTPUT_OK else { throw fail(status) }
            try budget.checkCancellation()
        } catch {
            if let f = error as? ContentFailure { failure = budget.forward(f); closed = true; throw failure! }
            if let f = error as? ContentBudgetFailure { failure = budget.forward(f.failure); closed = true; throw failure! }
            let f = budget.observe(error is CancellationError ? .cancelled : .upstreamFailure,phase:.representation)
            failure = f; closed = true; throw f
        }
    }
    package func finish() throws -> _ContentHTMLSerializedBytes {
        do {
            try begin(); var count = 0
            let status = scc_html_output_finish(&sink,&count)
            guard status == SCC_HTML_OUTPUT_OK else { throw fail(status) }
            try budget.checkCancellation(); closed = true
            return _ContentHTMLSerializedBytes(backing:backing,count:count)
        } catch {
            if let f = error as? ContentFailure { failure = budget.forward(f); closed = true; throw failure! }
            if let f = error as? ContentBudgetFailure { failure = budget.forward(f.failure); closed = true; throw failure! }
            let f = budget.observe(error is CancellationError ? .cancelled : .upstreamFailure,phase:.representation)
            failure = f; closed = true; throw f
        }
    }
}
