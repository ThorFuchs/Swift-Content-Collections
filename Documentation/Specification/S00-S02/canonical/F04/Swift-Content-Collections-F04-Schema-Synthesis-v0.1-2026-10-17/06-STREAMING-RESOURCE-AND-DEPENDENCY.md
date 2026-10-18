# F-04 — Streaming, Finite Resources, and Dependency-Correct Refresh

## 1. A streaming synthesizer is not a streaming validator of future constraints

A records root may admit one record at a time to a finite shape summary. This is useful for millions of records, and does not require retaining the entire input array solely for **inference**. But the complete owning target still must be materialized as a logical generation value (possibly a sealed byte store or staged index). An authored/frozen schema may be streamed through a qualified validator when that implementation supports the relevant Draft 2020-12 applicability semantics; some assertions (`uniqueItems`, `contains`, `unevaluated*`, sibling interactions, references, global boundaries) can require wider state.

**Bootstrap conformance integrity:** since the synthesized schema is finalized only after all target observations, checking the entire candidate against it may require replay/staging the target. This is not a violation of the “always streaming” acquisition model: it is an explicit finite staging/replay barrier, not an unbounded in-memory array.

## 2. Authority and completion order

```
Target program planned, including schema strategy and output scope
   -> target records emitted provisionally through F02/F03
   -> shape evidence admitted / bounded summaries advanced
   -> all required input/target completion obligations satisfied
   -> inference finalized; draft schema compiled
   -> target replay/independent validation as synthesis-integrity proof
   -> semantic qualification and F05 final generation barrier
```

Any failed or cancelled upstream stream prevents finalization. A declared `selected-scope verified` source may still produce a **complete materialized target**, but its report must not imply whole-source coverage. F05 owns the final sufficiency decision.

## 3. Finite budget domains

| Resource | Why it matters | Failure rule |
|---|---|---|
| Input record count | One row per record may be huge | All consumed under finite plan limit; no implicit infinity |
| Observation/work units | Even discarded key/value metadata costs work | Charge cumulative; no reset by record |
| Nested depth | Adversarial deeply nested JSON | Reject or budget-fail, never recurse without guard |
| Distinct field names | Unique key per row can explode schema size | Explicit limit; no silent truncation |
| Structural alternatives | Disjoint observed shape types may explode | Limit unions/variants/conditionals |
| Summary retention | Property trees and path storage | Bound memory/logical retention |
| Output schema bytes/nodes | Schema itself must remain finite | Reject, or explicit schema-external fallback policy (not automatic) |
| Schema compilation/validation | References and applicators can be expensive | Reuse Swift-JSON budgets; fail candidate |
| Revalidation staging/spill | Generated schema finalizes after target streaming | Explicit memory/disk capacity and cleanup |
| Descriptor branch contexts | `oneOf`/`allOf` annotation applicability | Bounded effective-descriptor cache |

Failing quotas must not produce a silently weakened partial schema. A future explicit aggregation/bucketing profile could trade information for size, but its loss of discrimination must be declared, versioned, and tested as a new inference policy.

## 4. F-03 dependency ledger obligations

At minimum the schema stage depends on:

- Root materialization shape and identity policy declarations.
- Effective target JSON (not raw source JSON), including source selection and transformation version.
- Schema origin and exact schema revision: authored/declaration-generated/frozen or inferred bootstrap.
- Inference generator version/profile and limits; schema dialect and explicitly admitted offline resources.
- Required source-completion/coverage evidence; F02 routing and F03 derivation path that produced the target.
- Applicable descriptor and semantic policy versions.

Any change in the frozen schema invalidates derived descriptors, validation evidence, and dependent representations. A changed source yielding **identical qualified target** may permit reuse under a sound proof; source coverage, authorization and provenance still must remain valid.

## 5. Incremental inference: a crucial asymmetry

For a **frozen** schema, no fresh inference is needed; validate changed/reused targets against the same exact compiled authority. For an **explicit schema-evolution** proposal, inference must consider the whole new target, not only changed additions.

Naively union-merging “new” observations without subtracting deleted records is wrong. If a removed record was the only one containing a field/type, stale counts would widen the evolved schema incorrectly. Correct incremental inference requires per-record/subtree contribution summaries and exact inverse counting, or a clean recompute. The latter is always the safe baseline.

Similarly, F03 negative dependencies (new file, newly applicable metadata, newly joined author) affect target data and therefore can invalidate a schema summary even when no prior positive source dependency existed. Unknown dependencies force conservative invalidation.

## 6. Sealing and first-run freeze

An inferred schema artifact and candidate content generation must be activated **atomically**. On a failing schema synthesis, target validation, descriptor resolution, semantic rule, source receipt or F05 seal: previous generation and prior frozen schema remain active. Reused cached schema plans are immutable; plan reuse requires exact provenance/policy identity and cannot skip failed-source coverage checks.
