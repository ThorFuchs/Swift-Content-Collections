# F-05 — Source Coverage, Consistency and Generation Sealing

**Status:** proposed logical constitution v0.1; executable *Python* acceptance and transactional-storage oracles; not a Swift implementation, proof of power-failure durability or proof of cross-provider consistency. **Date:** 2026-10-17.

## Constitutional decision

A `ContentGeneration` may become active **only** after an issuer-controlled, plan-bound acceptance gate establishes the declared source coverage, the explicitly required consistency properties, complete transformation/qualification, dependency closure, resource-limit conformance, and integrity of every immutable referenced artifact. Sealing establishes a *completed immutable candidate*. Activation selects it atomically for future readers by a version-checked commit. A reader pins **one** generation for all collection lookups. Downstream website publication has its own separate boundary.

**Four independent evidence planes** must not be collapsed:

1. **Coverage:** exactly which source units were selected, examined, validated, dispatched, and completed; whether this covers the whole source or an explicitly delimited selection.
2. **Consistency:** whether each source was read stably, pinned to a revision, held in a source snapshot, and/or belongs to a genuinely coordinated multi-source snapshot. These claims are independent of coverage.
3. **Qualification:** how many declared targets exist, whether their transforms, target schemas, identities, references, views, derived content, representations and dependency proofs completed. Inferred first-run schema self-conformance is a synthesis integrity check, not independent source correctness.
4. **Activation:** immutable artifact closure, a sealed manifest, a compare-and-swap generation selector, pinned-reader semantics, and failure recovery.

No hash, timestamp, unchanged filename, HTTP status, result count, schema self-test, or successful stage callback can substitute for a missing obligation in any other plane.

## Source-to-seal pipeline — accepted logical decomposition

```mermaid
flowchart TD
  Source[Authorized source] --> Select[Source-native select / prune]
  Select --> Projection[Exact Source JSON + evidence]
  Projection --> Transform[Authored JSONTransform materialization]
  Transform --> Root[Target JSON: document OR records]
  Root --> Schema[Target schema authority + compilation]
  Schema --> Semantics[Identity / references / derived views / representations]
  Semantics --> Candidate[Complete candidate and evidence ledger]
  SourceProof[Source receipts: coverage / consistency] --> Gate{F05 acceptance gate}
  Candidate --> Gate
  Gate -->|reject| Old[Preserve previous active generation]
  Gate -->|accept| Seal[Immutable sealed manifest]
  Seal --> CAS[Atomic compare-and-swap activation]
  CAS --> Readers[Generation-pinned Swift / Liquid / publishing readers]
```

All arrows may have streaming implementations. A logical schema/root does **not** imply building complete in-memory JSON arrays; sorts, joins, validation or global derivations may need finite staging under F02/F03/F04 budgets.

## One acceptance gate; no magic global transaction

The gate checks **matching build and plan identities** on every receipt and checks that receipts come from the designated trustworthy stage issuers. It computes closure across all expected source IDs, projection groups, fan-out branches, target roots, schema revisions, semantic dependencies, required representations, and immutable assets. Missing or extra unrelated receipts do not silently count toward closure.

A configuration may permit *selected-scope* source completion and accept ordinary per-source acquisition with no common upstream snapshot, provided those weaker claims are explicitly visible in its seal. A stricter application may require whole-source verification, pinned source revisions, or a genuinely coordinated snapshot. The coordinator is **not allowed to upgrade observed evidence to satisfy policy**.

### Results and invariants

- A `ContentCollection` remains one declared `document` or `records` JSON root. An internal dependency/proof DAG is **not** a third content topology.
- Exactly one compiled Draft 2020-12 **target schema** qualifies each owning collection. Source-level schema validation remains optional and is not an F05 prerequisite.
- An F04 inferred-bootstrap schema may freeze in the **same activated generation** as its first admitted target. On refresh, the pinned prior schema has authority until explicitly evolved.
- Source acquisition success is not proof of cross-source transactional consistency or current freshness.
- Generation activation is **not** equivalent to atomic website deployment or atomic changes in remote upstream sources.
- A rejected candidate cannot change any visible collection, schema authority, or generation state. A sealed-but-unactivated generation is not visible to ordinary readers.

## Gate preconditions, decisions, and outcomes

| Phase | Required evidence | On failure |
|---|---|---|
| Plan admission | Authored target roots, source scope, selection, schema strategies, issuer permissions, finite budgets | Fail plan; no acquisition |
| Source close | Provider + decoder + extractor; F02 fan-out branch delivery; proper coverage | Abort candidate; retain current generation |
| Consistency acceptance | Declared predicates evaluated over actual provider/snapshot witnesses | Reject insufficient evidence, not silently relax policy |
| Target settlement | All JSONTransform branches, exactly intended roots, resource quotas | Abort whole atomic group |
| Schema and semantics | Authored/frozen validation or bootstrap integrity, identities, refs, derived views, representations | No seal |
| Dependency closure | Positive/negative/membership dependencies, cache reuse proofs | Conservatively invalidate or reject |
| Seal construction | Immutable artifacts; complete manifest; checked artifact digests/locators | No active-state mutation |
| Activation | Expected current generation/version, atomic compare-and-swap storage contract | Conflict; preserve actual active generation |
| Reader binding | Pin same generation for all lookups and representation handles | Do not mix generations |

## Why this is feasible but not finished

A single-file transactional database is one credible **implementation option** for manifest/schema/pointer activation, not a mandated physical storage architecture. The attached SQLite oracle supports process-crash pre/post-commit behavior and reader snapshots, but final platform implementations must separately qualify durability, multi-process coordination, object/blob storage, garbage collection, user-visible error reporting, and cross-platform limits.

**Provisional F05 verdict:** conditional logical architecture pass if the scope and consistency policies are explicit, every receipt is issuer- and plan-bound, and activation has a crash-qualified physical backend. F01–F04 model checks and F05 Python/SQLite results support feasibility; they do not independently prove Swift-JSON integration or a worldwide publishing transaction.
