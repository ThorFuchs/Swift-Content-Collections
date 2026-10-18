# F-03 — Derived Content, Inheritance, Joins and Dependency Tracking

**Swift Content Collections · Architecture gate F-03 · 17 October 2026**

**Status:** Proposed logical architecture and testable model, **not** approved public Swift API, production implementation, measured performance, Swift 6.4 qualification or peer-conformance claim.

## Thesis

**One JSON value model; one generic JSON-to-JSON transformation authority (`JSONTransform`); one compiler-owned, evidence-based dependency/scheduling layer.** Metadata inheritance and joins construct target JSON before target-schema qualification. Derived views reference already-qualified identified entries. Derived *new content* is new target JSON and must pass its own schema qualification. The compiler dependency DAG is not a new Content Collection topology.

## Reading order

1. [01 — Architecture Contract](01-ARCHITECTURE-CONTRACT.md): factorization, precise responsibilities and decisions.
2. [02 — Compilation Plan and DAG](02-COMPILATION-PLAN-AND-STAGE-DAG.md): static declarations, staged dependencies, no cycles.
3. [03 — Metadata Inheritance](03-INHERITANCE-AND-METADATA.md): precedence, missing/null, scope, origin, no second engine.
4. [04 — Joins](04-EXACT-JOIN-CONTRACT.md): exact keys, cardinality, missing/right-duplicates, provenance.
5. [05 — Derived Views and New Content](05-DERIVED-VIEWS-AND-NEW-CONTENT.md): references vs newly qualified records.
6. [06 — Dependency Ledger](06-DEPENDENCY-LEDGER-AND-INCREMENTAL.md): positive/negative deps, invalidation and cache proof.
7. [07 — Failure/Atomicity/Bounds](07-FAILURE-ATOMICITY-AND-FINITE-RESOURCES.md).
8. [08 — 13-case Crosscheck](08-USE-CASE-CROSSCHECK.md).
9. [09 — Qualification Matrix](09-QUALIFICATION-MATRIX.md).
10. [10 — Proposed Swift/Manifest](10-PROPOSED-APIS-AND-MANIFEST.md).
11. [11 — Decisions and Open Questions](11-DECISIONS-AND-OPEN-QUESTIONS.md).
12. [12 — Peer Evidence and Crosswalk](12-PEER-EVIDENCE-AND-CROSSWALK.md).
13. [13 — Counterexamples](13-COUNTEREXAMPLES.md).
14. [Model evidence](MODEL-RESULTS.md) and [validation report](VALIDATION-REPORT.md).

## Source-to-seal positioning

```
F-01: Source JSON + optional, allowlisted origin JSON
F-02: one owned source/projection attempt -> branch-specific JSON views
F-03: stage-bound JSONTransform inputs; explicit joins/inheritance; qualified views; dependency ledger
F-04: target-schema inference quality and empty-corpus policies (not decided here)
F-05: source consistency, verification coverage, generation activation guarantees (not decided here)
```

**No production repository changed.** The Python oracle is intentionally narrow and must not be mistaken for the Swift implementation of JSONTransform or a real incremental build engine. No F-04/F-05 outcomes are prejudged.
