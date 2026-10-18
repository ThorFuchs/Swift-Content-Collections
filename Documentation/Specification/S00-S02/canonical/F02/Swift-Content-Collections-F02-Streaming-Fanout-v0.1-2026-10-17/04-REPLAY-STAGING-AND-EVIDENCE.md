# F-02 — Bounded Staging, Qualified Replay, and Evidence

## 1. Strategy order

Choose an execution policy deliberately. **Default:** coordinated single pass. **Fallback A:** bounded stage/replay of admitted Source JSON units. **Fallback B:** qualified second physical read of the *same* admitted revision. **Failure:** when neither exact, authorized and budgeted strategy exists. The planner can choose optimal strategies later, but observably equivalent output and evidence are required.

### Coordinated pass

One source attempt, decoder, extractor and completion triad; many branch-specific views and transforms. Source bytes need not be duplicated. Backpressure limits branch advancement. The result receipts cite one attempt.

### Bounded staging

Store original admitted projected units, or encrypted/scoped raw bytes when multiple decoder profiles require a separate decode. A staged artifact is owned by the candidate build; it needs declared format and byte encoding, exact numeric round-trip policy, per-record original locators, checksum/integrity verification, quotas, file permissions, cleanup and cancellation behavior. Cached staging reuse across generations requires explicit source-dependency and profile-version requalification. Stage contents are not a new authoritative source or a new materialization operation.

Disk-spill integrity is a *local artifact check* and does not establish upstream transactional consistency. Disk exhaustion is a terminal resource failure, not license to truncate a branch. A spool must preserve all content observable by downstream JSONTransform, including original ordering, exact numerics, missing/null distinctions and any F-01 fact values actually authorized and recorded.

### Qualified re-read/replay

Opening the same URL or pathname twice does **not** certify that the same data was observed. A valid replay requires a supported, explicitly checked equivalence mechanism: for example a genuinely immutable captured blob with a verified digest; an underlying source snapshot handle; or fully checked canonical byte/content equality with the earlier attempt before publication. A weak ETag, mtime or unchanged filename alone cannot establish strict equality. In streaming replays, branch output remains provisional until the equality evidence is final; no mixed-revision result may seal.

For a dynamically paginated API, rereading pages without server snapshot/version support may still produce an inconsistent *single* pass; one shared physical attempt does not fix this. F-05 determines admissible source-consistency requirements and policy.

## 2. Receipts, not magical transactions

Distinct terminal evidence objects:

| Evidence | Meaning | Issuing authority |
|---|---|---|
| `ProviderCompletion` | Declared authorized provider scope reached; transport integrity as observed | Provider session |
| `DecoderCompletion` | Syntax/framing/EOF validated for declared coverage | Format decoder |
| `ExtractorCompletion` | Required source structural selection/extraction semantics finalized | Extractor |
| `SourceEnvelope` | Matching source triad and observed provenance | Acquisition coordinator |
| `FanoutDispatchReceipt` | Branch delivery/selection coverage checked against frozen plan; no missing/duplicate owed units | Fanout coordinator |
| `MaterializationReceipt[branch]` | Branch transform inputs and outputs settled, resource/shape constraints checked | Materialization evaluator |
| `ContentQualificationReceipt[branch]` | Target schema and semantic checks complete | Content compiler |
| `GenerationSeal` | Entire candidate consistent with its plan/policy; immutable activation | Generation coordinator |

The fanout receipt **does not replace** the source completion triad. An emitted branch result before source end is a provisional staging result, not a qualified MaterializationReceipt or ContentQualificationReceipt.

## 3. Determinism and source equality

The plan fingerprint includes source spec/grants' *nonsecret semantic scope*, projection profile/version, selection/coverage policy, branch selector/view semantics, F-01 fact input profile, JSONTransform plan identity/version, root mode, schema strategy, semantic policies and relevant toolchain versions. Secrets must not be included in logs or published hashes. A raw source digest or ETag alone is insufficient cache identity because altering the projection profile or selector changes the resulting content even if the bytes are identical.

Cache invalidation must account for the source unit to branch mapping. If precise dependency coverage is unknown, invalidate conservatively. A source selection that drops a field needed by a later transform is a plan qualification failure, not a null-valued fallback.

## 4. Two coverage dimensions

**Selection coverage:** which native units the branch requested and received. **Verification coverage:** which bytes/records were actually syntax-checked and finalized. A branch may receive only `/authors` while the decoder checks all of `library.json`. Conversely, selected-scope mode may return exactly selected pages while leaving unrelated remote pages unseen. Neither is automatically a claim that all source content was acquired.

Branch receipts cite source selection/verification coverage, completion strength and (where provided) revision evidence. The final generation may declare a higher *policy* requirement than any single branch; it cannot manufacture stronger upstream evidence.

## 5. Failure priority and previous generation

A late provider/decoder error, branch backpressure timeout, transform quota violation, missing nested source path, schema failure or replay mismatch blocks the **whole candidate generation** by default. The active sealed generation remains unchanged. Never present partial branch completion as a successful refresh.

The coordinator should preserve typed *first primary failure* plus a bounded set of secondary cleanup/follow-on observations. Provenance and debugging receipts should not publish raw auth headers or sensitive absolute paths.

## 6. Narrow conflict example

Two branches request `catalog.csv` under profiles `csv-headers-v1` and `csv-headerless-v1`. The planner cannot merge them into one canonical source JSON representation. It may (a) read once and spool bounded raw bytes into two different decoders, (b) obtain an immutable snapshot and replay the same exact bytes twice, or (c) fail as unsupported/over-budget. It may **not** silently parse the header row once and reinterpret it for both branches without explicit profile semantics.
