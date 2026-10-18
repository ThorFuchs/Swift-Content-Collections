# Annex E — Swift language feasibility proof (local, narrow)

**Environment:** Swift 6.2.1 `swift-6.2.1-RELEASE`, Linux x86_64. Commands below used `-swift-version 6 -strict-concurrency=complete -warnings-as-errors`. **Not** Swift 6.4. **Not** a Swift-JSON/Content Collections integration. No actual JSON/CSV/Markdown parser, provider I/O or source digest was tested.

## What was checked

### Positive compiler/run experiment

`spike/SourceSeamProof.swift` models:

- A `~Copyable` source session holding an async iterator.
- A consuming `finish()` that refuses early finalization.
- A deliberately simple line parser that may yield a useful prefix and fail later.
- Provider EOF plus separate decoder finalization as prerequisites to a local `CompletionEnvelope` example.

The test compiled and ran with four passing probes:

```text
PASS: early finish rejected
PASS: late-tail decoding failure after useful prefix
PASS: complete provider AND decoder receipts
PASS: provider EOF alone insufficient; decoder tail rejected
```

This is only a **two-stage** example; the proposed full product must add the separate extractor and source-consistency proof. The line parser is intentionally NOT a production grammar or a complete source/decoder accounting system. Its demonstrative `CompletionEnvelope` constructor is unrestricted in its single-file test scope; the production constructor must be restricted to the acquisition coordinator.

### Generic iterator feasibility

`spike/GenericCursor.swift` confirms that a `~Copyable` generic wrapper can call `AsyncIteratorProtocol.next()` asynchronously in the local compiler:

```text
PASS generic cursor; count=2
```

The example uses `AsyncStream` as an *iterator syntax fixture only*, not as a qualified lossless bounded transport. Its default buffering is not the architecture's chosen producer policy.

### Negative compile check

`spike/NegativeDoubleFinish.swift` deliberately invokes a consuming method twice. When compiled to a module in Swift 6 language mode, the expected rejection was observed:

```text
error: 's' consumed more than once
  note: consumed here
  note: consumed again here
```

This supports the single-owner design's *language feasibility*, not its overall correctness.

## Commands used

```sh
swift --version
swiftc -swift-version 6 -strict-concurrency=complete -warnings-as-errors \
  -parse-as-library -o ./source_seam spike/SourceSeamProof.swift
./source_seam

swiftc -swift-version 6 -strict-concurrency=complete -warnings-as-errors \
  -parse-as-library -o ./generic spike/GenericCursor.swift
./generic

# Expected to fail:
swiftc -swift-version 6 -strict-concurrency=complete -warnings-as-errors \
  -parse-as-library -emit-module spike/NegativeDoubleFinish.swift
```

## What remains unproven

- Swift 6.4 toolchain behavior, ownership rules under public library evolution, or Apple/macOS/iOS compilation.
- Exact `JSON` and `JSONDocument` integration; one cumulative metered pipeline shared with Swift-JSON.
- Real producer backpressure, cancellation of blocked I/O, actor reentrancy, resource-cleanup timing or file confinement.
- Actual `ContentSourceRecord` schema-hint/body/resource model and converter performance.
- Three-way receipt enforcement and source-attempt validation; the toy proof only models provider and decoder.
- Strict NDJSON/CSV lexical grammar or byte-span reconstruction.
- Any real source snapshot guarantee, digest or package release readiness.

Use this evidence to justify **a Swift 6.4 scoped API experiment**, not to freeze a public interface prematurely.
