# F-05 — Normative-Proposed Rules and Implementation-Open Questions

**Status:** review proposals only; not asserted to have been integrated into the original constitution or implemented in Swift. IDs are namespaced `SCC-F05-###` to avoid renumbering older AC/F01–F04 rules.

## Normative-proposed rules

**SCC-F05-001 — Four evidence planes.** Coverage, consistency, qualification and activation MUST be independently represented and tested. No one plane MAY silently upgrade another.

**SCC-F05-002 — Authored atomic scope.** Each build MUST declare its complete atomic generation scope, all required sources/branches and target root modes before acquiring source data.

**SCC-F05-003 — Source selector commitment.** The accepted source scope, projection profile, selector version and format policies MUST be bound to the build plan and source evidence.

**SCC-F05-004 — Whole-source truthfulness.** Whole-source verification MUST require full declared universe enumeration/framing/EOF checks and all appropriate terminal provider, decoder and extractor completions.

**SCC-F05-005 — Selected-scope truthfulness.** Selected-scope verification MAY be accepted only when explicitly permitted and reported as selected scope. It MUST NOT imply unexamined data are valid.

**SCC-F05-006 — Fan-out delivery closure.** All F02 required branches MUST receive exactly their declared views; source selector union MUST NOT change branch-specific projected JSON semantics.

**SCC-F05-007 — Triple source completion.** Provider, decoder and extractor completion evidence MUST be separate; a target-transform end event MUST NOT substitute for source completion.

**SCC-F05-008 — Integrity semantics.** An observed digest MUST NOT be represented as a verified expected digest or authentication; transport completion, digest verification, source revision and source snapshot MUST be separate.

**SCC-F05-009 — No snapshot fabrication.** Matching ETags, response statuses, filenames, timestamps or observed hashes MUST NOT be promoted into coordinated cross-source snapshots without a qualified witness.

**SCC-F05-010 — Consistency as evidence predicates.** The seal MUST retain the actual consistency evidence vector; consumer policy MUST evaluate independent requirements, not infer a total strength score.

**SCC-F05-011 — Trustworthy coordination.** Strict coordinated-snapshot requirements MUST be satisfied by verified, scoped, trusted coordination evidence, not a matching human-authored label.

**SCC-F05-012 — Freshness separation.** Source freshness/currentness MUST NOT be conflated with acquisition completeness, revision equality or generation immutability.

**SCC-F05-013 — Plan/build receipt binding.** Every completion/qualification receipt MUST match the same build, plan and relevant stage/input-version identities. Untrusted callers MUST NOT be allowed to forge passing receipts.

**SCC-F05-014 — All materializations settle.** Exactly all required target roots MUST complete under their authored `document` or `records` modes before the generation can seal.

**SCC-F05-015 — Target-schema exclusivity.** Each owning root MUST have one compiled target schema; no source schema MUST be implicitly adopted as a competing target authority.

**SCC-F05-016 — Bootstrap honesty.** F04 initial inferred-schema conformance MUST be identified as synthesis integrity, with an inference weakness report and explicit minimum-strength policy.

**SCC-F05-017 — Atomic schema freeze.** A newly accepted bootstrap schema MUST freeze and become authoritative only with activation of the same generation; concurrent bootstraps require CAS/rebase handling.

**SCC-F05-018 — Frozen authority on refresh.** A later refresh MUST use its selected prior frozen schema or explicitly authorized evolution; implicit re-inference to avoid a failed validation is forbidden.

**SCC-F05-019 — Semantic qualification.** Identity uniqueness, declared reference checks, required views, metadata inheritance, and qualified representations MUST pass independently of target JSON Schema.

**SCC-F05-020 — Dependency closure.** The gate MUST validate positive, absent and membership dependencies or conservatively invalidate/recompute any stage whose narrower dependency correctness cannot be shown.

**SCC-F05-021 — Finite resource honesty.** All acquisition, fan-out, transform, join, inference, schema, staging, retries and seal work MUST obey explicit finite applicable budgets; excess is failure, not silent truncation.

**SCC-F05-022 — Immutable artifact closure.** A seal MUST cite available immutable target roots, schema resources, indexes, representations, descriptors and assets whose encoding and digest verification are qualified.

**SCC-F05-023 — Seal before activation.** Sealing MUST establish an immutable completed candidate independently of choosing it as active. An unactivated seal MUST NOT be visible as current content.

**SCC-F05-024 — Atomic generation selection.** Activation MUST be one version-checked atomic commit of generation authority and schema pins, not per-collection partial promotion.

**SCC-F05-025 — CAS conflict discipline.** Activation from a stale predecessor MUST fail or undergo explicit requalification; no automatic last-writer-wins override.

