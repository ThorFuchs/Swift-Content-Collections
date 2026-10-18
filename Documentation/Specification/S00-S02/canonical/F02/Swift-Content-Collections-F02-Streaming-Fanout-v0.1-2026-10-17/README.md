# F-02 — One Streaming Source, Multiple Materialized Collections

**Swift Content Collections · Architectural boundary F-02 · 17 October 2026**

**Status:** Proposed logical architecture for review, not a shipped implementation, public API freeze, Swift 6.4 qualification, or accepted performance claim. **Scope:** resolve E2E-007 (UC-08), source selection coordination and fan-out. F-03 cross-source joins and semantic dependencies, F-04 weak-schema policy and F-05 remote source-consistency acceptance remain independent chapters.

## Executive decision

**One acquisition owner; one qualified format decoder per compatible projection group; one compiler-coordinated distribution of immutable admitted source units; independent per-target JSON views and materializations; one generation-wide commit barrier.**

The default is a *coordinated single pass with backpressure*. A finite, accounted spool is a fallback for retention or scheduling requirements; qualified replay is permitted only when a source's revision equivalence can be established. All modes must preserve the same selected target semantics, original source coordinates, completion obligations, and failure atomicity.

## Read order

1. [01-ARCHITECTURE-CONTRACT.md](01-ARCHITECTURE-CONTRACT.md) — one owner, branches, meaning and normative laws.
2. [02-FANOUT-PLAN-AND-SELECTION.md](02-FANOUT-PLAN-AND-SELECTION.md) — branch view, selector union and plan compilation.
3. [03-SCHEDULER-BACKPRESSURE-AND-BOUNDS.md](03-SCHEDULER-BACKPRESSURE-AND-BOUNDS.md) — finite scheduling, retention, failure.
4. [04-REPLAY-STAGING-AND-EVIDENCE.md](04-REPLAY-STAGING-AND-EVIDENCE.md) — qualification receipts and consistency scope.
5. [05-USE-CASE-CROSSCHECK.md](05-USE-CASE-CROSSCHECK.md) — all 13 original cases, including UC-08 full walkthrough.
6. [06-QUALIFICATION-MATRIX.md](06-QUALIFICATION-MATRIX.md) — planned tests, including adversarial scenarios.
7. [07-DECISIONS-AND-OPEN-QUESTIONS.md](07-DECISIONS-AND-OPEN-QUESTIONS.md) — proposed decisions, unresolved API gates.
8. [08-ILLUSTRATIVE-SWIFT-AND-MANIFEST.md](08-ILLUSTRATIVE-SWIFT-AND-MANIFEST.md) — API-shaped non-executable contract.
9. [09-COUNTEREXAMPLES.md](09-COUNTEREXAMPLES.md) — actual reasons naïve fan-out fails.
10. [10-BASELINE-CROSSWALK.md](10-BASELINE-CROSSWALK.md) — reconciliation with earlier constitutional work and Swift-JSON.
11. [MODEL-RESULTS.md](MODEL-RESULTS.md) — narrow executable synthetic model proof and limitations.
12. [VALIDATION-REPORT.md](VALIDATION-REPORT.md) — packaging and source-attributed checks.

Illustrations: [routing topology](diagrams/coordinated-routing.mmd) and [completion barrier](diagrams/completion-barrier.mmd). Test model: `python3 proof/test_fanout_model.py`. All fixtures are invented test examples, not production source capture or measured benchmarks.

## Conventions

- **Source**: host-authorized physical or logical source, `SourceID` and attempted acquisition.
- **Projection group**: one compatible provider/format/decoder profile and one coordinated selection plan over a qualified acquisition attempt. Two incompatible projections are not silently combined.
- **Branch**: one independently authored *target input view* and materialization plan. One source may feed many branches; one branch may depend on several sources in later F-03.
- **Source JSON view**: the branch-specific logically selected JSON value/sequence. It need not be fully resident or identical to the union-pruned parser stream.
- **Source fact binding**: F-01's separately allowlisted `origin` values, aligned with each contributing source unit.
- **Receipt**: immutable proof of *declared* completion/capabilities, never a claim beyond observed scope.
