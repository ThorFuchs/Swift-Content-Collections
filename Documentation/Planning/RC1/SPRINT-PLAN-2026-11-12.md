# Sprint plan toward RC1

**Status:** adopted working roadmap, 12 November 2026. The owner adopted the dependency-order correction in the [interim architecture audit](../../Reviews/2026-11-12-INTERIM-ARCHITECTURE-AND-DEPENDENCIES.md): a genuinely admitted plan and build identity precede source-envelope issuance. This updates the 29 October [roadmap draft](ROADMAP-DRAFT.md). It is a planning document, not an amendment to the specifications, a task-completion register, a commitment to dates or an authorization to publish. The [current implementation status](../../Implementation/CURRENT-STATUS.md), applicable contracts and task DAG remain authoritative for what exists. Historical planning files and evidence remain unchanged.

**Current selection:** The owner selected SwiftJSON 1.9.0 in [decision 0004](../../Decisions/0004-json19-production-selection.md). The root manifest and lock reflect that selection. Qualification of the selected root and independent transitive graphs remains in progress.

**Current assessment:** The [14 November RC1 readiness review](RC1-READINESS-2026-11-14.md) summarizes the actual implementation, fixed-graph Compiler build blocker, dependency position, scale risks and critical path without changing this plan's scope.

## Product and release goal

Swift Content Collections is a bounded content compilation and snapshot system. A trusted host supplies authorized sources and an explicit plan; Content completes source observation, qualifies schema and semantics, creates a sealed generation, and gives a reader a pinned, verified view. Hosts retain credentials and I/O authority; Content owns the provenance, policies, evidence and lifecycle connecting the stages.

The agreed release goal is the **full original CAP-01–CAP-15 scope**, preceded by a distinctly scoped Mac preview. The preview is a usable milestone, not a reduction of RC1. Keep the 16 root products, 27 ordinary/private implementation targets, 17 additional root test targets and 239 public ownership entries unless an explicit design decision changes them. Original specification packets, atlas targets, established persistent bytes and ownership boundaries remain intact.

## Starting point

- Core has meaningful ledger, identity and retained-ownership work. Acquisition has registered memory JSON and private coordinator/coverage routes; Schema has authored-root evidence; Storage has private value, tree, table, artifact and staged-memory primitives. Their successes are bounded by the particular source, policy and platform of their evidence. They do not yet form a public source-to-seal-to-pinned-read workflow.
- The Compiler, facade, CLI, SQLite store and multiple native providers/formats still have compile guards. A physical artifact pair or private coverage observation is not a semantic seal, public session, store, pin or reader.
- The root lock selects Swift-JSON 1.9.0 revision `f2a0d12da7028edfbcb0cb307f19a921a3a12d03`, with distinct v2 source/schema profiles and accounting, and old-profile byte verification. The engine constant is a declaration, not proof of the linked source. Actual independent consumer graphs select different transitive revisions and remain under qualification. See [selection notes](../../Implementation/JSON19-PRODUCTION-AND-RECORD-NOTES-2026-11-12.md) and [decision 0004](../../Decisions/0004-json19-production-selection.md).
- JSON 1.9's public Transform source-definition and indexed-selection interfaces were inspected in the [11 November ecosystem review](../../Reviews/2026-11-11-ECOSYSTEM-AND-RC1-REVIEW.md). This supersedes the old planning assumption that upstream delivery itself was pending. Content integration, a deliberately selected lock, accounting and complete S04 qualification are still open; confirm current upstream release/source identity again when starting that work. There is one evaluator: the actual public sibling.
- The reviewed Swift-SQLite candidate does not yet demonstrate Content's selected DELETE/EXTRA and private namespaced-engine profile. The separately distributed rich Liquid host also needs an actually reachable compatible graph and Content-specific qualification. See the [SQLite spike](../../Reviews/2026-11-11-SQLITE-COMPATIBILITY-SPIKE.md) and ecosystem review. Recheck sibling releases at execution time; neither observation is an adoption.
- The working tree contains authorized uncommitted implementation and pre-existing untracked planning/review files. Preserve and reconcile them; a clean source identity and actual external consumer are prerequisites for promotion, not a reason to discard the work.

