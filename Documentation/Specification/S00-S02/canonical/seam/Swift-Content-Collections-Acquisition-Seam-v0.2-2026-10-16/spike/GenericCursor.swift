import Foundation

struct CursorSession<Iterator: AsyncIteratorProtocol>: ~Copyable where Iterator.Element: Sendable {
    private var iterator: Iterator
    private var completed = false
    private var count = 0
    init(iterator: Iterator) { self.iterator = iterator }

    mutating func next() async throws -> Iterator.Element? {
        try Task.checkCancellation()
        guard !completed else { return nil }
        let result = try await iterator.next()
        if result == nil { completed = true } else { count += 1 }
        return result
    }
    consuming func finish() throws -> Int {
        guard completed else { throw NSError(domain: "not-complete", code: 42) }
        return count
    }
}

@main struct GenericCursorDemo {
  static func main() async throws {
    let sequence = AsyncStream<Int> { continuation in
      continuation.yield(1)
      continuation.yield(2)
      continuation.finish()
    }
    var s = CursorSession(iterator: sequence.makeAsyncIterator())
    while let _ = try await s.next() {}
    let n = try s.finish()
    precondition(n == 2)
    print("PASS generic cursor; count=\(n)")
  }
}
