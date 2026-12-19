import JSON

/// The SHA-256 behind a snapshot's generation, on Swift-JSON's bounded `JSONSHA256`.
///
/// A reference wrapper, because `JSONSHA256` is non-copyable and a load hashes from many
/// places. The first failure (cancellation, or a budget) is kept and thrown by `finalize()`.
/// Load limits already bound every hashed byte, so the hash's own budgets are only a backstop.
final class GenerationDigest {
    private var hasher: JSONSHA256?
    private var failure: (any Error)?

    static let limits: JSONLimits = {
        var limits = JSONLimits.offline
        // Input bytes are an Int-sized capacity in Swift-JSON: below Int.max also on 32-bit WASI.
        limits[.inputBytes] = min(UInt64.max / 4, UInt64(Int.max) - 1)
        limits[.workUnits] = UInt64.max / 4
        return limits
    }()

    init() {
        do { hasher = try JSONSHA256(limits: Self.limits) } catch { failure = error }
    }

    func update<C: Collection>(_ bytes: C) where C.Element == UInt8 {
        guard failure == nil, hasher != nil else { return }
        do { try hasher!.update(bytes) } catch { failure = error; hasher = nil }
    }

    /// Lower-case hexadecimal digest. Callable once.
    func finalize() throws -> String {
        if let failure {
            if failure is CancellationError { throw failure }
            throw ContentError(.limitExceeded, "generation digest exceeds its finite budget")
        }
        guard let hasher = hasher.take() else {
            throw ContentError(.limitExceeded, "generation digest was already finalized")
        }
        do { return try hasher.finalize().hexadecimal } catch is CancellationError { throw CancellationError() } catch {
            throw ContentError(.limitExceeded, "generation digest exceeds its finite budget")
        }
    }
}