## How to use this plan

A sprint is an outcome-based work package, **not a promise of a fixed number of weeks**. Split it into smaller changes when its acceptance witness cannot be reviewed at once. The next sprint can start independent preparation before its predecessor closes, but an acceptance dependency is never waived. Run affected meaningful tests with each change and expand to the required end-to-end matrix at each milestone. Record exact source, lock, toolchain, fixture and reached assertions; static checks, empty suites or an assigned task do not establish runtime acceptance.

### Sprint 0 — Reproducible baseline and JSON transition

**Goal:** make the current work reviewable and qualify the selected JSON 1.9 production graph and relevant independent consumer graphs.

- Reconcile and preserve the working tree; establish a clean reviewed source identity when ready. Run byte/scaffold and lock checks against actual resolved source. Preserve the original selected lock and v1 data evidence.
- Review the new v2 source/schema profile crosswalk and propagate the actual 1.9 accounting through all affected owners. Verify ancestor clamps, full failed-call debit, cancellation and the observed large-string native limit. Check that source declarations agree with each actual graph; do not present the declaration as runtime binary attestation.
- Verify the actual selected root and independently resolved consumer graphs, including a consumer that combines Content and Swift-JSON-Vapor. Inspect tag revisions and transitive changes rather than trusting resolver exit status. Qualify public compatibility and external access controls; future pin changes need corresponding source/profile and lock review.
- In parallel, refresh public-only JSONTransform and rich-host candidate probes, and start the Swift-SQLite profile/engine spike. These probes do not issue Content authority or change root dependencies.

**Done when:** a reviewer can reproduce the selected graph and old/new profile behavior from a clean source, with actual consumer locks and affected tests; any unavailable lane or incompatible graph remains an explicit gate. Until then the current root pin stays selected. This sprint advances M0/M1 and T00/T02/T03/T05/T07/T08/T15 preparation.

### Sprint 1 — Complete plan admission and authorized public source session

**Goal:** admit a genuine, minimal supported plan and take a real in-memory JSON source from host authorization through its build- and plan-bound, independently observable source envelope.

- Implement the necessary Compiler-owned authoring, complete eleven-section lowering/admission, frozen registry, effective policies and build-identity prerequisites for a deliberately small supported memory plan. Optional sections may be empty only where permitted; every required section and its dependency closure is understood and checked. Admission does not acquire or inspect source data. A structural check or invented revision cannot execute a source.
- Prepare the actual fixed Compiler target's build closure early, including its unconditional `_ContentURLSupport`, `_ContentHTMLSupport` and `CContentMedia` dependencies. A primitive plan may not request those runtime capabilities, but SwiftPM still builds the declared target edges. The 12 November target-build attempt reached and failed the `CContentMedia` scaffold guard; it did not reach or qualify the Compiler. Complete the real native/source/configuration work or separately review an explicit module-graph design change; do not bypass guards or silently change the 27-target graph.

- Implement the existing Acquisition-owned public specification, session and record/evidence surface using operation- and attempt-bound host grants, one-owner demand and real retained owners. Keep provider, decoder and extractor responsibilities separate; no ambient host I/O is conferred.
- Connect the real registered memory provider, JSON decoder and root extractor. Finish their actual tails, check matching attempts, coverage and consistency, and issue the immutable envelope only from the qualified coordinator. Provisional records and private coverage are not completion.
- Exercise exhaustion, repeated/concurrent operations, late malformed input, cancellation, failed cleanup, first-cause preservation, forged/foreign evidence and retained values after close through real owners and a public consumer.

**Done when:** an external consumer can admit the supported whole plan, bind a real build and source attempt, and observe a complete envelope after actual EOF and all required stage completion; no unadmitted, forged, foreign, failed or cancelled path can issue one. T08/T14 and applicable T03/T05/T07 support; final acceptance depends on relevant F04 ownership and Sprint 0's selected graph. Source-owner and plan-admission work can proceed independently in parallel until the qualified handoff.

