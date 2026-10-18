// Source seam semantics experiment. No production JSON decoder, transport, or crypto.
// Tested on Swift 6.2.1 Linux, -swift-version 6 -strict-concurrency=complete.
import Foundation

enum SeamError: Error, Equatable {
    case notExhausted, invalidLastLine, invalidRecord, byteLimit, cancelled
}

struct ProviderReceipt: Sendable { let bytes: Int; let exhausted: Bool }
struct DecoderReceipt: Sendable { let records: Int; let verifiedFinalState: Bool }
struct CompletionEnvelope: Sendable { let provider: ProviderReceipt; let decoder: DecoderReceipt }

struct ArrayChunkCursor: AsyncIteratorProtocol {
    typealias Element = [UInt8]
    private var parts: [[UInt8]]
    private var position = 0
    init(_ parts: [[UInt8]]) { self.parts = parts }
    mutating func next() async throws -> [UInt8]? {
        try Task.checkCancellation()
        guard position < parts.count else { return nil }
        let part = parts[position]
        position += 1
        await Task.yield()
        return part
    }
}

struct SourceSession<Iterator: AsyncIteratorProtocol>: ~Copyable where Iterator.Element == [UInt8] {
    private var iterator: Iterator
    private var observedBytes = 0
    private var exhausted = false
    init(_ iterator: Iterator) { self.iterator = iterator }
    mutating func next() async throws -> [UInt8]? {
        try Task.checkCancellation()
        guard !exhausted else { return nil }
        let item = try await iterator.next()
        if let item { observedBytes += item.count }
        else { exhausted = true }
        return item
    }
    consuming func finish() throws -> ProviderReceipt {
        guard exhausted else { throw SeamError.notExhausted }
        return ProviderReceipt(bytes: observedBytes, exhausted: true)
    }
}

struct SimpleLineDecoder {
    private var incomplete: [UInt8] = []
    private var records = 0
    private var finished = false

    mutating func accept(_ chunk: [UInt8]) throws -> [String] {
        guard !finished else { throw SeamError.notExhausted }
        guard incomplete.count + chunk.count <= 4096 else { throw SeamError.byteLimit }
        incomplete.append(contentsOf: chunk)
        var result: [String] = []
        while let delimiter = incomplete.firstIndex(of: 10) {
            let row = Array(incomplete[..<delimiter])
            incomplete.removeFirst(delimiter + 1)
            guard let text = String(bytes: row, encoding: .utf8),
                  !text.contains("!") else { throw SeamError.invalidRecord }
            records += 1
            result.append(text)
        }
        return result
    }
    consuming func finish() throws -> DecoderReceipt {
        guard !finished, incomplete.isEmpty else { throw SeamError.invalidLastLine }
        return DecoderReceipt(records: records, verifiedFinalState: true)
    }
}

// A complete acquisition envelope is possible only with both terminal proofs.
func complete(provider: ProviderReceipt, decoder: DecoderReceipt) -> CompletionEnvelope {
    precondition(provider.exhausted && decoder.verifiedFinalState)
    return CompletionEnvelope(provider: provider, decoder: decoder)
}

@main struct Proof {
    static func main() async throws {
        do {
            var source = SourceSession(ArrayChunkCursor([Array("a\n".utf8)]))
            _ = try await source.next()
            do { _ = try source.finish(); fatalError("premature success") }
            catch SeamError.notExhausted { }
            print("PASS: early finish rejected")
        }
        do {
            var source = SourceSession(ArrayChunkCursor([Array("good\n".utf8), Array("bad!\n".utf8)]))
            var decoder = SimpleLineDecoder()
            let first = try await source.next()!
            let yielded = try decoder.accept(first)
            precondition(yielded == ["good"])
            do {
                while let bytes = try await source.next() { _ = try decoder.accept(bytes) }
                fatalError("late invalid record accepted")
            } catch SeamError.invalidRecord { }
            print("PASS: late-tail decoding failure after useful prefix")
        }
        do {
            var source = SourceSession(ArrayChunkCursor([Array("one\n".utf8), Array("two\n".utf8)]))
            var decoder = SimpleLineDecoder()
            var rows: [String] = []
            while let bytes = try await source.next() { rows += try decoder.accept(bytes) }
            let envelope = complete(provider: try source.finish(), decoder: try decoder.finish())
            precondition(rows == ["one", "two"] && envelope.provider.bytes == 8 && envelope.decoder.records == 2)
            print("PASS: complete provider AND decoder receipts")
        }
        do {
            var source = SourceSession(ArrayChunkCursor([Array("one\n".utf8), Array("dangling".utf8)]))
            var decoder = SimpleLineDecoder()
            while let bytes = try await source.next() { _ = try decoder.accept(bytes) }
            _ = try source.finish()
            do { _ = try decoder.finish(); fatalError("missing delimiter accepted") }
            catch SeamError.invalidLastLine { }
            print("PASS: provider EOF alone insufficient; decoder tail rejected")
        }
    }
}
