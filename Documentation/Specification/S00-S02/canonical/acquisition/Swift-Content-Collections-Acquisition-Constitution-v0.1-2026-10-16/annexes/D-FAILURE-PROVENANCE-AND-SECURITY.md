# Annex D — Failure, Provenance, Consistency, Resources and Security

**Status:** proposed binding policy once constitution is ratified. This document states design targets, not certifications that a future Swift package has met them.

## D.1 The distinction that must remain visible

1. **Source integrity**: which exact bytes/records were observed, checked and admitted?
2. **Source consistency**: whether those observations correspond to one coherent source snapshot, and whether multiple sources share a snapshot boundary.
3. **Semantic qualification**: whether normalized values conform to a compiled Content Schema and additional content rules.
4. **Publication atomicity**: whether consumers see exactly one sealed generation rather than a partial collection of new and old entries.

These are four different claims. Passing one does not prove the others. A SHA-256 of received HTTP bytes establishes their identity but not their accuracy; a relational database transaction may establish database-local snapshot semantics but cannot impose a snapshot on unrelated file and HTTP inputs; and a sealed generation guarantees consistency of its own compiled output, not that remote content was simultaneously current.

## D.2 Proposed consistency profiles

| Profile | Required behavior | May be claimed when |
|---|---|---|
| `observedComplete` | All requested records completed; exact bytes/records admitted | Transport/decoder complete; versions may be unknown |
| `revisionChecked` | Source revision evidence checked before/after according to profile | Provider supplies revision checks and success evidence |
| `sourceSnapshot` | One coherent source snapshot within provider | Transaction/snapshot handle is proven across all needed source reads |
| `coordinatedSnapshot` | Multiple sources share compatible snapshot cut | Each provider exposes verifiable coordination; rare across heterogeneous sources |