### Sprint 2 — Real semantics and complete typed closure

**Goal:** execute the already admitted supported plan over completed source observations and build actual schema, semantic and artifact closure.

- Complete Schema-owned authored schema/descriptor provenance, required nonempty facets and associations, and Compiler-owned semantic evidence and typed artifact/table closure for the chosen primitive path. Preserve null/missing/wrong-kind, exact identity and retained metadata.
- Complete the execution-side Compiler contracts and canonical gateways under their existing owners. Any newly requested transform or capability remains subject to whole-plan admission and fails when unsupported. Prepare real URL/HTML/native support early if the selected Compiler slice requires it; do not remove guards for shells.
- Prove validation reports, including false verdict settlement, late source/semantic failure, mismatched bindings and rejection of forged or incomplete authority.

**Done when:** an external caller can execute the Sprint 1 admitted plan against its completed source, with complete typed cross-bindings and no fake semantic receipt. T07/T14 and relevant T03/T05/T08/T16 support; Sprint 1 supplies admitted plan and completed source evidence. Full S04 is Sprint 4, and remains required for RC1.

### Sprint 3 — Memory generation, seal and pinned read: Mac preview

**Goal:** deliver the first coherent public user journey, with explicit preview limits.

- Connect actual accepted source and semantic evidence to a process-resident generation, full artifact closure and the qualified seal issuer. Expose a genuine pinned read scope and bounded preparation, using owned complete values, metadata and continuations where applicable. Distinguish candidate, sealed-inactive, activation and output dispositions; never manufacture a seal from a physical hash or caller report.
- Build and run an independent public SwiftPM example on the qualified Mac arm64 tuple: ingest an explicit document and records case, apply an authored schema and supported primitive plan, seal a generation, open a pin and read/verify exact values and metadata. Show missing/null/wrong-kind, generation mismatch, duplicates, quotas, cancellation, late failure and lease lifetime. Required unavailable profiles fail visibly.
- Measure a representative stock-policy workload. The earlier proposal of **1,000 records / approximately 10 MiB** per build is a candidate acceptance target, not an adopted cap or a claim the resident implementation already reaches it. Record shape, policies, source/encoded/proof bytes, work and live ownership; decide any change through measured review.

**Done when:** the independent example and its negative cases pass from a clean source and actual lock on the stated Mac configuration, with an explicit preview feature/profile/scale claim. This is memory-only unless durable storage is separately qualified; no unimplemented optional capability is advertised. T05/T07/T08/T14/T18 as applicable. M2 preview; not full RC1.

### Sprint 4 — Actual S04 transforms and complete semantic plans

**Goal:** add real transform materialization and view membership without losing source ownership.

- Bind the selected public JSONTransform source-definition codec, evaluator, reports and finite indexed-selection channel to Content's complete plan codec and effective policies. Recompile/verify the real program as required; never serialize private sibling state or invent a replacement evaluator.
- Validate populations and owner-bound positions, ordering, duplicate policy, foreign/out-of-range results, incomplete selection, cancellation and lifetime. Materialized JSON is newly owned; views preserve the actual original member/metadata owners. Complete derivations, references, dependency/absence tracking, reuse and late-failure semantics required by the selected plans.
- Run the real public sibling and Content consumers, all eleven plan sections and relevant atlas pipelines/counterexamples. Record the finite population bounds and stock-policy behavior.

**Done when:** an admitted plan using required transforms can be encoded, reloaded, executed, validated, sealed and read through actual public owners, and invalid selections cannot gain membership or seal authority. T14/T15; depends on the qualified upstream interface/pin and Sprint 2's complete primitive plan. Independent binding work can run alongside Sprints 1–3. M3.

### Sprint 5 — Durable store and generation lifecycle

**Goal:** add real persistence, activation and pinned reads under an explicit SQLite profile.

