# Delivery-sized sprints to the first real Content exposure

**Working proposal, 14 November 2026.** This is a delivery breakdown of the
adopted [RC1 sprint plan](SPRINT-PLAN-2026-11-12.md), informed by the actual
code and scoped evidence. It does not amend the specification, accept an
unexecuted capability, change the 16-product/27-target ownership graph, or
reduce the agreed full RC1 scope. The earlier Mac preview remains a distinct
milestone. Historical packets, earlier plans and returns remain unchanged.

## What the previous work delivered

The earlier numbered sprints were outcome-sized phases, not a sequence of
completed, time-boxed iterations. Work crossed their boundaries. The table
distinguishes useful delivered pieces from each phase's original exit criteria.

| Earlier phase | What is actually present | Status against its original outcome |
| --- | --- | --- |
| Sprint 0: baseline and JSON transition | Swift-JSON 1.9 selected in root; old profile preserved; real root and independent harness locks recorded; scoped target, harness and consumer checks. | **Partial.** The current tree is dirty, the independent locks have transitive differences and a reproducible current clean-source/consumer qualification remains open. |
| Sprint 1: plan and source | Private plan/section digest observations and stage scheduler; authorized memory/JSON route, provisional session/records, real terminal witnesses and private bounded concurrent cleanup. Latest Acquisition harness passed 215 tests in its stated Mac debug scope. | **Partial.** No complete admitted eleven-section plan, public source opener/final lifecycle or plan-bound completed source envelope. The Compiler target is guarded. |
| Sprint 2: semantics and closure | Actual authored-root JSONSchema work, private root descriptor/schema identity evidence, finite artifact/identity/directory mechanisms and semantic-row primitives. | **Partial.** Complete schema/descriptor provenance, required facets and associations, typed semantic closure and owning acceptance are not established. |
| Sprint 3: memory generation and reader | Bounded private memory object staging, verified values/artifact pairs, continuation and retained Core carrier foundations. | **Not delivered as a workflow.** No accepted semantic generation, qualified seal, public pin or reader; no Mac preview has passed. |
| Sprint 4: S04 transforms | Swift-JSON 1.9 contains the inspected public interfaces; upstream probes and root selection exist. | **Content integration open.** No complete plan-bound program codec/evaluation/membership route or S04 qualification. |
| Sprint 5: durable store | Private physical codecs/staging and a documented Swift-SQLite profile investigation. | **Open.** No qualified private SQLite engine, durable store, activation journal, recovery or GC. |
| Sprint 6: sources and formats | Real bounded memory byte cursor, JSON decoder/extractor, operation grants, private completion witnesses and cleanup. | **Partial.** The public source lifecycle and the wider provider/format roster and tail/race qualification remain open. |
| Sprint 7: representations and media | Retained exposure/descriptor prerequisites, Lexbor source/prefix experiments, bounded HTML output and PNG framing checks. | **Open.** No qualified strict HTML wrapper, complete media engines/receipts, source closure or Native.lock. Fault injection found unsafe allocation-failure behavior in the tested Lexbor approach. |
| Sprint 8: facade, CLI and hosts | Public request and carrier declarations; separate adapter seed resolves Liquid 2.0; independent upstream and sibling graph observations. | **Open.** Compiler/facade/CLI/adapter guards remain; no Content-issued exposure or Content–Liquid–Vapor journey. |
| Sprint 9: RC1 qualification | Scoped static, runtime, external access, source and lock evidence; original bytes and historical returns retained. | **Open.** No complete current source identity, platform/feature matrix, native closure, full fault programme or release qualification. |

Earlier CC01–CC08 work was also real but deliberately narrow: Core and ledger
foundations; Crypto; private SCCV value encoding; SCCK byte trees; ordered
tables; a finite value directory; typed root/directory artifact pairs; and a
private identity index. Each has its own recorded revision, scope and Mac
debug evidence under `Evidence/runs/cc01` through `cc08`. Those returns are
not public store, reader, semantic seal or release acceptance. The later F01–F04
work added byte-preservation, ledger and retained-owner improvements; F04's
physical artifact owner integration is private, not a whole-product issuer.
See the [current status](../../Implementation/CURRENT-STATUS.md),
[resident owner status](../../Implementation/core-resident-ownership-status-v1.json),
[schema identity status](../../Implementation/schema-identity-evidence-status-v1.json)
and [latest source cleanup](../../Implementation/SOURCE-CONCURRENT-FINAL-2026-11-14.md).

