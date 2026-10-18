# F-04 — Schema Authority, Freezing, and Evolution

## Source schema is not target schema

An attached source JSON Schema, CSV metadata, database catalog or decoder hint can guide an **explicitly authored** transformation plan. It is never automatically the schema of an extracted/combined target. A source root schema may be explicitly bound as target only if the developer chooses that binding and the target schema's applicability is established. Extracting `/products` from a catalog does not automatically make the source root schema valid for each product record.

## Four strategies

```yaml
# Illustrative configuration, not final public syntax.
collections:
  products:
    materialize: {root: records, source: products}
    schema:
      strategy: inferred
      inferenceProfile: structural-v1
      bootstrap: autoFreezeWithReport
      minimumStrength: allowWeak

  catalog:
    materialize: {root: document, source: catalog}
    schema:
      strategy: authored
      document: catalog.schema.json

  tutorials:
    materialize: {root: records, source: pages}
    schema:
      strategy: declarations
      fields:
        kind: {type: string, required: true}
        title: {type: string, required: true}
```

Authoring strategy and source grants are resolved before runtime. The schema stage cannot silently change strategy in response to a validation failure.

## Inferred first generation

- Complete the declared materialization scope (F02/F03) and synthesize structural assertions.
- Produce an immutable **proposal** and evidence report.
- Compile under pinned Draft 2020-12 and available vocabularies; validate the exact completed target against that proposal to check synthesis integrity.
- Apply bootstrap publication policy: weak permitted with disclosure or weak rejected pending explicit declarations.
- Atomically freeze the proposal alongside the newly activated content generation (F05). No standalone schema commit that could outlive a failed candidate publication.

## Subsequent refresh

The compilation plan resolves the **pinned frozen schema** as authority. The compiler validates materialized content against it. An incompatible change is a failed refresh and leaves the active schema/generation unchanged. There is no silent regenerate-and-replace cycle.

If schema evolution is requested explicitly, produce a candidate **new** schema version and report whether observed samples now satisfy more/fewer constraints. General schema inclusion/equivalence for arbitrary recursive schemas can be undecidable or expensive; do **not** label evolution as automatically proven backward-compatible without a sound qualifying algorithm. Versioned API/schema capability, explicit review of weakened assertions and full target validation are safer than heuristic semantic-version tags.

## Failure modes

| Failure | Outcome |
|---|---|
| Authored schema has invalid meta-schema structure | Compilation failure; no new generation |
| Authored schema unresolved external `$ref` | Explicit offline registry failure; no opportunistic network access |
| New target violates frozen required/property/type assertions | Validation failure; no re-inference |
| First-time empty target under strict minimum-strength policy | Block generation; request declarations or stronger evidence |
| Bootstrap schema exceeds node/byte quotas | Fail candidate; cannot silently omit constraints or discard observations |
| Changed inference algorithm/profile | Requires versioned schema authority transition; no cache collision |
| Candidate source fails late | Neither candidate data nor candidate schema may become active |

## Schema fingerprints and descriptors

Schema artifact identity must incorporate exact schema representation and agreed normalizations (where proven), schema strategy origin, inference profile revision, schema dialect/registry, and compiler/validation policy. Raw property enumeration order may not affect JSON Schema meaning, but schema serialization must be deterministic. Keep separate *semantic content digest* from *schema contract digest*; source/output provenance is a separate evidence axis.

An inferred schema can be frozen for content compilation and still have empty human descriptions. Descriptors should expose explicitly empty description/title fallbacks rather than invent author-friendly prose.
