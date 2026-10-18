# F-03 — Executed Model Evidence and Honest Limits

**Date:** 17 October 2026. **Status:** Executed Python proof-of-concept only. Do not treat it as a Swift Content Collections integration test.

## Reproduction

```bash
cd Swift-Content-Collections-F03-Derivation-Dependencies-v0.1-2026-10-17
python3 -m unittest discover -s proof -p 'test_*.py' -v
```

**87/87 tests passed** in the local session: 79 narrow model/fixtures tests and 8 JSON Schema Draft 2020-12 fixture tests using Python `jsonschema`. See [`proof/unittest-results.txt`](proof/unittest-results.txt) for the captured verbose run.

### What was exercised

- Segment-aware logical path containment, root confinement conventions, invalid relative paths and collision under prefixes.
- `.meta.yml` ancestor application, root-to-leaf precedence, page override, duplicate metadata paths, explicit null vs missing, array replacement, opt-in deep object merge, unchanged source JSON, new closer metadata behavior and path-derived identity changes.
- One narrow `manyToOne` exact **string** join, right-side identity uniqueness, missing/unmatched policy, strict no string/number coercion, cardinality and finite-entry quota demonstrations, input immutability and expected target fixture equality.
- Reference-only latest/category views, stable ID tie breaks, missing sort fields, empty view, new record membership and deletion invalidation.
- Stage-DAG topological ordering, plan-stage cycles vs ordinary cyclical *content reference values*, absent-key and ancestor scope dependency watchers, transitive invalidation, unrelated changes, and conservative over-invalidation.
- A small fixture-specific incremental-reuse oracle that actually reuses unchanged record products under unchanged aligned source values, requalifies right-side identity uniqueness, rebuilds view membership conservatively on source changes, and compares outputs to clean recomputation. It **assumes complete trustworthy input fixtures**, not real provider/decoder receipts.
- A modeled generation store which updates its active pointer only after complete builder success; late failure and incomplete receipts leave the old generation intact.
- Two valid illustrative Draft 2020-12 **authored target schemas** (`articles.schema.json`, `documents.schema.json`), two conforming targets, and several invalid post-join schema cases.

### What was *not* tested

- No code in the `ThorFuchs/Swift-JSON` repository or `Swift-Content-Collections` (no repository yet) was built, imported, changed, or qualified.
- No public `JSONTransform` 1.7 joins/merges/planner/streaming execution tested, and no guarantee its future API exactly matches conceptual manifests.
- No real asynchronous source streams, late malformed JSON bytes, Swift 6.4 move-only ownership, actor concurrency, disk staging, RSS/work-meter, Linux/Apple/WASI build, or reproducible fixture snapshot across remote providers.
- The Python `overlay`, `join_many_to_one` and `reference_view` functions are **reference models only**. A production implementation MUST delegate corresponding generic content operations to the single qualified `JSONTransform` engine.
- No proof of minimal invalidation for arbitrary dynamic JSONTransform plans, complete per-field provenance, optimality, no-deadlock scheduler, exact-number comparison for all JSON numeric representations, consistent API pagination or atomic on-disk activation.

## Qualification conclusion

The F-03 proposal is **logically coherent on the deliberately limited oracle** and has plausible stage decomposition. Real implementation feasibility and correctness remain unproven pending: qualified Swift-JSON JSONTransform join/overlay APIs, scoped input-binding proof, finite multi-input scheduling, source/keyspace absence watchers, and clean-vs-incremental equality on the actual sealed generation model.