**SCC-F05-026 — Pinned reader generation.** A consumer MUST pin one generation across all collection/descriptor/view/resource references in its declared read scope.

**SCC-F05-027 — Fail-closed rollback.** Failure/cancellation before activation MUST preserve the previous active generation and schema authority; cleanup/diagnostics MUST NOT publish partial results.

**SCC-F05-028 — Crash-qualified storage.** Each supported storage backend MUST prove activation atomicity, recovery and availability of referenced immutable artifacts under its stated crash/durability assumptions.

**SCC-F05-029 — Safe retention.** Superseded generations and blobs MUST be retained while any qualified reader pin, lease or retention rule requires them; garbage collection MUST NOT invalidate live handles.

**SCC-F05-030 — Publication boundary.** Content Generation activation MUST NOT be represented as atomic website/files/CDN publication. A host publisher requires its own release contract.

**SCC-F05-031 — Reproducible evidence.** The seal MUST record content encoding/hash algorithm identity, compiler/adapter/transform/schema versions, nonsecret plan scope and exact relevant policy versions.

**SCC-F05-032 — Audit confidentiality.** Public manifests/logs MUST NOT expose source credentials, signed URLs, private absolute paths, sensitive revision tokens or unredacted source content by default.

**SCC-F05-033 — Distinct error outcomes.** Invalid data, insufficient consistency, incomplete scope, seal-integrity error, activation conflict and publication error MUST remain distinguishable.

**SCC-F05-034 — No silent source-schema gate.** Whole/selected source framing validation is mandatory per declared coverage; an upstream domain JSON Schema conformance check remains optional unless explicitly authored.

**SCC-F05-035 — Replay equivalence.** Multi-pass source reads, cached snapshots or F02 staging MUST carry checkable equality/coverage evidence and may not silently mix mutable input revisions.

**SCC-F05-036 — No unsupported portability promise.** Platform-specific filesystem durability, SQLite WAL, secure temporary storage, and network consistency claims MUST be explicitly qualified per target and host capability.

## Implementation-open questions

| ID | Open question | Provisional owner / gate |
|---|---|---|
| O01 | Choose or abstract the persistent generation store and its transaction boundary | Swift core/storage design |
| O02 | Qualify exact JSON artifact byte encoding and hash semantics, especially exact numerics | Swift-JSON + storage |
| O03 | Decide what immutable schema, descriptor, index and body blobs are in manifest closure | Content compiler |
| O04 | Define durable multi-process generation pin/lease and crash-safe garbage collection | Generation store |
| O05 | Decide whether a sealed-but-unactivated generation may be retried after predecessor change | Store/consistency |
| O06 | Define CAS idempotency and ambiguous acknowledgment handling after commit | Generation store |
| O07 | Implement and test provider terminal receipt issuers that untrusted plugin code cannot forge | Acquisition/security |
| O08 | Formalize selected-scope universe closure for folders, cursors, ranges and evolving APIs | Providers |
| O09 | Establish which HTTP API revision/snapshot token semantics are acceptable in each profile | Provider profiles |
| O10 | Design real coordinated-snapshot witnesses across independent sources, if supported | Host adapters |
| O11 | Decide optional freshness attestation without clock or wall-time ambiguity | Host |
| O12 | Translate F02 fan-out receipts to required source/branch closure in Swift | Compiler/F02 |
| O13 | Translate F03 negative/membership dependency coverage into reusable proof fingerprints | Compiler/F03 |
| O14 | Connect F04 inference-strength reports and version-pinned schema authority to activation | Compiler/F04 |
| O15 | Qualify full Draft 2020-12 effective descriptor annotation behavior | Content Schema |
| O16 | Qualify required representation safety for text, HTML contexts and resources | Representation adapters |
| O17 | Define resource quotas for staging/manifest verification and full-generation activation | Resource accounting |
| O18 | Qualify crash and power-loss behavior on macOS/Linux storage configurations | Storage/platform QA |
| O19 | Scope WASI targets without assuming a durable FS or SQLite locking | Platform QA |
| O20 | Define atomicity domains for multiple independent publication scopes and host release pointers | Host integration |
| O21 | Decide policy for corrupted active blob detected on later reader open, recovery and audit | Integrity/recovery |
| O22 | Establish a concurrency/throughput benchmark for 100k+ entries with reusable immutable artifacts | EngineBench/Content QA |
| O23 | Distinguish true provider snapshot evidence from repeated-read digest equality in immutable capture paths | Provider/consistency |
| O24 | Plan migration of on-disk manifest/schema format versions | Storage lifecycle |

**Rule count: 36. Implementation-open question count: 24.** These numbers count proposed architecture content, not implemented tests or ratified code interfaces.