Default should be `observedComplete` with explicit revision evidence. Higher profiles are opt-in and require proof. It is invalid to assume a stronger profile from an `ETag`, `Last-Modified`, filesystem timestamp or URL alone. `ETag` may be weak; [RFC 9110](https://www.rfc-editor.org/rfc/rfc9110) distinguishes strong/weak validators.

For paginated APIs, include cursor/token consistency evidence. If pages can reflect changing source state, declare it and either accept under a weaker profile or fail when a stronger contract is requested.

## D.3 Publication state machine

```mermaid
stateDiagram-v2
    [*] --> PreparedPlan
    PreparedPlan --> Acquiring
    Acquiring --> Decoded
    Decoded --> Normalized
    Normalized --> SchemaCompiled
    SchemaCompiled --> QualifiedEntries
    QualifiedEntries --> RepresentationsQualified
    RepresentationsQualified --> CandidateComplete
    CandidateComplete --> Sealed
    Sealed --> Activated
    PreparedPlan --> Rejected
    Acquiring --> Rejected
    Decoded --> Rejected
    Normalized --> Rejected
    SchemaCompiled --> Rejected
    QualifiedEntries --> Rejected
    RepresentationsQualified --> Rejected
    CandidateComplete --> Rejected
    Rejected --> [*]
    Activated --> [*]
```

Candidate completion additionally checks all required source sessions have finished, schema/transform/representation versions match the recorded build plan, required references resolve within the correct generation, and there are no unauthorized or unreported drops. Activation is a single logical atomic pointer/snapshot swap; its storage mechanics are an implementation decision.

### Quarantine is not default success

One optional, explicitly authored policy may quarantine certain bad records and publish only accepted ones, but only with: permitted failure categories, upper bound/count/fraction, audit trail for excluded locators, completeness classification, and an explicit user-visible “partial source coverage” status. This is a **future profile**, not an excuse for the first release to silently skip malformed inputs. Parsing errors that make record boundaries or completeness uncertain should usually fail the entire source, even under quarantine.

## D.4 Typed error taxonomy

| Category | Examples | Default outcome |
|---|---|---|
| Authorization | Path outside granted root; disallowed host; missing credential grant | Terminal failure |
| Source not found / unsupported | Unavailable file, unknown provider, unsupported scheme | Terminal failure |
| Transport | HTTP status, redirect violation, TLS, network timeout, DB connection | Terminal failure |
| Revision/consistency | Changed file during snapshot-required read; mismatched cursor pages | Terminal failure or explicitly weaker profile |
| Format syntax | JSON malformed, CSV invalid quote, TOML duplicate key, invalid YAML alias | Terminal failure |
| Ambiguous extraction | Duplicate headers, missing declared JSON path, array-vs-object | Terminal failure unless policy |
| Conversion | Invalid declared exact integer, nonfinite number with JSON-number target | Terminal failure |
| JSONTransform compilation/evaluation | Invalid plan, wrong kind, generator failure | Terminal failure |
| Schema compilation/validation | Bad schema ref, invalid candidate | Terminal failure |
| Semantic content | Missing ID, duplicate ID, unresolved required author, invalid representation | Terminal failure |
| Resource | Byte/record/work/depth/alias/diagnostic cap exceeded | Terminal failure, not caught as optional data absence |
| Cancellation | Host task cancelled or deadline reached | Terminal cancellation |
| Internal invariant | Ledger underflow, impossible runtime state, failure to retire resources | Terminal failure |

Exception policies must specify **which** error classes can be handled and whether doing so is consistent with the requested completeness profile. Operational failures (resource exhaustion, cancellation, and I/O) are not successful empty values.

## D.5 Budget and accounting model

One content build SHOULD have a top-level finite budget, with independently limited per-source and per-decoder scopes. The native JSON operations consume Swift-JSON's own finite limits; acquisition adds distinct dimensions the JSON engine cannot own, such as file count, redirect count, transfer bytes, record count, and decompression ratio. The composed system must enforce the effective minimum where bounds overlap.

Suggested metric dimensions (**names provisional**):

```text
sourceCount / concurrentSessions / filesVisited
wireBytes / decodedBytes / decompressedBytes / expansionRatio
sourceRecords / candidateRecords / ignoredOrQuarantinedRecords
perRecordBytes / stringBytes / numericDigits / depth
aliasCount / aliasExpansionNodes / formatTokens / parserWork
transformPlanBytes / transformWork / joins / retainedCollectionSlots
schemaCompilationWork / schemaEvaluationWork / descriptorInstances
representationOutputBytes / resourceReferenceCount
networkRequests / redirects / paginationPages / retries
diagnosticBytes / retainedLogicalBytes / totalWorkUnits / wallClockDeadline
```

No arbitrary claim that logical retained bytes equals process RSS. Remote server CPU, external provider implementations and OS syscalls are not automatically included in Swift-JSON's native instruction/work accounting. The host must impose additional time, concurrency and memory-risk limits appropriate to untrusted source workloads.

For actual streaming decoders, limit checks should occur **before** appending to retained buffers; reject a huge `Content-Length` early, but also verify actual received and expanded lengths. Any decompressor or alias expander must have separate expanded output caps. A maximum record count must not be bypassed by infinite empty chunks or a provider that never ends: include cancellation/deadline/work-unit checks.

## D.6 Provenance lineage

A canonical field's lineage should be inspectable in a report such as:

```text
collection: articles
entryID: introduction
field: title
sourceID: article-csv
sourceRevision: digest SHA-256:...
sourceRecord: logical CSV row 7, physical lines 8–9
sourceField: heading
operation: rename heading -> title
normalizationPlan: transform-plan-hash/version
contentSchema: content-schema-id/version
valueDigest: canonical exact JSON digest [qualified algorithm]
```

**Important:** source provenance is NOT the same as an entry's public schema metadata. User-facing Content Entry APIs MAY expose approved source references, but sensitive headers, raw credential-bearing URL query strings, file paths, private DB table names and full input payloads require explicit redaction/access controls. The compiler may record exact internal evidence with appropriate host policy; do not automatically publish it through Liquid `.$descriptor`.

Lineage should distinguish: source-generated metadata, authored schema annotation, inferred schema property, explicit normalization result, derived content and prepared representations.

## D.7 Caching and incrementality

A cache key must partition at least by source locator and authorization identity, source revision or bytes, provider/version, decoder/profile, extractor/plan, relevant request options and schema/transform versions. The exact mechanism may be a digest of a domain-separated canonical descriptor; never use an unqualified URL string alone. Credential changes can change response semantics even when URL is identical.

- A cache hit does not independently attest that a live source is still fresh.
- Cached bytes/records cannot be promoted directly to qualified Content Entries without the relevant current schema/plan identity and verification.
- Incremental recomputation is allowed only if dependency closure and relevant content inputs are demonstrably unchanged. A conservative full rebuild remains the baseline.
- Reproducible output must define deterministic ordering, serialization, schema/version pins and source byte/value hashes; environment time or random UUIDs must not leak into identity.
- Cache files and materialized resources inherit authorization and provenance constraints. No credential bytes in cache diagnostics.

## D.8 Filesystem threat model

Tests MUST include `../` traversal, symlink to outside root, symlink changes between checking/opening, hard-link alias policy where relevant, Unicode/case-fold collisions on target filesystem, directory mutation during iteration, device/FIFO/special files, unexpectedly huge files, and interrupted reads. A portable string path normalization library alone does not establish security confinement: use suitable host platform mechanisms (directory file descriptors/handle-relative operations where available), or expose an explicit unqualified/unsupported profile rather than overclaim.

## D.9 Network threat model

Authorize scheme, host, port, address ranges, TLS requirements, request method, redirects, response bytes, retry count, connection count and credential scopes. Enforce resolved destination IP policy **at actual connection** where possible, not only before a second DNS resolution. Deny unauthorized loopback/link-local/private destinations and cloud metadata ranges when not explicitly allowed; check IPv4 and IPv6, redirects and DNS rebinding. Where the selected client cannot enforce this reliably, either limit acquisition to trusted host-managed endpoints or reject with a capability-unsupported outcome.

**Standard guidance:** [OWASP SSRF Prevention Cheat Sheet](https://cheatsheetseries.owasp.org/cheatsheets/Server_Side_Request_Forgery_Prevention_Cheat_Sheet.html).

No HTTP request may come from a decoder as a side effect of parsing XML/YAML/Markdown. A renderer must not obtain the capability token.

## D.10 Database threat model

Require host-supplied connection configuration, read-only intent, bounded query parameters and a declared snapshot/cursor policy. Distinguish result row identity from scan order. SQLite query access should be controlled by read-only connection plus statement checking and policy for functions, extensions, attachments and virtual tables. `sqlite3_stmt_readonly()` detects **direct** mutation, but is not a complete sandbox—see [SQLite reference](https://www.sqlite.org/c3ref/stmt_readonly.html). A query with unknown ordering cannot establish stable record identities from row ordinal alone.

## D.11 Diagnostics and confidentiality

- Diagnostics carry categorized machine codes, source/field/row location, component versions, and where possible bounded human-readable messages.
- Never serialize credentials, tokens or full private documents into ordinary errors. Source excerpts must be a bounded, explicitly enabled diagnostic capability and redacted at source.
- Preserve separate outcomes for ordinary schema invalidity and operational evaluation failure. An invalid candidate is not equivalent to `JSONSchemaCompiler` failing due to missing registry resource or budget exhaustion.
- A sealed generation report records the successful inputs and source consistency tier; failed candidate reports remain inspectable without modifying active published content.

## D.12 Contractual negative examples

- A late malformed record after a `take(10)` cannot become a successful complete build unless the source contract explicitly declares partial/preview output (which cannot be sealed as complete content).
- A modified source with unchanged weak ETag cannot be assumed byte-identical unless bytes/revision evidence independently justify that claim.
- A client or database adapter stub returning `[]` does not represent successful extraction of an empty collection.
- A provider API response with `data` and partial errors cannot silently discard those errors.
- A renderer filter with access to network or files violates the Content Collections sealed-generation preparation profile even if general Swift-Liquid supports extensible filters.
