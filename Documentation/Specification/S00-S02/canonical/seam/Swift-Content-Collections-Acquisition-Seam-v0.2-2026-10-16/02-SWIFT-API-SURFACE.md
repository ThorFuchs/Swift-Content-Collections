# Annex A — Swift ownership and public API exploration

**Status:** Suggested API shapes. Most named types below are not implemented. The separate executable proof is labeled as Swift 6.2.1/Linux evidence only.

## A.1 The design must satisfy both framework callers and registries

A static typed cursor is valuable for resource ownership and compile-time exclusivity. A dynamically configured manifest, however, may select among file, memory, HTTP and database providers at runtime. Those needs pull in different directions:

- The *internal engine* benefits from move-only generic `ContentSourceSession<Reader>` ownership and concrete reader types.
- The *public host registration API* needs pre-registered providers with predictable capabilities; it may require private type erasure or a library-owned actor-backed facade.
- The *decoder/extractor APIs* must be ignorant of credentials/locator access and should operate only on admitted chunks, tokens or events.

We should **prove a concrete end-to-end source and decoder first, then freeze the transport's public syntax**. The constitution already locks its observable semantics.

## A.2 Conceptual types

```swift
// API SKETCH ONLY: intentionally not fully compilable; dependent types do not exist yet.

public struct ContentSourceSpecification: Sendable {
    public let sourceID: ContentSourceID
    public let providerID: ContentProviderID
    public let locator: ContentSourceLocator
    public let payloadKind: ContentSourcePayloadKind
    public let decoder: ContentDecoderSelection?
    public let extractor: ContentExtractorSelection
    public let consistency: ContentConsistencyRequirement
    public let limits: ContentSourceLimits
}

public struct ContentSourceHeader: Sendable {
    public let sourceID: ContentSourceID
    public let attemptID: ContentSourceAttemptID
    public let selectedProvider: ContentProviderIdentity
    public let payloadKind: ContentSourcePayloadKind
    public let declaredMediaType: String?
    public let preliminaryRevision: ContentSourceRevisionHint?
    // No isComplete or successful final digest here.
}

public struct ContentSourceEnvelope: Sendable {
    public let header: ContentSourceHeader
    public let provider: ContentProviderCompletion
    public let decoder: ContentDecoderCompletion?
    public let extractor: ContentExtractorCompletion
    public let observedRevision: ContentSourceRevisionEvidence
    public let sourceConsistency: ContentSourceConsistencyEvidence
    public let provenanceCoverage: ContentProvenanceCoverage
    // Restricted initializer inside acquisition coordinator.
}
```

Only the coordinator should construct `ContentSourceEnvelope`; a caller cannot claim completeness merely by manufacturing a receipt with `completed = true`. For direct-record inputs a nonoptional, differently typed direct-record verification takes the place of a byte decoder receipt; this replacement must be explicit in a sum type or a profile-specific contract.

## A.3 Transport shape — first recommended experiment

```swift
// API SKETCH ONLY — generic form to prototype, not frozen public API.

public struct ContentSourceSession<Reader: AsyncIteratorProtocol>: ~Copyable
where Reader.Element == ContentByteChunk {
    private var reader: Reader
    private var phase: ContentReadPhase
    private var accounting: ContentSourceBudget

    public mutating func next() async throws -> ContentByteChunk? {
        // Exclusive demand. Internals handle cancellation, accounting,
        // revision checks and transition to provider EOF.
        fatalError("not implemented")
    }

    public consuming func finish() throws -> ContentProviderCompletion {
        // Requires actual provider EOF + transport finalization,
        // not just having returned useful chunks.
        fatalError("not implemented")
    }
}
```

A real public API must not include the `fatalError` stubs; they illustrate the intended ownership, not executable implementation. A `~Copyable` consuming `finish()` is particularly attractive because the same session cannot be successfully finalized twice or reused afterward.

### Registry problem and possible solutions

| Choice | Advantages | Risks / proof needed |
|---|---|---|
| Generic move-only `Session<Reader>` | Static ownership; direct pull | Generic type exposed through heterogeneous provider registry; client API complexity |
| Library-owned type-erased unique reader | Uniform host API; internals remain typed | Type-erasure storage/borrow/cancellation proof; no unchecked Sendable convenience |
| Actor-owned reader behind unique session token | Encapsulated state; easy async integration | Actor reentrancy across suspension; per-chunk overhead; token duplication and concurrent `next` must be guarded |
| Plain `AsyncSequence`/`AsyncThrowingStream` | Familiar adapters | Does not intrinsically guarantee single consumption, final receipt, lossless bounded push production or cleanup |
| Callback-only consumption | Scoped lifetimes and easy complete/drain callback | Awkward for complex pull expressions and multi-provider composition |

