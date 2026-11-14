# Input scale and S04 binding

29 October 2026 · discussion proposals · full RC1 scope and an earlier Mac preview are agreed

The reference workloads remain proposals. The owner reports acceptance/start of the upstream1.8 request and has authorized independent M0 repairs, which have begun. No delivered S04 capability, adopted wire profile or dependency migration follows from that report.

## Input scale

We should choose representative workloads that a complete build must handle, rather than equate one record-count ceiling with supported input size. Record count, source bytes, value shape, metadata/index expansion, retained memory, staging and actual work all constrain a build. A small deeply nested value or expensive transform can cost more than many simple records.

The current CC08 lane is a finite resident-root implementation, capped at 1,024 records. Its 80-record long-key case used about43 MB of repeated proof reads and1.398 billion work units under an explicitly larger test policy. This is useful correctness evidence, not a stock-policy throughput claim.

Proposed acceptance workloads:

| Stage | Reference workload | Meaning |
|---|---|---|
| Earlier Mac preview | 1,000 records and about10 MiB of source JSON UTF-8 across one build | A real public workflow with representative modest record shapes, schema/identity qualification and readback. It must have a stock-policy usability witness. |
| Full RC1 | 100,000 records and about100 MiB of source JSON UTF-8 across one build | A bounded bulk-build reference workload on the qualified native store, with the required schema, index, metadata and evidence closure. It does not require every object to be resident simultaneously. |
| Boundary qualification | Exact/one-over tests for the actual selected profile, including record, byte, depth/key, work and staging ceilings | A cap is a rejection boundary, not a promise that every combination of maxima can succeed. The existing one-million-record build ceiling is not itself a one-million-record usability witness. |

Counts and source bytes apply to the whole build, not separately to every collection. The fixtures must define their shape and record raw input, delivered JSON, SCCV, artifacts and proof bytes separately. These figures are proposed workload targets, not new hard caps, latency guarantees or a claim that the present implementation can already admit them.

This choice points the public implementation toward bounded input/staging, one-row-at-a-time artifact output and bounded index/sort ownership. We can retain the resident lane as a reference and small-input path. Larger builds may need staged/replayable input and external sorting; no unbounded streaming claim follows. Required source tails still complete before acceptance.

Keep current policies and historical cost observations intact while measuring. If a reasonable reference workload cannot fit, first remove redundant work and use actual trusted successful-call accounting where available. Any new cost profile or changed default requires a separate explicit measured decision. Do not retry a failed call with larger options. Logical retained-byte accounting does not promise an identical RSS ceiling.

The user-facing choice is the intended workload tier. Private buffer sizes, sort organization and file layout remain implementation choices within the approved budgets and semantics.

## S04 has two distinct responsibilities

Materialization creates new owning JSON. Content must qualify the resulting target's schema, identity and semantic products. A view selects/reorders existing entries and must keep their original owners, metadata and lifetime.

For example, entries17 and42 may have identical JSON. Returning a JSON copy cannot tell Content which original entry was selected. Returning a validated reference to42 can. Equality or an id-looking data field cannot supply that authority.

At inspected public Swift-JSON revision `8557badef562cf2f059e964c113d4a7f60ecbe6c`, JSONTransform offers source compilation, bounded scoped execution, output handles and reports. We found no public compiled-program serializer or dedicated owner-membership result type. Its `tokens` limit counts query-language tokens, not Content members. Our selected Content pin is still older and unchanged.

## The two binding routes

**Upstream-owned program codec and membership API — revised proposed recommendation.** The active local Swift-JSON1.8 branch at `5e27899230262a8d61cf0a5fd7d71fed18e105ac` already has the public compiler/evaluator and execution reports. With its current development window, request a bounded source-definition codec and explicit indexed-selection boundary there, then qualify and deliberately select the accepted revision. This most directly follows S13's sibling-codec wording. [The concrete request draft](SWIFT-JSON-1.8-REQUEST-DRAFT.md) separates the two required additions, optional compile reports and acceptance work. This changes our recommendation, not the selected pin or an adopted decision.

**Versioned Content binding over the real public API — fallback proposal.** Persist an exact source-program definition and use a separate explicit selection-token protocol. The actual public JSONTransform compiler/evaluator remains the only engine. This avoids requiring serialization of its private compiled state, but needs a reviewed S13 amendment and S06 binding qualification before adoption.

The Content-owned fallback has three parts:

1. **Reproducible program definition.** Canonically encode exact source, declared variable names, known language/binding profile, selected engine revision and effective configuration/limits through Storage's existing gateway. Recompile through the public API on load/admission as needed. Do not normalize query source, serialize private bytecode or assign meaning to arbitrary JSON program resources. Changing source or a bound implementation/profile changes identity where its contract requires it.
2. **Explicit membership.** The coordinator supplies unqualified selection tokens bound to a complete declared population/candidate, alongside values in a separate selector input. The selector returns tokens or bounded ordinals through ordinary public JSON inputs/outputs. Stored content and atlas target bytes remain untouched. Content validates every result's population, generation/owner and ordinal before issuing view membership; stable-member and duplicate policies still apply. A returned changed row is not a view member.
3. **Owned execution and qualification.** Clamp actual call options under the real ancestor ledger, preserve first cause/cancellation/full failed-call debit, and retain outputs with real owners. A public-only consumer must prove exact values, plan reload/identity, duplicate-valued distinct members, unknown/foreign/out-of-range tokens, reject versus preserveOccurrences, deterministic order/ties, late failures and lifetime. A generic JSON result is unqualified input until those checks finish.

S06 expressly allows an explicitly reviewed alternative membership binding. S13 currently requires the qualified sibling program codec; a Content-owned source-definition codec therefore needs an explicit supersession decision. This is a proposed contract change, not an assertion that the current wording is already satisfied.

The next U01 step would fix the bounded upstream contract and public-only acceptance questions, then prove the actual selected implementation. If the proposed public API cannot support the required behavior or finite ownership, record that precise gap before integration. We would not approximate it, copy an evaluator, use package-private APIs or label the gate complete. No pin migration happens before that review.

## Current agreement and remaining proposal

- Adopt the preview and RC1 reference workloads above as targets to qualify, preserving all existing hard limits until a separately reviewed policy change.
- The bounded upstream request has been accepted and implementation started according to the owner's report. Actual profile review/public-only qualification remains required; keep the Content-owned binding as a separately reviewed fallback.
- Keep full RC1 scope and the earlier scoped Mac preview. Independent M0 repairs are authorized and have begun; the complete schedule remains uncommitted while scale/profile choices remain pending.
