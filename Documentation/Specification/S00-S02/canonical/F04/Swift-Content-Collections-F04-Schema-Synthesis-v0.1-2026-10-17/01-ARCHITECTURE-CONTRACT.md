# F-04 — Target Schema Synthesis, Authority, and Inference Strength

**Status:** proposed v0.1 logical architecture; independent Python oracle and official Draft 2020-12 spec crosscheck. **Not** a Swift-JSON integration or product implementation.

## Decision in one paragraph

Every owning Content Collection has exactly one compiled Draft 2020-12 **target** schema describing its post-`JSONTransform` materialized JSON root. A developer may supply that schema; provide declarations from which it is generated; accept a previously frozen inferred schema; or bootstrap an inferred schema from a **completed, declared-scope materialized target**. Initial inference is **constructive and descriptive**, not independent proof of the intended meaning of data. A frozen inference, by contrast, becomes an independent constraint on a *later* target. Every variant needs an immutable evidence record, schema identity, finite-resource accounting, and separate identity/reference/representation qualification.

## 1. Input/output boundary

```
Authorized Source JSON + F01 facts + F02 fan-out + F03 stage DAG
                 |
              JSONTransform (authored materialization)
                 |
     Exact target JSON: `document` or `records`
                 |
      TARGET SCHEMA AUTHORITY SWITCH (F04)
      /           |                |           \
 authored    declarations     first inference   frozen inference
   |              |                |              |
 compile       generate       observe + synthesize   resolve pinned revision
 validate      validate       integrity validation  validate
      \           |                |           /
         compiled schema + evidence + target receipt
                 |
      content-semantic qualification / F05 seal
```

The schema stage **does not** select source rows, normalize strings, transform target JSON, coerce types, apply defaults, create content identities, check semantic references, prepare HTML, or decide upstream snapshot consistency. Those operations have their own owners. Source schemas remain optional annotations and explicit checks, never competing authority over the finished target.

## 2. Four target schema authorities

| Authority | Preconditions | Required F04 work | Guarantee | Implications |
|---|---|---|---|---|
| **Authored** | Explicit schema document + offline dependency registry | Compile meta-schema/vocabularies/references; validate target | Independent conformance to declared assertions | Schema is authoritative; no fallback inference after validation fails |
| **Declaration-generated** | Explicit field/type/constraint declarations and a versioned generator | Generate valid schema; compile; validate target | Independent conformance to declarations | The generator is not a generic inference engine; declaration changes are schema changes |
| **Inferred bootstrap** | No prior frozen schema; target stream completed within accepted scope; explicit inference profile | Observe target; generate Draft 2020-12; compile; integrity-check against target; report gaps; freeze only with successful generation | Self-descriptive structural compatibility | *Not* independent content correctness; weak inference may be accepted with disclosure |
| **Frozen inferred** | Existing pinned schema authority selected by collection + generation policy | Resolve exact version offline; compile/reuse; validate new target | Independent structural constraints from accepted earlier version | No silent widening/re-inference, even if current data changed |

When a target is derived from multiple sources, **all** required materialization streams must complete before bootstrap inference can finalize. Any source schema is distinct from the target schema. The full source may be optional to validate when selection coverage is explicitly scoped (F05).

## 3. Two authored root modes, one schema dialect

- `document`: exactly one exact JSON root; it may be an object, scalar, array or nested tree. Its observed root type can be inferred from the value.
- `records`: one logical array of zero or more JSON **objects**. Object item type is imposed by the authored root contract, including when the array is empty. An identity policy is optional and separate.
- A records root's schema is an ordinary array schema with `items` defining a collective item contract. Item entries need not be identical. Mixed types and explicit variants are representable without inventing a separate collection topology.
- The same JSON array can be `document` or `records`; the author chooses. If records mode is declared and an element is a scalar, **materialization** fails before inference.

## 4. The law of inference