**Recommendation:** prototype the generic move-only reader, then add a concrete, library-owned erased facade only after proving its same terminal semantics. If an actor is involved, implement explicit `.reading` state before every `await` to reject concurrent reads and verify cancellation races.

## A.4 Producer and decoder boundaries

The simplest portable shape is a **demand-driven pipeline** controlled by one build task:

```swift
// API SKETCH ONLY.

while let chunk = try await session.next() {
    // The decoder receives bytes, profile, location and finite budget.
    // It receives NO grant, URL/file path opener, database connection
    // or host callback capable of acquiring another source.
    let decoded = try decoder.feed(chunk, budget: &decodeBudget)
    for event in decoded {
        let candidates = try extractor.accept(event, budget: &extractBudget)
        for record in candidates {
            try normalizer.accept(record)
        }
    }
}

let providerReceipt = try session.finish()
let decoderReceipt = try decoder.finish()
let extractorReceipt = try extractor.finish()
let envelope = try acquisition.complete(
    provider: providerReceipt,
    decoder: decoderReceipt,
    extractor: extractorReceipt
)
```

This is **the semantic order**, not a promise that all `feed()` functions will be synchronous or that decoding an entire document fits in a single array. Their work may be incremental, demand-based and metered. Each `finish()` can fail, including for unexpected EOF, an unterminated quoted CSV field or a missing required extractor result.

The coordinator is responsible for an orderly abort and resource cleanup whenever any of those `try` operations fails. A release should not depend solely on lexical destruction and async deinitialization.

### Direct-record path

A SQLite cursor or trusted in-memory adapter can emit structured row records directly. The contract substitutes a typed `ContentStructuredInputCompletion` for the byte-grammar receipt. It still validates row completeness, ownership, field identity, ordering, source revision and declared extraction contract. Structured SQL rows can include source-native cell tags until normalized; the common semantic destination remains exact JSON.

## A.5 `ContentByteChunk` and accounting

The chunk is an immutable, finite buffer plus a sequence number and source-attempt identity (if needed for trace). The provider may not yield a buffer larger than the configured maximum. Total observed bytes and logical live retention are charged to a **single build-level budget plus per-source caps**.

- Demand one chunk at a time for the initial file/memory design; any prefetch count must be explicit and finite.
- Make ownership of a returned chunk clear; its buffer may remain alive until decoder/consumer release, even if the source has advanced.
- If using leased borrowing/zero-copy buffers, prove that no borrowed view outlives its owning chunk or crosses an incompatible `await`.
- Do not hold an entire source in a hidden `[Data]` collection while claiming stream boundedness.
- Source bytes, decoded code points, pending CSV field bytes, extracted record fields, JSON candidates, hints and diagnostics each need separately charged domain budgets and a total job bound.

The API should not expose unbounded opaque `Data` or text payloads as a privileged bypass around `JSONLimits`. Core JSON parser/normalization work is metered under Swift-JSON's qualified public interfaces; the Content coordinator must also account for external provider work without claiming to meter remote CPU or kernel execution.

## A.6 Cancellation and reentrancy

- A consumer cancellation stops demand. A provider operation suspended in I/O must have a platform-specific cancel/close route with a stated guarantee.
- Caller cancellation cannot be caught and converted to a successful `nil` EOF.
- If a session is actor-backed, an `await` permits other actor messages; guard the state before suspending and again on resume. A concurrent `next()` must be rejected or properly serialized without duplicating records.
- A provider task must not continue reading and retaining chunks after the owning build failed unless required for bounded cleanup; leaked push producers are a conformance failure.
- `finish` must consume the session or otherwise make future reads impossible. `abort` is distinct: abort performs cleanup but never returns an eligible envelope.

## A.7 Swift-JSON integration

`JSON` is the canonical normalized carrier; `JSONDocument` is useful for exact source spans when a decoder actually retains source bytes/maps. Do not allocate a source-backed `JSONDocument` per CSV row or claim a generated JSON document retains original file byte locations.

The planned public `JSONTransform` API is owned by the Swift-JSON 1.7 train. Content Collections must use its qualified input and result streams when available; the stream **end** and transformation result cardinality remain separate from the *source* completion proof. `JSONTransform` can stop producing output early, but the Content coordinator must still verify required source tails before sealing.
