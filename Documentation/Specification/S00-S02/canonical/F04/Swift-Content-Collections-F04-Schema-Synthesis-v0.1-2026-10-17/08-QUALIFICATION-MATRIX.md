# F-04 — Qualification Matrix (Proposed)

**Important:** This is the **engineering acceptance catalog**, not a claim that every scenario was run. A subset is represented by the accompanying independent Python model and 13-case replay. Swift-JSON integration, large-scale streaming, persistent freeze/activation and descriptor resolution are still pending.

| ID | Scenario | Expected result | Gate |
|---|---|---|---|
| Q01 | Authored target schema accepted | Independent successful conformance | Swift integration |
| Q02 | Authored schema malformed | Compile fails before seal | Swift integration |
| Q03 | Authored target violates type | Fail; no inference fallback | Model + Swift |
| Q04 | Authored external `$ref` not in offline registry | Deterministic compile failure, no fetch | Swift integration |
| Q05 | Declaration-generated required fields | Validate as authored declarations | Swift integration |
| Q06 | New first-run inference complete | Synthesized schema compiles and accepts full target | Model + Swift |
| Q07 | Inference before target completion | Reject finalization | Model + Swift |
| Q08 | Inference after late source error | Reject finalization and preserve old schema | Swift integration |
| Q09 | Initial empty records | `type=array`, `items=object`, zero field evidence | Model |
| Q10 | Empty document object | `type=object`; open future keys | Model |
| Q11 | Empty document array | `type=array`; no invented item type | Model |
| Q12 | Empty document scalar | Correct exact type | Model |
| Q13 | Sparse property | Present/absent counts distinct | Model |
| Q14 | Explicit JSON null | `null` only for present null-valued fields | Model |
| Q15 | Empty string | String, not null or missing | Model |
| Q16 | CSV strings look numeric | Remain string without declared conversion | Model |
| Q17 | JSON integer `1.000` | Mathematical integer by exact decimal | Model / Swift numeric |
| Q18 | JSON fraction close to integer | Remains number, no Double rounding | Model / Swift numeric |
| Q19 | Huge integer >64 bits | Integral type, no width truncation | Model / Swift numeric |
| Q20 | JSON `true` | Boolean, not integer | Model |
| Q21 | Mixed null/string/integer values | Union schema accepts all originals | Model |
| Q22 | Nested empty array | `items:true` + evidence gap | Model |
| Q23 | Deep mixed-content JSON tree | Nested arrays and union item types | Model |
| Q24 | Root records containing scalar | Fail root contract | Model + Swift |
| Q25 | Same JSON array authored document root | Document semantics, no artificial record IDs | Model |
| Q26 | Default inference requiredness | No implicit `required` | Model |
| Q27 | Opt-in observed-required | Promote only universally present fields | Model |
| Q28 | Default inference closedness | No `additionalProperties:false` | Model |
| Q29 | Default inference ranges/uniqueness | No speculative min/max/uniqueItems | Model |
| Q30 | Inferred `format` | Never inferred by string pattern guess | Model |
| Q31 | `format` annotation by default | Does not assert without required vocabulary/options | Model + Swift |
| Q32 | Authored `oneOf` with discriminator | Validate exactly one matching branch | Model + Swift |
| Q33 | Overlapping `oneOf` alternatives | Reject ambiguous instance | Model |
| Q34 | Heterogeneous records default | Merged structural item contract; no invented `oneOf` | Model |
| Q35 | Full target inconsistent after synthesis | Synthesis-integrity failure | Swift integration |
| Q36 | Frozen inferred schema rejects new type | Reject refresh; no re-inference | Model + Swift |
| Q37 | Weak frozen schema sees new field | May accept; report lacks closedness guarantee | Model |
| Q38 | Schema proposal changes inference profile | New version required | Model + Swift |
| Q39 | Explicit schema evolution after drift | Stage new version, preserve active until approval | Swift integration |
| Q40 | Partial change/promotion error | Old schema and active content untouched | Swift integration |
| Q41 | No records under strict minimum-strength | Block until author supplies declarations | Swift integration |
| Q42 | Inference property cardinality too large | Finite quota failure | Model |
| Q43 | Inference depth too large | Finite quota failure | Model |
| Q44 | Summary work quota exhausted | Finite quota failure | Model |
| Q45 | Generated schema exceeds byte quota | Finite quota failure | Model |
| Q46 | Schema compiler resource/vocabulary quota | Explicit failure | Swift integration |
| Q47 | Unicode/JSON Pointer unusual field names | Correct path evidence escape | Model |
| Q48 | Source object key ordering differs | Schema artifact deterministic | Model |
| Q49 | Source-native pruning excludes columns | Infer from *target* only, no hidden omitted fields | Model + Swift |
| Q50 | F02 fan-out shared source yields two different targets | Two independent target schemas and evidence | Swift integration |
| Q51 | F03 inherited metadata source changes | Recompute affected target, schema evidence invalidated correctly | Swift integration |
| Q52 | F03 join unmatched author | Semantic failure even when JSON Schema valid | Model + Swift |
| Q53 | Record identity duplicate | Separate semantic error; not inferred type | Model + Swift |
| Q54 | Authored nested `$ref` schema | Full applicability preserved | Model + Swift |
| Q55 | `allOf` annotation convergence | Effective instance annotations, not raw-field guess | Swift integration |
| Q56 | `oneOf` branch descriptor | Only applicable successful branch annotation | Swift integration |
| Q57 | `default` annotation | No target mutation | Model + Swift |
| Q58 | Inferred descriptions absent | Descriptor title/description empty with source of absence | Swift integration |
| Q59 | Source selection complete but not whole source | Evidence explicitly scoped; no upgraded F05 consistency | F05 integration |
| Q60 | Cross-platform deterministic schema identity | Same exact target/profile → same logical schema | Swift cross-platform |
| Q61 | Cached incremental vs clean bootstrap after deletion | Equal results or conservative recompute | Swift integration |
| Q62 | Previously frozen schema from another generation | Pinned authority; no accidental schema swap | Swift integration |
| Q63 | Unknown/unsupported inference profile | Refuse without guessing | Model |
| Q64 | Inference from unrepresentable source-native value | Adapter error upstream, no silent coercion | Swift integration |
| Q65 | First-run inferred schema artifact + content candidate atomicity | Both activate or neither | F05 integration |
| Q66 | 13 use-case fixture schemas/evidence | Independent Draft 2020-12 conformance and stable golden outputs | Model |

**Minimum release qualification:** Q01–Q07, Q09–Q38, Q40–Q46, Q49–Q56, Q59–Q66 as applicable to shipped adapters and policies. Scenarios dependent on future APIs are not silently waived; unsupported profiles must be excluded explicitly from product claims.