- Complete the source/config/notice/symbol/allocator and generated `Native.lock` closure. Pursue the [joint Swift-SQLite-compatible profile](SWIFT-SQLITE-COMPATIBILITY-BRIEF-2026-11-12.md) under [decision 0003](../../Decisions/0003-sqlite-coordination-strategy.md); otherwise implement the currently specified private engine. A switch to WAL, system SQLite, different durability or a new dependency needs an explicit architecture decision and applicable specification crosswalk, not a wrapper or default change. The sibling response is captured in the [probe direction](SWIFT-SQLITE-PROBE-DIRECTION-2026-11-12.md): start with the existing private target, the current source candidate and a provisional private prefix; the proposal is not executed or adopted as a backend.
- Implement the actual S09 durable store: short transactions, DELETE/EXTRA and fullfsync where qualified, full-token activation CAS, idempotent operation journal, explicit pins, recovery and quiescent exclusive GC. Reuse the canonical Storage gateway and real semantic seal.
- Run concurrent writer/reader, crash/reopen, disk/full and fault-injected unknown-commit cases. Verify old/new/unknown dispositions, no blind retry, pin retention and safe collection.

**Done when:** a clean external consumer can persist, reopen, activate, pin and read a real sealed generation, and the actual engine satisfies the documented fault and namespace contract. T03/T05/T06; the full store depends on Sprint 3's seal/read model. Source/profile investigation starts in Sprint 0. M4.

### Sprint 6 — Complete sources and formats

**Goal:** bring the full specified source and format roster onto the same completion and ownership model.

- Implement confined filesystem, TLS/peer-aware HTTP and read-only SQLite sources with real capabilities, consistency and source-set/fanout/replay semantics. Add required JSON/NDJSON/CSV/TSV/text and native YAML/TOML/XML paths through the selected actual engines.
- Complete native source units, generated configs, allocator/namespace controls, notices and finite worker/queue handling. Cover native/platform availability without substitute parsers.
- Qualify full provider/decoder/extractor tails, exact numeric/key/order behavior, malformed late input, directory and SQL races, peer/redirect/retry policy, cancellation and cleanup.

**Done when:** every required source/format profile has real public consumer and failure/tail evidence for its applicable platforms. T03/T08–T13/T16; Sprint 1 supplies the session contract and Sprint 5's shared SQLite closure is required for SQLite sources. M5.

### Sprint 7 — Representations, resources and media

**Goal:** qualify the content products used by real applications, with their actual lifetime and provenance.

- Complete descriptor/facet/body/resource and representation associations, HTML/URL/Markdown qualification and all five required media profiles using the selected real engines. Bind effective policy, exact source/profile and reference time as required.
- Qualify placement/exposure prerequisites, resource ownership, native limits, allocator and worker behavior, cancellation, terminal failures and retention. No rendering-time ambient I/O or unqualified host report becomes authority.

**Done when:** public consumers can prepare the required owned representations and resources with complete semantic/physical closure and profile-specific positive and hostile tests. T01/T03/T05/T14/T16/T17; build support can start early, final receipts depend on semantic and source closure. M6.

### Sprint 8 — Facade, CLI and separate host integrations

**Goal:** make the complete lifecycle usable through the specified application surfaces.

- Finish explicit facade forwarding and all eleven CLI commands, strict named arguments, finite control files and grants. `prepare` creates the fresh durable mode-0600 operation file before mutation and ends sealed inactive; activation remains explicit. Preserve verify, export, no-replace output, partial stdout, signals and unknown-mutation dispositions.
- Qualify the separately distributed Liquid adapter and coordinated Vapor host against reachable, explicitly resolved rich-host dependencies. Verify the exact template registry, closed rich values, availability and propagation, plus an actual Content-issued exposure. Qualify JSONVapor composition separately. Root remains free of Liquid and Vapor dependencies.

