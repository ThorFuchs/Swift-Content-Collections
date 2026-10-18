# Swift Content Collections — F-04 Schema Synthesis and Inference Strength v0.1

**Date:** 2026-10-17  
**Status:** architecture and model qualification; **no Swift implementation / repo changes**.  
**Direct predecessor:** F-01 Source Facts, F-02 Streaming Fan-Out, F-03 Derived Content and Dependency Architecture.

## The decision

All owning Content Collections have exactly one authoritative compiled target JSON Schema Draft 2020-12. An **authored/declaration-generated/frozen** schema independently validates new content. An **inferred-bootstrap** schema is a descriptive artifact of the **completed** materialized content and must not be characterized as independent content correctness. Empty/heterogeneous collections are allowed, but weak inference and missing semantic information are explicitly disclosed. A bootstrap schema may freeze atomically with its first successful generation, and later refreshes cannot silently widen it.

## Reading order

1. [01 Architecture Contract](01-ARCHITECTURE-CONTRACT.md)
2. [02 Inference Algorithm and Evidence](02-INFERENCE-ALGORITHM-AND-EVIDENCE.md)
3. [03 Empty, Sparse and Heterogeneous Values](03-EMPTY-SPARSE-HETEROGENEOUS.md)
4. [04 Authored/Frozen Lifecycle](04-AUTHORED-DECLARED-FROZEN-LIFECYCLE.md)
5. [05 Applicable Descriptors](05-APPLICABLE-DESCRIPTORS.md)
6. [06 Streaming, Resources and Dependencies](06-STREAMING-RESOURCE-AND-DEPENDENCY.md)
7. [07 Thirteen-Case Crosscheck](07-USE-CASE-CROSSCHECK.md)
8. [08 Qualification Matrix](08-QUALIFICATION-MATRIX.md)
9. [09 Decisions and Open Questions](09-DECISIONS-AND-OPEN-QUESTIONS.md)
10. [10 API and Manifest](10-API-AND-MANIFEST-SKETCH.md)
11. [11 Standards and Source Evidence](11-PEER-SPEC-EVIDENCE.md)
12. [12 Adversarial Counterexamples](12-COUNTEREXAMPLES.md)
13. [Baseline Crosswalk](13-BASELINE-CROSSWALK.md)
14. [Model Results](MODEL-RESULTS.md) and [Validation Report](VALIDATION-REPORT.md)

## Executable artifacts

`proof/f04_model.py`: small deterministic structural inference model with finite quotas, exact Decimal handling, no unexpected numeric coercion.  
`proof/test_f04_model.py`: independent Python `jsonschema` Draft 2020-12 model tests.
`proof/generate_fixtures.py`: reproducibly regenerates all 17 schema/evidence pairs using the explicit authored root-mode manifest.
`proof/verify_packet.py`: checks the SHA-256 manifest, exact fixture/evidence replay, 22 decisions, 16 open questions, 66 proposed qualification scenarios and documentation links.  
`fixtures/e2e/`: copied original materialized **targets** and explicit authored root-mode manifest `ROOT-MODES.json` from the earlier thirteen-case architecture gate.  
`fixtures/generated/`: F04 model-generated schema and observation report per target (17 owning roots; these are **not** original authored schemas).  
`fixtures/adversarial/`: authored validation, discriminator and invalid-target probes.  
`diagrams/F04-schema-authority.mmd`: stage diagram.

Run from any folder:

```bash
python -m unittest discover \
  -s Swift-Content-Collections-F04-Schema-Synthesis-v0.1-2026-10-17/proof \
  -p 'test_f04_model.py' -v
```

Requires Python 3.11+ and the independent third-party `jsonschema` library (tested against 4.26.0). This is an illustrative oracle; **not** Swift-JSON's schema compiler, `JSONTransform`, an incremental runtime, cross-platform stress proof or F05 atomic seal implementation.

## Dependencies and traceability

- Draft 2020-12 official specification: https://json-schema.org/draft/2020-12
- Swift-JSON v1.6.0 inspected SHA: `f975ac1c5a18af9b422db0994cbc551fd37eee2f`
- F-03 schema-dependency law: SCC-F03-007/012/013 and F03-O13
- Expected next chapter: **F-05 Source Coverage, Consistency and Generation Sealing**
