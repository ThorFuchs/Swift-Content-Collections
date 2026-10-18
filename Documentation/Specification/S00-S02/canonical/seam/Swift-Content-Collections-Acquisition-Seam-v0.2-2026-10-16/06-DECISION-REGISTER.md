# Acquisition Seam v0.2 — Decision Register

**Status:** Design-review candidate. Nothing in this document is a ratified public Swift API, successful CI execution or an instruction to publish a package.

## New proposed decisions

| ID | Decision | Constitutional basis | Status |
|---|---|---|---|
| AS-D01 | `ContentSourceEnvelope` is completed immutable evidence, never the open stream | AC-017–022, Annex A | Proposed |
| AS-D02 | `ContentSourceHeader` contains only provisional metadata and cannot prove completion | AC-017–020 | Proposed |
| AS-D03 | Acquisition success requires provider, decoder/direct-record and extractor completion plus host consistency policy | AC-019/027–042/063–069 | Proposed |
| AS-D04 | Source session is single-owner, single-use and has explicit consuming success/abort semantics | AC-017/060–069 | Preferred |
| AS-D05 | Pull with bounded lossless backpressure is the default; unconstrained or dropping streams are not admissible | AC-018/021/060–062 | Proposed |
| AS-D06 | Early output completion does not imply completed input; required remaining input is decoded and extracted before success | AC-019/029/063 | Proposed |
| AS-D07 | After decisive failure/cancellation, abort/cleanup rather than success-drain | AC-049/063–069 | Proposed |
| AS-D08 | Full source attempt identifiers and independent decoder/extractor receipts prevent stale/forged completion mixing | AC-020–023/063 | Proposed |
| AS-D09 | Temporary source records retain exact JSON or narrow format-native cells; no parallel universal `DataValue` | AC-030–033/043 | Reaffirmed |
| AS-D10 | Schema hints are source evidence; no provider/decoder may create the authoritative Content Schema | AC-036/041/051–059 | Reaffirmed |
| AS-D11 | Source integrity, source consistency, and immutable output generation are distinct guarantees | AC-020/025–026/060–069 | Reaffirmed |
| AS-D12 | Typed error ownership and bounded cleanup accompany every terminal path | AC-049/060–069 | Proposed |
| AS-D13 | Format-specific adapters can supply direct records, but cannot bypass completion/authority | AC-007/018/037 | Reaffirmed |
| AS-D14 | The v0.1 suite can start with in-memory/file + JSON/NDJSON/CSV, independently qualifying other sources | AC-016/076–079 | Proposed |

## Supersession and compatibility

This package **clarifies** the v0.1 Annex A sketch in which `ContentSourceSession` appeared to contain a `ContentSourceEnvelope` while the source was still in flight. The new contract distinguishes `ContentSourceHeader` (available at open) from `ContentSourceEnvelope` (available only after full completion). All AC-001–AC-080 requirements remain in force; the review should ratify this as a clarification to AC-017/019/021/029 and Annex A, not overwrite the constitution wholesale.

The sibling Swift-JSON v1.7 `JSONTransform` work is a dependency interface decision—not an implemented package assumed by this design. Existing published Swift-JSON 1.6 products remain the admissible baseline until a new release is qualified.

## Remaining open design questions

| ID | Open design | Required proof |
|---|---|---|
| AS-O01 | Exact public `ContentSourceSession` API: generic move-only, type-erased move-only or actor-backed facade | Swift 6.4, external SwiftPM consumer, strict concurrency, single owner |
| AS-O02 | Read chunk ownership: copy, COW value, leased borrow or caller-owned buffer | End-to-end parser integration, live overlap budgets and memory evidence |
| AS-O03 | How to expose custom host providers without allowing privilege escalation | Static registration/grants and actual filesystem/network security limits |
| AS-O04 | Exact direct-record completion receipt and schema-native cell boundaries | SQLite/memory adapter and downstream normalization proof |
| AS-O05 | How to instrument total budget with Swift-JSON 1.7 transform execution | Combined late-tail, terminal-meter and leasing tests |
| AS-O06 | Decoder stream interface: event stream or `feed`/`finish` with bounded output | JSON/NDJSON/CSV fixtures, error ordering, full EOF proof |
| AS-O07 | Snapshot-required versus best-effort read availability by platform | Real file mutation, HTTP revision and database transaction probes |
| AS-O08 | Strong `ContentSourceEnvelope` construction authority and internal receipt representations | Negative external construction and mismatched-attempt tests |
| AS-O09 | Strict Markdown front-matter and ephemeral TOML/YAML native token transport | Independent standards fixtures and conversions |
| AS-O10 | Persistent source observation/record provenance index format | Deterministic rebuilds, redaction, exact source-location precision |
| AS-O11 | Path of structured emitters to parser source map without retaining bytes | Independent JSON/source-map and CSV/Markdown tests |
| AS-O12 | Which stage owns online schema hints and untrusted remote metadata | Trusted-host boundary and conservative schema compiler tests |

## Recommended next architectural sequence

1. Ratify AS-D01–D13 as the **acquisition seam semantics** while leaving public syntax open.
2. Execute one Swift 6.4 source+decoder+extractor proof using *real* strict Swift-JSON parsing and at least one late-tail error. Verify external consumer and cancellation.
3. Resolve AS-O01/O02/O06 (physical stream design), then record exact public signature ADR.
4. Resolve AS-O04/O08 (direct-record receipt and envelope construction).
5. Integrate the selected public `JSONTransform` v1.7 API only once independently qualified.
6. Scope adapters/implementation gates; avoid treating the architecture review as permission to merge/release.
