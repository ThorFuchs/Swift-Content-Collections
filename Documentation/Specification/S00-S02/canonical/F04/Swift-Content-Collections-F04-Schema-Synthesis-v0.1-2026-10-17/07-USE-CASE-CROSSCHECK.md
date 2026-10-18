# F-04 — Thirteen-Case Schema Architecture Crosscheck

**Grounding:** UC-01–UC-13 from `Swift-Content-Collections-End-to-End-Stress-Test-v0.1-2026-10-17.zip`. The original thirteen source-to-target case descriptions are **not rewritten or replaced** here. Their actual target fixtures have been copied into `fixtures/e2e/`; the authored root authorities are pinned in `fixtures/e2e/ROOT-MODES.json` rather than guessed from the JSON root kind; this packet adds generated **counterfactual bootstrap schemas and evidence reports** in `fixtures/generated/` for every owning target. These are model outputs, not production SCC inference or the authority selected in an authored-schema case.

| UC | Source → qualified target | Root modes in original fixture | F04 schema strategy of the intended case | Key inference / conformance hazard |
|---|---|---|---|---|
| 01 | CSV members → `members` table | `members: records` (2) | Initial inference | CSV strings remain strings; no hidden `true`/number coercion or fake IDs |
| 02 | CSV products → `products` keyed by SKU | `products: records` (2) | Inference or declarations | SKU uniqueness is semantic, not proved by Schema `type` assertions |
| 03 | Keyed JSON authors → `authors` | `authors: records` (2) | Initial inference | Key-to-ID mapping happens before inference; source object schema != target array schema |
| 04 | YAML/TOML settings → `settings` | `settings: document` | Inference or authored | Source-local times/unsupported types already handled by adapter; nested target is descriptive |
| 05 | Markdown files → `posts` | `posts: records` (2) | Inference or declarations | Body is string; schema alone does not certify HTML representation or path-derived identity |
| 06 | Nested docs metadata → `documents` | `documents: records` (2) | Inference or authored | Inference after inherited metadata, not on raw metadata files |
| 07 | Blog posts + authors → `posts`, `authors` | 2 records roots (1 each) | Separate schemas per target | Reference integrity and category views remain outside JSON Schema |
| 08 | One library JSON → `settings`, `authors`, `articles` | 1 document + 2 records roots | One schema per target | Same acquired source may yield distinct schema authorities / root modes; no root schema reuse by fiat |
| 09 | CSV + Markdown + authors → `articles`, `authors` | 2 records roots | Separate target schemas | Join cardinality and source consistency are independent; fully transformed content observed |
| 10 | Complex JSON with authored Draft 2020-12 → `catalog` | `catalog: document` | **Authored schema validation, not inference** | All authored nested `$ref` constraints must apply; model-generated catalog schema is a diagnostic comparison only |
| 11 | Paginated remote API → `remoteProducts` | `remoteProducts: records` (2) | Authored/frozen or initial inference | A complete selected target does not imply upstream API snapshot consistency (F05) |
| 12 | Header-only CSV → `emptyMembers` | `emptyMembers: records` (0) | **Initial inference** | Only `type=array/items=object` justified by authored root; zero field evidence; publication-strength policy exposed |
| 13 | XML mixed-content → `xmlArticle` | `xmlArticle: document` | Authored or initial inference | Ordered child arrays and mixed node kinds representable; namespaces/text fidelity is adapter concern |

## Counterfactual model crosscheck

The portable Python oracle synthesizes **17** example schema artifacts (one per target root). It checks the outputs against the original materialized targets under an independent Draft 2020-12 validator. The generated schema under UC-10 is **not substituted** for the case's authored schema. All output fixture schemas in this pack are **illustrative synthesized schemas**, not automatically accepted frozen production contracts.

## Four critical traces

### UC-01: CSV first bootstrap

CSV → source-native selection → exact string-valued Source JSON → authored `records` materialization → synthesize target `items` object properties `string`; no inference of numeric member numbers → self-conformance integrity check → optional identity/semantic checks → freeze schema and seal generation together. A new integer-typed field value on refresh fails the *frozen* inferred field-type assertion, even though a new schema could be synthesized from it; no automatic widening is allowed.

### UC-06: Inherited metadata

Multiple Markdown/source metadata projections → F03 ordered inheritance → final effective page records → **infer from final materialized records** → compile/verify → descriptors and representation producers → seal. A change in ancestor metadata is an input dependency of both target values and any new schema-evolution analysis, not merely a presentation concern.

### UC-10: Authored exact schema

JSON source → identity projection → `catalog` document → compile explicit Draft 2020-12 schema with offline registry → validate the exact target → qualifying semantic/representation checks → seal. Do **not** run inference to rescue an authored validation failure. Source schema and target schema coincide here **only because the author explicitly binds the appropriate target schema**.

### UC-12: Empty corpus

Header-only CSV → JSON `[]` → declared records materialization → synthesize root array + object item (known from declaration) → record count 0, field evidence empty → compile/self-check → either seal with **weakness disclosure** or block under configured `minimumStrength` policy. Later records can contain arbitrary new fields under the weak frozen schema; this is not a defect in JSON Schema or an inference promise.

## Cross-pipeline conclusion

No case forces a third Content Collection topology or source-format-specific schema engine. The actual gaps lie in inference policy, source/target schema binding, stable schema revision lifecycle, effective descriptors, and completeness evidence. These are localized F04/F05 interfaces with explicit failure semantics.
