# Source basis and evidence classification

## Prior approved/project documents inspected

The following files were read from the user's current conversation attachments in this working session:

- `Swift-Content-Collections-Acquisition-Constitution-v0.1-2026-10-16/ACQUISITION-CONSTITUTION.md` (80 proposed requirements AC-001–AC-080).
- `.../annexes/A-SOURCE-CONTRACTS.md` (open session/envelope sketches, provenance, read/drain/finish state machine, source record).
- `.../annexes/B-FORMATS-AND-PROVIDERS.md` (source profiles and adapter scope).
- `.../annexes/C-SCHEMA-AND-NORMALIZATION.md` (candidate exact JSON normalization, source schema hints and inference).
- `.../annexes/D-FAILURE-PROVENANCE-AND-SECURITY.md` (source authority and consistency boundaries).
- `.../annexes/E-QUALIFICATION-MATRIX.md` (AQ-A..F and AQ-G0..G7 proposed gates).
- `.../DECISIONS-AND-OPEN-QUESTIONS.md` (ACQ-D01..D12 and ACQ-O01..O15).
- `Swift-Content-Collections-Legacy-Acquisition-Source-Audit-2026-10-16.md` (static source inventory, not compiler qualification).

The v0.2 proposal **clarifies** rather than silently rewrites the constitutional baseline. Open decisions and additional wording are identified explicitly in the decision register.

## Current implementation boundary: Swift-JSON

Published Swift-JSON v1.6.0 provides exact `JSON`, schema compilation and validation, structural navigation, streaming and Patch. Its general query/filter compiler and VM were observed in package-internal `JSONFilterRuntime`, not publicly qualified as a separate `JSONTransform` product when the independent v1.7 implementation train was initiated.

Source anchors inspected in previous architecture work:  
https://github.com/ThorFuchs/Swift-JSON/blob/1.6.0/Package.swift  
https://github.com/ThorFuchs/Swift-JSON/blob/1.6.0/Sources/JSON/Document/JSONDocument.swift  
https://github.com/ThorFuchs/Swift-JSON/blob/1.6.0/Sources/JSONStreaming/JSONEventSequence.swift  
https://github.com/ThorFuchs/Swift-JSON/blob/1.6.0/Sources/JSONFilterRuntime/FilterVM.swift

`JSONTransform` is referred to as a **planned public dependency**, not treated as already shipped.

## External language/API evidence

- Swift Evolution SE-0390, noncopyable structs/enums: https://github.com/swiftlang/swift-evolution/blob/main/proposals/0390-noncopyable-structs-and-enums.md
- Swift Evolution SE-0314, AsyncStream buffering/backpressure limitations: https://github.com/swiftlang/swift-evolution/blob/main/proposals/0314-async-stream.md
- Apple AsyncStream developer docs: https://developer.apple.com/documentation/swift/asyncstream
- Apple Swift Async Algorithms `AsyncChannel` guide: https://github.com/apple/swift-async-algorithms/blob/main/Sources/AsyncAlgorithms/AsyncAlgorithms.docc/Guides/Channel.md

These sources support the **design trade-offs** but are not proof that an unimplemented Content Collections transport is lossless, bounded or cross-platform.

## Local proof evidence

In this session a standalone Swift 6.2.1 Linux experiment was built and executed; its source and exact observed probe results are bundled under `spike/`. The proof is scoped to language feasibility and early/late completion behavior. It is not a package acceptance result.

## New design inferences

The completed-envelope finality, three-stage proof aggregation, separation of provider EOF from decoder/extractor final state, and explicit conditional draining rules are **new recommendations** inferred from the prior constitution and Swift streaming behaviors. They should be ratified as architecture decisions, not represented as already accepted project facts.
