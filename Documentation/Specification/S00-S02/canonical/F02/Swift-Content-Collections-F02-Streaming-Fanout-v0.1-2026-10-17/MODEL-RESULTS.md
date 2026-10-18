# F-02 — Executed Model Evidence and Boundaries

**Date:** 17 October 2026. **Model only:** these checks deliberately avoid claiming the actual Swift compiler, Swift-JSON streaming decoder, asynchronous fan-out, source grants, source snapshots or Content Generation sealing are implemented.

## Executed

```bash
cd Swift-Content-Collections-F02-Streaming-Fanout-v0.1-2026-10-17
python3 -m unittest discover -s proof -p 'test_*.py' -v
```

**38/38 Python tests passed** in the local execution environment:

- **30 synthetic model tests** on an in-memory `library.json`-like root-key event stream: one logical traversal for `siteSettings`, `authors`, and `articles`; multiple subscribers; branch-specific column/window views; original row locators; missing-vs-null; empty results; identity uniqueness; fail-before-open source authorization; rollback on late source/branch failures; selected-scope receipts; cache fingerprint changes; finite queue with blocked push instead of dropping; finite sample spool checksum; reread byte mismatch despite a matching weak revision hint.
- **8 Python CSV reader tests** using a single `csv.reader(strict=True)` and branch-specific row/window/column selection: unselected data not retained; source text remains text; original ordinals retained; duplicate headers/unknown fields fail; header-only source is valid; *late unterminated quoted record still raises after the branch has already selected its prefix*. This is a small executable example of scan-vs-retain semantics, not a throughput claim.

Test sources: `proof/fanout_model.py`, `proof/test_fanout_model.py`, `proof/test_csv_stream_pruning.py`. Fixtures: `fixtures/UC08-*.json` and `fixtures/CSV-window-selection.csv`.

## What was NOT executed

- No Swift code, Swift 6.4 compiler, public `JSONTransform` API, or external SwiftPM consumer.
- No actual `JSONEventSequence` nested path splitter or resource-accounted JSON subtree assembler.
- No concurrent slow-consumer scheduling or async backpressure stress test. `FiniteChannel` is only a synchronous model of the no-drop finite-cap rule.
- No real spill files, cross-platform permissions, cryptographic source identity or source snapshot guarantee. `FiniteSpool` is only an in-memory model of quota/checksum logic.
- No real remote pagination, database transaction, cross-source consistency or content-generation transactional activation.
- No proof of bounded RSS, scalability, exact numeric streaming or actual acquisition completion receipts from the real Swift providers.

Consequently, these tests support the **internal logical consistency** of the F-02 proposed contract, not the feasibility of a specific Swift implementation or production performance.

## First real implementation proof gates

1. Swift-JSON public strict event reader → qualified nested selector extractor over `/site`, `/authors`, `/articles` without a second grammar implementation.
2. Unique owned source session → bounded branch handoff → actual public JSONTransform plans in a Swift 6.4 external consumer.
3. Actual completion receipt and rollback under late invalid bytes, cancellation, resource exhaustion and sink failure.
4. Large-file memory/work metrics under slow branch, global transform and overlap; compare source-once vs staged vs verified reread with equal outputs.
5. Repeat on declared Apple/Linux targets; do not claim WASI until qualified.
