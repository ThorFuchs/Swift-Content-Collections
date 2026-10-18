# Swift Content Collections — F-05 Coverage, Consistency & Generation Sealing v0.1

**Date:** 17 October 2026  
**Status:** proposed logical architecture, adversarial test plan, Python model and local SQLite transaction proof; **not implemented in Swift Content Collections**.  
**Scope:** closes the first five localized end-to-end architecture questions exposed by the UC-01–UC-13 stress test. No Swift repo was modified to produce this packet.

## Core decision

A Content Generation is **not** accepted because individual stages happened to finish. It is accepted when a plan-bound **evidence closure** proves the promised source scope, any required revision/snapshot consistency, all target-schema/semantic/representation qualifications, dependency and artifact closure, and finite-resource conformance. A completed immutable **seal** is not the active generation until the backend atomically changes the generation selector with predecessor compare-and-swap. A reader pins one generation. The host publisher's website release is separate.

Four independent evidence planes: **coverage, consistency, qualification, activation**. A weak permitted source consistency profile can be honest, while a stronger declared policy must cause rejection when evidence is insufficient.

## Reading order

1. [01 — Architecture Contract](01-ARCHITECTURE-CONTRACT.md)
2. [02 — Source Coverage and Completion](02-SOURCE-COVERAGE-AND-COMPLETION.md)
3. [03 — Source Consistency and Snapshot Claims](03-SOURCE-CONSISTENCY-AND-SNAPSHOT-CLAIMS.md)
4. [04 — Evidence DAG and Acceptance Gate](04-EVIDENCE-DAG-AND-ACCEPTANCE-GATE.md)
5. [05 — Immutable Manifest and Atomic Activation](05-SEAL-MANIFEST-AND-ATOMIC-ACTIVATION.md)
6. [06 — Readers, Recovery and Garbage Collection](06-READERS-RECOVERY-AND-GARBAGE-COLLECTION.md)
7. [07 — Target-Schema Freeze and Qualification](07-SCHEMA-QUALIFICATION-AND-ATOMIC-FREEZE.md)
8. [08 — Fail-Closed and Publication Boundaries](08-FAILURE-AND-PUBLICATION-BOUNDARIES.md)
9. [09 — All 13 Source-to-Seal Cases](09-THIRTEEN-CASE-SOURCE-TO-SEAL-CROSSCHECK.md)
10. [10 — Qualification Matrix: 102 Proposed Scenarios](10-QUALIFICATION-MATRIX.md)
11. [11 — 40 Counterexamples](11-COUNTEREXAMPLES-AND-THREAT-PROBES.md)
12. [12 — Proposed Swift APIs and Manifest](12-PROPOSED-SWIFT-API-AND-MANIFEST.md)
13. [13 — 36 Proposed Rules / 24 Open Questions](13-DECISIONS-AND-OPEN-QUESTIONS.md)
14. [14 — Evidence and Baseline Crosswalk](14-EVIDENCE-SOURCES-AND-BASELINE-CROSSWALK.md)
15. [Model Results](MODEL-RESULTS.md) and [Validation Report](VALIDATION-REPORT.md)

## Executable evidence

- `proof/f05_model.py`: narrow trusted-receipt logical gate, schema-pinned immutable seal and model CAS/pinning/GC. **Does not create real source receipts**.
- `proof/test_f05_model.py`: **95 executed Python unittest tests**, including 13 preexisting target fixtures (17 owning roots). These fixture tests validate target JSON against illustrative F04 Draft 2020-12 schemas; UC-10 uses an independently authored catalog schema.
- `proof/sqlite_activation_oracle.py` and `proof/test_sqlite_activation_oracle.py`: **9 executed SQLite tests**, including rollback on process exit before commit, persistence on exit after commit, single-file schema+manifest+pointer transaction, CAS conflict and WAL reader isolation.
- **Total: 104 executed tests**, split between logical semantics and local database feasibility. They are not 104 production Swift integration tests.
- `fixtures/e2e/`: source-to-target atlas' original **materialized outputs** and root-mode declarations, copied from F04; the original source files were not acquired again.
- `fixtures/f04-illustrative-schemas/`: illustrative model inference schemas previously created by F04; **not** evidence that F04's synthesizer is part of Content Collections.
- `fixtures/model-evidence/`: 13 synthetic sample seal manifests, with explicit warning that source completion is assumed, not demonstrated.
- `diagrams/`: Mermaid source architecture/state diagrams.

Run in the unzipped packet folder (Python 3.11+, `jsonschema` 4.26.0 in the test environment):

```bash
python -m unittest discover -s proof -p 'test_f05_model.py' -v
python -m unittest discover -s proof -p 'test_sqlite_activation_oracle.py' -v
```

The SQLite demonstration uses a **single local database**, WAL and `synchronous=FULL`. It is a **process-abrupt-exit** test, not power-failure certification, multi-file atomicity, cross-platform durability or a declared final persistence backend.

## First architecture programme status

| Gate | Proposed architecture verdict |
|---|---|
| F-01 Source Facts and Input Binding | Logical contract established |
| F-02 Streaming Fan-Out | Logical contract established |
| F-03 Derivation and Dependency Closure | Conditional logical pass |
| F-04 Schema Synthesis and Strength | Conditional logical pass |
| **F-05 Coverage, Consistency and Sealing** | **Conditional logical pass; storage feasibility model tested** |

The logical **source → select → exact Source JSON → JSONTransform → document/records root → target-schema/semantic qualification → seal → activate** architecture remains intact. Next recommended action is **one architecture v1.0 consolidation and contradiction review** across all five chapters, followed by scoped Swift 6.4 implementation vertical slices and actual platform qualification.
