# Acquisition Decision Register — v0.1

**Status:** proposed architecture for ratification. The project-wide Architecture Baseline v0.1 already accepts mandatory Content Schemas, shared descriptors, JSON exactness, immutable generations, and Swift-Liquid's `.$` System Value model. This packet refines only acquisition, ingestion and schema-hint boundaries.

## Accepted-for-proposal architecture directions

| ID | Proposed architecture decision | Normative sources |
|---|---|---|
| ACQ-D01 | Acquisition belongs to Swift Content Collections host-controlled facilities, not Swift-JSON or Liquid | AC-001–008 |
| ACQ-D02 | Three seams: Provider, Decoder, Extractor; their implementations may be composed | AC-003/006/027/037 |
| ACQ-D03 | Source specification declares decoder and extractor; no silent extension/MIME fallback | AC-009–013 |
| ACQ-D04 | All source I/O granted by host capability; no arbitrary decoder/plugin I/O | AC-001/010/028/070–073 |
| ACQ-D05 | Source evidence envelopes and per-record provenance, not bare parsed arrays | AC-017–026 |
| ACQ-D06 | Exact Swift-JSON normalized payloads; ephemeral non-JSON native tokens only when needed | AC-030–033/043–050 |
| ACQ-D07 | All structural transforms use public Swift-JSON APIs; content identity transformations remain in Content compiler | AC-043–050 |
| ACQ-D08 | Source metadata/schema hints are observations; centralized Content Schema compiler sole schema authority | AC-041/051–059 |
| ACQ-D09 | Inference only from normalized admitted candidate observations and explicit policy; frozen versioned schema | AC-053–056 |
| ACQ-D10 | Completion, boundedness, cancellation and consistency evidence are distinct from immutable output generation | AC-019–026/060–069 |
| ACQ-D11 | No render-time data tag, network filters, arbitrary Drop callbacks or semantic source retrieval | AC-004/074–075 |
| ACQ-D12 | Initial portable/in-memory/file/JSON/CSV/Markdown first; network/database/binary independent later profiles | AC-016/076–079 |

## Implementation-open decisions for focused prototypes

| ID | Open decision | Experiment / evidence required | Constraint that is already stable |
|---|---|---|---|
| ACQ-O01 | Source bytes/record transport: `AsyncSequence` existential, concrete stream, `~Copyable` cursor, or callback | Build a real Swift 6.4 client with strict concurrency, cancellation, slow producer and terminal EOF | Bounded invocation ownership and no unchecked context capture |
| ACQ-O02 | How much native non-JSON structure to retain | JSON, CSV, TOML and YAML fixtures with typed dates/nonfinite/aliases; memory observations | No universal competing `DataValue`, no implicit lossy conversions |
| ACQ-O03 | Cross-platform file confinement primitive | macOS/Linux/WASI feature matrix and adversarial symlink/race probes | No false safety claims from string-prefix path checks |
| ACQ-O04 | Decoder dispatch convenience | MIME/extension ambiguity corpus and deterministic resolution test | Explicit selected format always available; no guessed fallback |
| ACQ-O05 | Source revision consistency policy detail | File mutation, HTTP weak/strong ETag, database snapshot/paging probes | Output immutability != source snapshot |
| ACQ-O06 | Generated-schema weak/strong profiles and lock format | Empty, mixed, sampled, changed-schema fixtures | No silent widening or invented descriptions |
| ACQ-O07 | Relationship between `JSONTransform` pull execution and completion/draining | Public JSONTransform 1.7.0 API proof, late-tail fault injection | One JSON engine, full source completion |
| ACQ-O08 | Source record locator and identity stability | reorder/rename/change, duplicate Unicode/case-fold, pagination tests | `SourceID` != `SourceRecordLocator` != `ContentEntryID` |
| ACQ-O09 | Format/library selection for YAML/TOML/Markdown | Independent standards corpora, dependencies, licensing, WASI/Linux/Apple portability | No restricted parser advertised as full compliance |
| ACQ-O10 | Quarantine/partial coverage profile, if any | Failure taxonomy and downstream publication semantics | Default fail-closed; no silent skipping |
| ACQ-O11 | Cache schema/version/input-content hashing | Identity/permission collision fixtures, tampering, immutable cache generation | Cache is optimization not schema/revision authority |
| ACQ-O12 | Product split within one SwiftPM repository | External consumer/import graph and toolchain/platform compilation | Core may not import Liquid, Vapor or networking |
| ACQ-O13 | Resource budgets across external provider and Swift-JSON runtime | Cumulative accounting and last-lease release proof | Finite job limits; no unmetered fallback |
| ACQ-O14 | Synchronous vs async adapters for in-memory and native database | Memory, Sendable and cancellation tests | One logical completion and source evidence contract |
| ACQ-O15 | Incremental build consistency and dependency graph | Full rebuild equivalence, source changes, failure/rollback | First baseline full build and atomic activation |

## Explicit non-goals for acquisition v0.1

- A Jekyll/Hugo/Astro-compatible site generator.
- A second jq/JSONPath/SQL query engine inside Content Collections.
- Arbitrary content loading from Liquid tags, filters or `.$` value properties.
- Editing source providers, upstream database CRUD, migrations or write-through sync.
- A complete HTTP, OAuth or database-client platform in the portable semantic core.
- Automatic inference of business meaning, all HTML trust, schema evolution, or content identity from filenames alone.
- Porting old Rhoe implementations unchanged.
- Publishing/merging a repository during this architectural design step.

## Ratification path

A single architecture review can accept the stable seams and the 80 AC rules while leaving the 15 implementation questions open. ACQ-O01, O02, O03 and O06 are particularly important to settle before freezing public Swift signatures. Product package scaffolding and Codex sprint allocation should follow, not precede, those contract decisions.
