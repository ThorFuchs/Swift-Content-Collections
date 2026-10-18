# Annex E — Acquisition Qualification Matrix

**Status:** proposed tests and acceptance obligations; **none were executed in this architecture session.** A test ID denotes one future independently observed outcome; a passing source build alone does not establish it.

## E.1 Qualification philosophy

Each adapter must qualify (i) constitutional interface invariants, (ii) format/provider-specific adversarial inputs, (iii) its platforms and versions, and (iv) actual public SwiftPM consumer behavior. Fixtures, oracle version, source hashes, executable SHA, runtime, test counts, excluded cases and run logs must be materialized per qualifying run.

No hardcoded historical test count may be silently relaxed or replaced by fewer discovery requirements. New tests increment expected discovery. Historical baseline exceptions remain explicit. All source-only claims below are proposals, not code coverage claims.

## E.2 Test matrix

### A — Authority, registration and dispatch

| ID | Test | Expected result |
|---|---|---|
| AQ-A01 | In-memory `JSON` supplied without external grant | Admits exact value; no filesystem/network interaction |
| AQ-A02 | File outside an allowed root | Authorization failure before read |
| AQ-A03 | Absolute/relative path resolution with denied traversal | Cannot escape host grant |
| AQ-A04 | Duplicate provider/decoder/extractor identity registration | Explicit registration error; not last-wins |
| AQ-A05 | Ambiguous extension/MIME with no explicit decoder | Configuration error; no arbitrary selection |
| AQ-A06 | Unknown extension on HTTPS source | No hidden JSON default |
| AQ-A07 | Explicit strict JSON fails on comment-containing input | Typed syntax error; no automatic JSONC fallback |
| AQ-A08 | Two different credentials at one URL and cached responses | Cache partitioning; no cross-credential disclosure |
| AQ-A09 | Decoder attempts to obtain extra file/URL | No provider authority exposed to decoder |
| AQ-A10 | Unsupported provider/decoder on target platform | Explicit capability unavailable, not empty success |

### B — Provider stream and provenance

| ID | Test | Expected result |
|---|---|---|
| AQ-B01 | File with known bytes, source digest and stable locator | Exact digest, observed byte count and completion |
| AQ-B02 | Declared Content-Length smaller than actual | Observed bound enforced and contradiction reported |
| AQ-B03 | Late I/O error after many records | Build candidate fails; no publication |
| AQ-B04 | Producer yields enough rows for filter then malformed tail | Full completion/drain; failure retained |
| AQ-B05 | Task cancelled during chunk read | Distinct cancellation and cleanup, no success report |
| AQ-B06 | Directory filenames arrive in different enumeration orders | Deterministic record ordering/identity |
| AQ-B07 | Directory changes while scanning under snapshot-required profile | Revision failure or explicitly qualified snapshot method |
| AQ-B08 | One source ETag changes between pages | Revision mismatch; no synthetic snapshot |
| AQ-B09 | Weak ETag accepted under weaker profile | Consistency evidence explicitly weak |
| AQ-B10 | Source uses exact record key independent of row order | Stable locator and entry-ID mapping separation |
| AQ-B11 | Unreadable matching file in strict directory | Explicit terminal error, no implicit skip |
| AQ-B12 | Infinite empty chunk producer | Deadline/work/cancellation terminates, bounded state |

### C — Structural decoder and format fidelity