**Done when:** independent library, CLI and separate host consumers execute the real intended journeys, including failed output/cleanup and access-control cases, under their actual locks. T18/T19; depends on the relevant Sprints 4–7 capabilities and an actual qualified rich-host graph. M7.

### Sprint 9 — Full RC1 qualification and review

**Goal:** turn the complete implementation into a reproducible, narrowly stated release candidate.

- Reconcile each applicable requirement, scenario and foundational rule with exact tests/fault hooks and source-bound evidence. Run all thirteen complete atlas cases and counterexamples, public/negative consumers, root-link/symbol and native closure checks, source notices and compatibility review.
- Execute required Mac arm64, Linux x86_64/arm64, iOS device/simulator interface and WASI Core lanes under their specified scopes; Intel remains discovery-only where the existing roadmap says so. Run optimized and applicable sanitizer configurations, meaningful adversarial/fault checks, and correctness-gated benchmarks. Missing or unavailable lanes remain open.
- Evaluate the proposed **100,000 records / approximately 100 MiB** RC1 workload with explicitly defined shape, bounded staging/sort/proof/result ownership and real policy counters. It is a proposed acceptance target, not an existing hard limit, promise of unbounded streaming or claim of current performance. Any policy/scale change needs an explicit measured decision.
- Freeze the reviewed source, fixtures, public APIs, lock and native identities, supported profiles, notices and evidence; reproduce from a fresh checkout. Present a concrete RC1 review. Tagging, publication, pushing and external messages remain separate actions.

**Done when:** every applicable full-scope gate has reviewed evidence, or an explicitly approved change defines any different claim; no partial preview, suite label, unexecuted lane or missing driver is promoted to a pass. T00/T03/T20/T21/T22 and all owning tasks. M8.

## Dependency and parallel-work view

```mermaid
flowchart LR
  S0[0: baseline and JSON] --> P1[1a: complete primitive plan admission and build identity]
  S0 --> A1[1b: source owner and session]
  P1 --> S1[1c: plan-bound source envelope]
  A1 --> S1
  S1 --> S2[2: semantics and typed closure]
  S2 --> S3[3: memory seal and pinned read]
  S0 --> S4[4: real S04]
  S2 --> S4
  S3 --> S5[5: durable store]
  S1 --> S6[6: sources and formats]
  S5 --> S6
  S2 --> S7[7: representations and media]
  S4 --> S8[8: CLI and hosts]
  S5 --> S8
  S6 --> S8
  S7 --> S8
  S8 --> S9[9: RC1 qualification]
```

Start native source/SQLite profile discovery, S04 public probes, rich-host graph review and platform discovery in parallel with the early spine. The arrows show acceptance dependencies, not a prohibition on earlier research or independent implementation. Sprint 8's host work may start before all upstream contracts settle, but the rich-host acceptance is separate from the Mac preview. Qualification starts with each sprint; Sprint 9 is the final full-scope reconciliation.

## Scope crosswalk and decisions to carry

| Full-scope capability | Primary sprint(s) |
|---|---|
| CAP-01 Core; CAP-14 operational contract | 0–9, continuously |
| CAP-02 authored plans; CAP-05 materialization | 2, 4, 8 |
| CAP-03 Acquisition; CAP-04 sources/formats | 1, 6 |
| CAP-06 derivations/dependencies; CAP-11 refresh/reuse | 4 |
| CAP-07 Schema/descriptors | 2, with later profile coverage in 6–7 |
| CAP-08 representations/resources | 7 |
| CAP-09 evidence/sealing; CAP-10 Storage/reading | 2–5 |
| CAP-12 consumers/hosts; CAP-13 CLI | 3, 8 |
| CAP-15 qualification/developer experience | 0–9, with final review in 9 |

The choices still requiring explicit review are (1) the actual JSON pin/profile and combined consumer graph, (2) the measured preview and RC1 input-scale targets and any resulting policy change, (3) the SQLite profile/engine decision if it differs from the current contract, and (4) the exact reachable rich-host graph. These are decision points for the work, not blanket approval gates for routine implementation. Preserve full scope while resolving them.
