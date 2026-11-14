import JSON
import JSONStreaming
import Foundation

private struct Chunks: AsyncSequence {
    typealias Element = JSONByteChunk
    let bytes: [[UInt8]]
    struct Iterator: AsyncIteratorProtocol {
        var chunks: [[UInt8]]
        var offset = 0
        mutating func next() async -> JSONByteChunk? {
            guard offset < chunks.count else { return nil }
            defer { offset += 1 }
            return JSONByteChunk(chunks[offset])
        }
    }
    func makeAsyncIterator() -> Iterator { .init(chunks:bytes) }
}
private enum ProbeFailure: Error { case mismatch(String) }
private func check(_ condition: Bool, _ name: String) throws {
    guard condition else { throw ProbeFailure.mismatch(name) }
    print("PASS \(name)")
}

@main struct Probe {
    static func main() async throws {
        let text = #"{"n":9007199254740993,"v":null}"#
        let expected = try JSON.parse(text)
        let number = try JSONNumber(parsing:"9007199254740993")
        try check(try number.numericText(style:.normalized) == "9007199254740993", "exact-number")
        var iter = JSONValueSequence(Chunks(bytes:[Array(text.utf8.prefix(10)),Array(text.utf8.dropFirst(10))])).makeAsyncIterator()
        let got = try await iter.next()
        try check(got == expected, "stream-document")
        try check(try await iter.next() == nil, "stream-eof")
        var malformed = JSONValueSequence(Chunks(bytes:[Array((text + "!").utf8)])).makeAsyncIterator()
        var rejected = false
        do { _ = try await malformed.next() } catch { rejected = true }
        try check(rejected, "stream-invalid-tail")
        let full = try JSON.withComposition { scope in try scope.admitTrusted(.null) }
        try check(full.result == .null, "composition-balanced")
        var tight = JSONLimits.balanced
        tight[.retainedBytes] = 32
        tight[.workUnits] = 1000
        do {
            let result = try JSON.withComposition(limits:tight) { scope in try scope.admitTrusted(.null) }
            #if JSON_19
            throw ProbeFailure.mismatch("1.9-tight-expected-refusal")
            #else
            try check(result.result == .null, "composition-tight-legacy-success")
            #endif
        } catch let error as JSONFailure {
            #if JSON_19
            try check(error.category == .resource && error.resource?.metric == .retainedBytes,
                      "composition-tight-json19-refusal")
            print("OBSERVED retained-limit=\(error.resource?.limit ?? 0) attempted=\(error.resource?.attemptedUsage ?? 0)")
            #else
            throw error
            #endif
        }
        var perDocument = JSONLimits.balanced
        perDocument[.inputBytes] = 4
        do {
            let report = try JSON.withComposition(limits:perDocument) { scope in
                _ = try scope.parseDocument(Data("null".utf8))
                return try scope.parseDocument(Data("null".utf8)).root
            }
            #if JSON_19
            try check(report.result == .null, "composition-two-documents-per-document-cap")
            #else
            throw ProbeFailure.mismatch("1.8-two-documents-expected-refusal")
            #endif
        } catch let error as JSONFailure {
            #if JSON_19
            throw error
            #else
            try check(error.category == .resource && error.resource?.metric == .inputBytes,
                      "composition-two-documents-legacy-cumulative-refusal")
            #endif
        }
    }
}