## Planning assumptions and honest sizing

- One sprint is a **delivery box of roughly one to two working weeks**, with
  one named owner, one reviewable result and a real pass/fail witness. A large
  row below is deliberately split into sequential boxes; a blocked box can end
  with a precise reproduced blocker, but that does not satisfy its feature exit.
- The ranges below are **rough effective engineer-days**, including focused
  tests and review preparation, not measurements of past velocity. Git
  commit dates and test counts do not reveal actual engineering effort or
  predict future throughput. These are planning envelopes, not promised dates.
- Assume one effective Content owner, a qualified Mac host, available disk and
  dependencies, and timely reviews. Independent owners can overlap work, but
  elapsed time is not reduced by pretending one person can execute two full
  sprints at once. The native failure path and full typed semantic closure are
  especially uncertain and may require more iterations.
- A planning envelope for Content's work through the first host handoff is
  **about 20–32 working weeks with one effective full-time Content owner**, not
  a commitment. This includes a provisional native-closure range and ordinary
  review/fault work; sibling integration effort and waiting time are additional.
  It excludes a durable store and the remainder of full RC1.
  Parallel, genuinely staffed work could shorten elapsed time. Re-estimate
  after the first native feasibility box and the first typed-plan box; a failed
  native strategy can extend the critical path materially.
- The previously discussed 1,000-record/about-10-MiB preview workload is a
  **measurement candidate**, not a current guarantee. The memory route's
  per-source and shared-ledger limits apply as implemented. Select a small real
  fixture for the first end-to-end witness, then measure a representative shape
  and review any policy or scale change separately.

## Proposed delivery boxes

Dependencies named below govern acceptance, not whether preparation may run
in parallel. Time ranges are intentionally coarse and non-additive when work is
actually staffed concurrently.

| Box | Owner; expected effort | Reviewable deliverable and exit witness |
| --- | --- | --- |
| **P0 — Reproducible current baseline** | Content; 2–5 days | Preserve and review the current working tree; establish a clean source identity and actual root/consumer lock mapping. Re-run affected build and consumer checks from that identity, document transitive differences and available host/disk. Exit: another reviewer can identify exactly what was tested; no feature is promoted by cleanup alone. |
| **P1 — Native feasibility and decision** | Content native owner; 4–8 days, alongside P3/P4 | Trace every unconditional Compiler native edge. Reproduce the actual Lexbor allocation failure and test a bounded, ownership-correct remedy or a separately reviewable graph alternative; inventory media/URL work. Exit: a source-bound feasible implementation route with fault evidence and an explicit unresolved list. A failed spike is a valid result, not a cleared native gate. A graph/contract change requires a recorded decision before implementation. |
| **P2 — Compiler build closure** | Content native owners; provisional 15–30+ days across multiple boxes, after P1 | Prepare and implement the actual source units, configuration, namespacing, allocator/lifetime and notice closure required by the existing HTML, URL and media targets, with a real Native.lock. Replace each guard only when its owned behavior and relevant hostile/fault checks pass. Exit: actual root Compiler dependency targets build and qualify on the stated Mac tuple; no shim or unqualified backend is substituted. Exact cost depends on P1. |
| **P3a — Typed plan sections and registry** | Content Compiler/Storage; 5–10 days | Implement and test a bounded set of real typed section/configuration codecs and frozen registrations needed by the primitive memory plan, using the existing canonical gateway. Exit: exact bytes, identity, defaults, unknown/duplicate/unsupported refusals and ownership tests; no admitted plan is issued yet. |
| **P3b — Complete supported plan admission** | Content Compiler; 5–10 days after P3a and P2 for root build | Assemble and validate **all eleven** required sections, typed references, producer graph, policies and build identity for a small supported plan. Every section is understood; an empty one is allowed only where specified. Exit: a real root Compiler build and independent consumer admit and reload that plan; forged, missing or unsupported inputs fail. Required S04 programs fail admission until the real binding is qualified. |
| **P4 — Public memory source lifecycle** | Content Acquisition/Formats; 5–10 days, can prepare alongside P1–P3 | Complete the coordinator/opening, operation-bound host authorization, public next/abort/finish lifecycle and real cleanup for the memory/JSON profile. Exit: actual public or, where plan admission is still required, explicitly nonissuing package-level lifecycle tests cover EOF, malformed tail, reentry, cancellation and retained owners. Do not bypass the admitted-specification boundary to make the public test pass. |
| **P5 — Plan-bound source envelope** | Content Acquisition + Compiler; 5–10 days after P3b/P4 | Bind actual provider, decoder, extractor, attempt, scope/coverage and consistency facts to the admitted plan/build. Exit: a separate public consumer receives an envelope only after all required stages finish; late failure, foreign/forged facts and cancellation cannot issue one. |
| **P6 — Schema and semantic closure** | Content Schema + Compiler + Storage; 10–20 days across one or more boxes after P5 | Complete the selected plan's authored schema/descriptor provenance, required facets/associations and typed artifact/table closure with real validation. Exit: positive document and records cases plus false schema verdict, wrong-kind, missing/null, foreign evidence and late-failure tests; no caller report can mint acceptance. |
| **P7 — In-memory seal and pinned reader** | Content Compiler + Storage; 10–20 days across one or more boxes after P6 | Produce a real accepted in-memory generation and restricted seal, then a public bounded read scope with an actual generation pin and retained values. Exit: an independent clean-source Mac consumer builds, seals and reads both document and records; pin lifetime, close, quota and cancellation cases pass. This is the first narrow Mac-preview candidate, not durable-store or full RC1 acceptance. |
| **P8 — Exposure preparer and issuer** | Content Storage/Core; 7–15 days after P7 | Turn explicit requests against the real pinned reader into a fully verified, resident prepared exposure and corresponding report, under effective limits and leases. Exit: actual issuer tests cover required/missing/null, membership, representation policy, failure atomicity and lifetime, plus public and negative consumers. No fabricated handles. |
| **P9 — Liquid projection and Vapor witness** | Content adapter + Swift-Liquid + Swift-Liquid-Vapor; Content 7–15 days, Vapor integration separately estimated after handoff | Project only the actual issued exposure through the selected, qualified Liquid interface; retain provenance and lifetime, explicit numeric/visibility policy and bounded ownership. Provide exact source/lock/fixture/public-call identities to the Vapor owner. Exit: independent adapter consumer and real Vapor end-to-end test use the same issued exposure, with error and lifetime cases. The sibling's existing graph tests are preparation, not this witness. |