| ID | Test | Expected result |
|---|---|---|
| AQ-C01 | JSON number `9007199254740993` | Exact integer preserved |
| AQ-C02 | JSON decimal `0.1` | Exact number preserved, not IEEE-754 conversion |
| AQ-C03 | JSON duplicate exact object key | Native strict JSON rejection |
| AQ-C04 | Distinct Unicode scalar spellings of JSON keys | No unauthorized key canonicalization |
| AQ-C05 | JSON illegal UTF-8 and incomplete trailing data | Terminal decoding error |
| AQ-C06 | NDJSON empty line, multiline record, CRLF and missing final LF | Outcome follows pinned strict profile |
| AQ-C07 | CSV quoted comma, embedded CRLF, doubled quote | Exact parsed field text and source coordinates |
| AQ-C08 | CSV `00123`, `true`, `null`, date-looking token | All preserved as strings by default |
| AQ-C09 | CSV empty cell versus short row | Empty string distinct from absent, never implicit null |
| AQ-C10 | CSV duplicate headers | Explicit extractor error or selected declared disambiguation |
| AQ-C11 | CSV header-looking first data row | No heuristic header detection when profile says none |
| AQ-C12 | Markdown no front matter | Body admitted; metadata absent |
| AQ-C13 | Markdown YAML `---` and TOML `+++` front matter | Correct separately qualified grammar path |
| AQ-C14 | Malformed recognized front matter | Typed error, not empty metadata |
| AQ-C15 | Missing file timestamp | Absent, no wall-clock date insertion |
| AQ-C16 | YAML duplicate semantically equal tagged mapping keys | Rejected under YAML equality profile |
| AQ-C17 | YAML cyclic alias and expansion attack | Budgeted explicit rejection |
| AQ-C18 | TOML duplicate table/scalar or overwritten dotted path | Rejection, no last-wins data loss |
| AQ-C19 | TOML local date/time and nonfinite number | Preserved source-native or explicit normalization rejection |
| AQ-C20 | CBOR/MessagePack decimal beyond safe Double / duplicate key | No silent rounding or overwrite; explicit failure/profile |
| AQ-C21 | XML entity and external resource reference | No automatic filesystem/network entity expansion |
| AQ-C22 | Archive `../` path and expansion bomb | Confinement/resource error before publish |

### D — Extraction, normalization and JSONTransform

| ID | Test | Expected result |
|---|---|---|
| AQ-D01 | JSON root/object/array and explicit Pointer extraction | Declared record count/locations, no guessed shape |
| AQ-D02 | Source record repeated with duplicate provisional locator | Explicit collision handling |
| AQ-D03 | CSV mixed rows normalize to exact JSON numbers under a column plan | Correct conversion, parse error for malformed numeric |
| AQ-D04 | Missing, null and empty source fields | All distinct until declared mapping |
| AQ-D05 | `JSONTransform` filters and maps on normalized records | Uses public compiled engine; exact semantics |
| AQ-D06 | Structural transform returns zero results | Empty stream, not a JSON null record |
| AQ-D07 | Transform emits several values for one source record | Defined output locator lineage and source provenance |
| AQ-D08 | Unknown encoding/dialect after explicit decoder selection | Typed refusal; no permissive fallback |
| AQ-D09 | Filter demands more records via `input`/`inputs` | Same provided host cursor, no ambient I/O |
| AQ-D10 | Transform wrong-kind/resource failure | Not swallowed by content compiler as missing value |

### E — Schema and semantic qualification

| ID | Test | Expected result |
|---|---|---|
| AQ-E01 | Authored schema supplied | Compiler authority uses authored plan and validates candidates |
| AQ-E02 | Field declaration schema generation | Deterministic compiled schema; origin recorded |
| AQ-E03 | Inference from same data in different record orders | Same schema under deterministic policy |
| AQ-E04 | Mixed type observed across records | Explicit union/conflict, never first-type-wins |
| AQ-E05 | Field absent in some candidates | Requiredness follows declared policy, absent not null |
| AQ-E06 | Only null examples and empty array examples | Unknown nonnull/element domain preserved |
| AQ-E07 | Empty source with no field declarations | Explicit weak-schema/failure policy; not false strength |
| AQ-E08 | New source record breaks frozen schema | Refresh rejected unless explicit migration |
| AQ-E09 | Schema hint contradicts authored type | Hint logged, authored policy wins/fails; no shadow authority |
| AQ-E10 | `allOf`/`oneOf`/dynamic references with annotations | Correct effective branch descriptor or explicit ambiguity error |
| AQ-E11 | Missing or duplicate Content Entry identity | Candidate does not seal |
| AQ-E12 | Required author reference missing | Candidate does not seal; prior generation intact |
| AQ-E13 | Required HTML representation fails sanitizer/qualifier | Candidate does not seal |
| AQ-E14 | JSON export and transformed re-import | Qualification invalidated and required anew |
| AQ-E15 | Synthetic schema supplies no description | Accessor exists, empty string plus recorded origin |

