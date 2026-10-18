# F-04 — Packet Validation and Architecture Gate

**Date:** 17 October 2026 · **Status:** independent model and source-review evidence; no production Swift-JSON integration.

## Passing checks

- Architecture still uses one generic `JSONTransform` for post-adapter materialization and one authoritative compiled *target* Draft 2020-12 JSON Schema per owning collection.
- `document`/`records` modes are explicitly carried from the prior use-case atlas, with no root-shape guessing from source format or JSON array detection.
- Prior **13 exact materialized target fixtures** were independently matched byte-for-byte against the earlier source-to-seal stress-test ZIP.
- Schema fixtures are reproducible for **17 independent owning collection roots**, one inferred schema and one evidence report each; UC-10's inferred schema is explicitly diagnostic and **does not replace the authored catalog schema**.
- `structural-v1` stays conservative; `observed-required-v1` is opt-in. The weak empty-records schema correctly accepts an empty array and makes no claims about unobserved field names/types.
- **80/80 executed Python unittest checks passed**, including explicit authorial root modes, exact integer and decimal behavior, sparse/null distinctions, frozen-schema drift, resource limits, adversarial authored schemas, and JSON Schema Draft 2020-12 validation by independent `jsonschema` 4.26.0.
- All generated schema and evidence fixtures are checked against independently rerun synthesis by the executable packet verifier; all valid `.json` fixtures use a duplicate-key-rejecting exact loader; the deliberately malformed `fixtures/adversarial/duplicate-keys.json` is verified to fail rather than misreported as a valid JSON fixture.
- Declared **22 consecutive proposed F04 constitutional rules** (`SCC-F04-001`…`022`) and **16 explicit implementation questions** (`F04-O01`…`O16`).
- Declared **66 separate qualification scenarios** (`Q01`…`Q66`) in the proposed acceptance matrix. These scenarios are **not** claimed to be 66 executed Swift tests.
- Evidence summaries include typed structural paths to distinguish literal property `*` from array-item wildcard projections.
- Local document references, file hashes and ZIP integrity are programmatically verified on packaging.

## Scope limitations

- No Swift `JSONSchemaCompiler`/`JSONSchemaValidator` or production Content Collections synthesizer was executed, compiled, or modified. The real Swift-JSON v1.6.0 APIs were reviewed read-only at SHA `f975ac1c5a18af9b422db0994cbc551fd37eee2f`.
- No actual Swift 6.4 streaming, cross-platform ownership, memory RSS/performance, disk staging, incremental schema-evidence subtraction, complete effective descriptor resolution or cross-source-consistency proof.
- Proposed `autoFreezeWithReport` is a policy sketch, not an implemented persistent schema authority. Actual atomic content-plus-schema activation is left to F-05.
- The Python reference oracle cannot establish all Draft 2020-12 schema-engine properties or hypothetical business meaning from observational data. It only demonstrates chosen conservative structural rules for finite fixtures.

## Reproduce

```bash
cd Swift-Content-Collections-F04-Schema-Synthesis-v0.1-2026-10-17
python -m unittest discover -s proof -p 'test_f04_model.py' -v
python proof/generate_fixtures.py
python proof/verify_packet.py
```

The independent Python `jsonschema` package must be installed. `verify_packet.py` checks fixture hashes, rule counts, links, schema outcomes and the package file inventory against `MANIFEST.sha256`.

## Gate verdict

**Conditional logical pass.** Target-only schema authority, truthful constructive inference, conservative evidence-strength reporting and frozen-schema lifecycle survive all thirteen source-to-seal cases. Descriptor applicability, physical stream/staging ownership, persistent schema freeze/activation, and F-05 coverage/consistency claims remain explicit implementation/architecture gates.
