# Annex D — Proposed qualification matrix and proof gates

**All tests below are proposed, not executed except the narrow Swift 6.2.1 Linux proof described separately.** Do not count proposed tests as passed, and do not infer Apple/Swift 6.4 portability from that experiment.

## D.1 Source-session and ownership tests

| ID | Scenario | Mandatory expected result |
|---|---|---|
| AS-01 | Session open without host grant | Refusal before I/O |
| AS-02 | One session consumed twice via copy | Compile-time exclusion or explicit runtime rejection |
| AS-03 | Session `finish()` before EOF | Failure; no completed receipt |
| AS-04 | Caller drops a session without `finish()` | Best-effort cleanup; never successful envelope |
| AS-05 | Concurrent `next()` calls on actor-backed session | No duplicated records; rejection or correct serialization |
| AS-06 | Cancellation while blocked in read | Terminal cancellation, resource cleanup, no envelope |
| AS-07 | Cancellation immediately after final chunk but before finalize | Cancellation or specifically qualified completion, no race-spoofed receipt |
| AS-08 | Empty legitimate source | Provider complete; extractor success/failure follows declared empty policy |
| AS-09 | Infinite zero-length chunk producer | Finite work/deadline rejection without spin |
| AS-10 | `next()` called after finalization | Compile-time impossible or typed error |

## D.2 Decoder/extractor completion tests

| ID | Scenario | Mandatory expected result |
|---|---|---|
| AS-11 | Provider EOF with invalid trailing UTF-8 | Decoder failure |
| AS-12 | Provider EOF within unterminated CSV quote | Decoder failure |
| AS-13 | JSON root parsed but trailing garbage remains | Decoder failure |
| AS-14 | Decoder complete but declared JSON Pointer absent | Extractor failure under required profile |
| AS-15 | Early `first` selection with malformed later record | No completed envelope |
| AS-16 | Early `first` selection with valid later records | Drain validates all required tail before completion |
| AS-17 | Decoder emits useful records, fails later | No envelope, no generation activation |
| AS-18 | Extractor finishes before last required body/metadata event | Extractor finalization failure |
| AS-19 | Direct-record provider with malformed row count or finish marker | Direct-record completion failure |
| AS-20 | Record extraction split/merge | Explicit source lineage for each produced candidate |

## D.3 Exact data and provenance tests

| ID | Scenario | Mandatory expected result |
|---|---|---|
| AS-21 | CSV `00123` | Text preserved until declared conversion |
| AS-22 | CSV empty cell versus missing trailing column | Distinct presence states |
| AS-23 | JSON null versus absent | Distinct source/normalized states |
| AS-24 | JSON exact `9007199254740993` and `0.1` | No implicit Double rounding |
| AS-25 | Unicode scalar-distinct keys | No implicit normalization/collision |
| AS-26 | Same source reordered rows | Source record ordinal changes; stable Content Entry ID policy remains independent |
| AS-27 | Records with only logical offsets | No fabricated byte-exact source spans |
| AS-28 | Provider supplies SQL/GraphQL schema hints | Hints remain observational, compiler still authoritative |
| AS-29 | Late source failure after schema inference observations | Provisional schema cannot freeze or publish |
| AS-30 | Distinct requested versus resolved locator with credentials | Redacted public projection; secure internal provenance |

## D.4 Budgets, consistency and host isolation

| ID | Scenario | Mandatory expected result |
|---|---|---|
| AS-31 | Slow consumer and eager producer | Backpressure or bounded explicit failure; no silent drop |
| AS-32 | Oversize chunk before decoder allocation | Resource denial without excessive retention |
| AS-33 | Per-source cap passes, total build cap fails | Aggregate denial; no envelope/publication |
| AS-34 | Total live retention after source close | No leaked source/decoder lease under checked logical accounting |
| AS-35 | File changes during snapshot-required read | Fail or bounded fresh attempt, no revision stitching |
| AS-36 | Weak ETag + two HTTP pages | No invented consistent snapshot |
| AS-37 | Two separately complete sources in one build | No assertion of cross-source transaction without evidence |
| AS-38 | Untrusted schema hint requests external file/URL | No decoder or schema side-effect |
| AS-39 | Failure with cleanup error | First decisive failure preserved; cleanup diagnostic retained |
| AS-40 | Source/decoder/extractor attempt IDs disagree | Envelope construction denied |

## D.5 Distinguish test coverage levels

**Level 0 — compiler language feasibility:** Swift 6.2.1 Linux `~Copyable` consuming finalization and async cursor pattern; narrowly demonstrated in bundled spike. Does *not* qualify product APIs, portability or security.

**Level 1 — independent semantic prototype:** In-memory + file source, strict simple decoder and extractor; exact bounded session, adversarial late tail, cancellation and no leak; Swift 6.4 build with warnings-as-errors and concurrency safety.

**Level 2 — Content compiler integration:** JSON/NDJSON/CSV with Swift-JSON exact values, completion triad, Content Schema and sealed generation; tested rollback; no dependency on CLI-private runtime.

**Level 3 — external SwiftPM consumer:** Public APIs, no `@testable` or copied internals; both supported Apple/Linux targets, native/safety/release CI and documented qualified limits.

**Level 4 — additional provider profiles:** Filesystem confinement with real race probes, HTTP revision/pagination/cancellation, SQLite snapshot semantics, TOML/YAML specialized decoders. Each profile independently gated.

## D.6 Exit criteria for the next design gate (not sprint planning)

Before freezing the Source Provider API:

- A real 6.4 proof must demonstrate unique session lifetime, consuming completion, explicit abort and cancellation under slow async producers.
- An independent complete pipeline must distinguish provider EOF, decoder success and extractor success; it must reject late malformed tails.
- The adapter registry/type-erasure proposal must compile and preserve exclusivity.
- Resource counting must include source, decoder and staging live overlaps without resetting quotas after failure.
- Completed envelope construction must be restricted and tied to matching attempt IDs and profile versions.
- The candidate source-record format must demonstrate exact JSON and CSV missing/empty distinctions without a universal `DataValue` copy.

These are the minimum design proofs, not instructions to create/merge/tag/publish any repository.
