@testable import ContentCollections
import Testing

@Suite("Bounded glob matching")
struct GlobMatchingTests {
    private struct TooMuchWork: Error {}

    @Test("a wildcard segment terminal mismatch does not revisit combinatorial states")
    func segmentMismatch() throws {
        let pattern = String(repeating: "*a", count: 10) + "b"
        let glob = try #require(Glob(pattern))
        var operations = 0
        do {
            let result = try glob.matches([String(repeating: "a", count: 18)]) {
                operations += 1
                if operations > 10_000 { throw TooMuchWork() }
            }
            #expect(!result)
        } catch is TooMuchWork {
            Issue.record("segment matcher exceeded 10,000 operations on a small terminal mismatch")
        }
    }

    @Test("recursive path wildcard mismatch does not revisit combinatorial states")
    func pathMismatch() throws {
        let pattern = Array(repeating: "**", count: 8).joined(separator: "/") + "/b"
        let glob = try #require(Glob(pattern))
        var operations = 0
        do {
            let result = try glob.matches(Array(repeating: "a", count: 16)) {
                operations += 1
                if operations > 10_000 { throw TooMuchWork() }
            }
            #expect(!result)
        } catch is TooMuchWork {
            Issue.record("path matcher exceeded 10,000 operations on a small terminal mismatch")
        }
    }
}