### F — Safety, consistency, host boundaries and publication

| ID | Test | Expected result |
|---|---|---|
| AQ-F01 | Filesystem symlink escape, symlink swap and special-file path | Security rejection or explicitly unsupported safe profile |
| AQ-F02 | HTTP redirect to disallowed host/private IP | Policy failure; no credential leak |
| AQ-F03 | DNS rebinding/connect-peer mismatch | Denial under protected HTTP profile |
| AQ-F04 | Chunked transfer exceeds actual byte cap | Streaming denial before unbounded retention |
| AQ-F05 | JSON parse/alias/representation exceeds job quota | Terminal resource failure with bounded cleanup |
| AQ-F06 | Database query `SELECT` prefix with unsafe side effects | Denied by full read-only policy, not keyword sniff |
| AQ-F07 | Provider returns `data` plus partial GraphQL errors | Not reported as complete unqualified success |
| AQ-F08 | Failed generation follows valid previous generation | Prior generation remains byte/identity-consistent |
| AQ-F09 | Secret-bearing source URL/header appears in error | Redacted public diagnostic |
| AQ-F10 | Quarantine not explicitly configured | Invalid input causes complete candidate failure |
| AQ-F11 | Quarantine explicitly configured and under limit | Partiality, skipped locators and counts recorded |
| AQ-F12 | Same snapshot+plan+schema built twice | Deterministic canonical results under selected profile |
| AQ-F13 | Cache key varies by schema/format/credentials | No incorrect cross-policy cache reuse |
| AQ-F14 | Schema validator operational error vs invalid verdict | Separate dispositions; no false successful validation |
| AQ-F15 | Liquid template references source directly | No acquisition route in presentation API |

## E.3 Evidence-gated release gates (not sprint assignments)

| Gate | Proof obligation | Minimum disposition |
|---|---|---|
| AQ-G0 — contract baseline | Freeze constitutional rules, old-vs-new source inventory and exact Swift-JSON dependency | Source-linked architecture acceptance, no code claim |
| AQ-G1 — source seam | In-memory and file sessions, grants, source provenance, EOF/cancellation | Public consumer + failure injection |
| AQ-G2 — decode/extract | JSON, NDJSON, CSV and Markdown source records with exact distinctions | Format adversarial corpus, no lossy fallback |
| AQ-G3 — transform/schema seam | Public JSONTransform integration, mandatory compiled schema, frozen inference | Authored/declared/inferred sample suite |
| AQ-G4 — semantic seal | Identities, relationships, descriptors, representations and all-or-nothing commit | Failure-atomic generation tests |
| AQ-G5 — provider security | Filesystem confinement and any advertised network/database source profiles | Actual host-based security tests, negative probes |
| AQ-G6 — portability/safety | Native/release/concurrency/resource tests; Linux and qualified WASI scope | Evidence by target and runtime, no transitive assumptions |
| AQ-G7 — independent reproduction | Published product builds and runs outside root checkout with pinned version and fixtures | Reproducible source, API docs, manifests and qualification returns |

There is no requirement to support HTTP, SQLite, YAML or TOML in the first public implementation merely because future gates describe how they must eventually qualify. *Support and portability are per-product, per-profile and per-platform statements.*

## E.4 Return dossier requirements for future implementation review

- Base commit, branch, HEAD, exact patch summary, `Package.swift` product graph and source-content digest.
- Public API inventory and a separate external SwiftPM consumer (no `@testable`, package-private or copied source).
- Test functions/parameter cases, log/receipt links, historical counts preserved or transparently amended.
- For each adapter: implementation ID/version, format profile, normative corpus and adversarial case outcomes.
- Source, decoder and schema-consistency proof; at least one late-tail failure and one full-refresh rollback demonstration.
- Resource/retention/cancellation and security-limited examples, with unsupported dispositions clearly marked.
- Separate macOS, Linux, WASI, iOS target claims according to actual qualification.
- Performance comparison against explicit baseline where applicable; no unsupported speedup or hard RSS claims.
- Explicit known limitations and open decisions; no automatic merge, release tag or publication without an approval step.