P0 should begin immediately. P1 is the first schedule-risk reduction; P3a and
P4 can proceed independently while it runs. P2 must actually close before
P3b's root Compiler witness under the current graph. P5 is the first join of
plan and source; P6–P8 then form the producer critical path. P9 can prepare
against the public contract, but its real integration acceptance waits for P8.
If P1 shows the current graph cannot be closed plausibly, prepare a concrete
alternative and contract crosswalk for review rather than silently changing
ownership or disabling a guard.

## Beyond the first host witness: full RC1 remains intact

The boxes above are an execution plan for the first real exposure, not the
whole release. Continue the adopted [Sprints 4–9](SPRINT-PLAN-2026-11-12.md)
with separately sized boxes for actual S04 transform integration; qualified
private SQLite and durable activation/pins/recovery/GC; the remaining source
and format roster; representations/resources and all required media profiles;
the facade and eleven-command CLI; and the full platform, atlas, fault,
sanitizer, independent-consumer, performance and release evidence. The
Swift-SQLite sibling can work on its compatible engine profile in parallel;
it is not an adopted backend or a dependency of the initial in-memory seal.
Liquid and Vapor remain separately distributed and outside root dependencies.
No RC1 calendar estimate is credible until P1, the first typed-plan box and a
representative end-to-end cost measurement reduce the dominant unknowns.

## Working agreements for every box

Each box starts with its exact scope and current source/lock identity. Finish
with running code or a concrete blocked finding, the actual positive and
negative assertions, preserved failure logs and a reviewable diff. A private
primitive may be accepted only for the private scope exercised; it cannot be
counted as completion of its surrounding public service. A zero-test run,
unavailable host, unchecked dependency graph or assigned task is not a pass.
Do not publish, push a release or message another owner merely because a box is
planned. When P8 actually produces an accepted generation, pin and exposure,
the existing Vapor handoff can supply its exact source/lock identities, public
calls, fixture and ownership/lifetime contract.