**Every positive assertion emitted by a synthesizer must be justified by one of:** (a) the declared materialization root; (b) a developer declaration; (c) an observed fact explicitly promoted to an assertion under a known, versioned inference policy. No schema assertion is silently promoted to semantic authority just because it happens to fit the current corpus.

`structural-v1` is the proposed ergonomic default:

1. Exact observed JSON value types are reflected in `type`, including mathematical `integer` and `number` distinction.
2. Object `properties` are generated for observed keys, with per-field union types as needed.
3. `required`, `additionalProperties: false`, numeric ranges, `enum`, `const`, `format`, `uniqueItems`, array length bounds and string patterns are **not** inferred from mere absence or coincidence by default.
4. Nested arrays use a single general `items` schema composed from observed elements; an empty array contributes no evidence of an item type, so nested `items: true` is honest.
5. An empty records root receives `{"type":"array","items":{"type":"object"}}` (plus `$schema`) because the authored root mode provides the object constraint; there is no guessed field schema.
6. With sparse fields, `missing` is a property absence observation; a present `null` is a value observation. Both are reported separately.
7. The compiler can synthesize one schema from exact union observations without inventing `oneOf` discriminants, closed shapes or business meanings.
8. The schema is compiled and the **completed first candidate** is validated against it as an *integrity check* before sealing. A failure indicates an implementation/configuration defect, not that the developer's data violated an external schema.

An explicit, versioned `observed-required-v1` option additionally promotes fields present in **every** observed object at a given shape location to `required` assertions. Its source is still observational. It may be useful as a more restrictive frozen contract; it is never silently chosen by the compiler.

## 5. No universal numeric strength score

The F04 evidence report exposes independent dimensions:

| Dimension | Examples | Can inference establish it? |
|---|---|---|
| **Authority** | authored, declaration-generated, inferred-bootstrap, frozen-inferred | Yes, from plan/schema history |
| **Target coverage** | all materialized records; selected-scope only; incomplete | Only after completion receipts; incomplete cannot finish |
| **Structural evidence** | record count; fields observed; observed value-type union; null/absence counts; empty arrays | Yes, under exact observation |
| **Assertion policy** | `structural-v1` vs `observed-required-v1` | Yes, explicit version |
| **Strength gaps** | zero records, unknown nested item type, weak requiredness, open object | Yes, report honestly |
| **Semantic assurance** | valid author reference, HTML safe context, price business meaning | **No**; separately qualified |
| **Future stability** | draft or pinned frozen schema | Yes, from accepted generation state |

A weak schema is a perfectly valid schema. It does not establish strong drift detection. We should avoid labels like `95% accurate inference`: completeness of observation is not probabilistic confidence in domain semantics.

## 6. Schema lifecycle / promotion

1. Resolve the collection's strategy **before acquisition**; for a refresh, an existing frozen inference takes precedence unless explicit evolution is requested.
2. Materialize target; require evidence of its authorized completion.
3. If inference bootstrap: construct **candidate schema + evidence report** under finite quotas; compile and validate against the completed target.
4. Apply explicitly configured publication policy. Proposed ergonomic default: `bootstrap: autoFreezeWithReport`, `minimumStrength: allowWeak`, with clearly visible gaps. Stricter deployments can require declarations or block underconstrained bootstrap.
5. Freeze the exact schema artifact, inference profile version, evidence origin, source-selection fingerprint and compiler revision with the same generation candidate. Activation succeeds or fails as a unit (F05).
6. On refresh, validate the new target against the pinned schema. **No automatic re-inference** to make invalid new data pass.
7. Explicit schema evolution constructs a **new proposed schema version**, validates the full new target, assesses weakening/strengthening changes, and promotes only under an authored policy; failed promotion preserves the previous active generation/schema.

**Provisional design verdict:** **conditional logical pass.** Inference is compatible with one exact JSON value model, the existing schema compiler, two root shapes, and streaming; the harder obligations concern explicit profile semantics, persistent schema authority, effective descriptors and target revalidation under bounded staging.
