# F-04 — Structural Inference Algorithm and Evidence

## 1. Observation input

Input is **post-materialization** exact JSON from a declared `document` root or a `records`-array logical stream. `JSONTransform` has already performed normalization, selection, joins, derived value creation and explicit conversions. Do not inspect CSV spelling, YAML tags or source file shape to infer a target constraint.

The synthesizer accepts provisional target elements into a finite summary but does not issue a completed schema until the materialization stream and all required source/derivation dependencies are certified completed. A JSON array can be produced incrementally; inference does **not** require building a second full copy of its elements. A singleton may be retained, staged or traversed incrementally according to qualified parser/transform capabilities.

## 2. The summary lattice (proposed)

For each observed instance location/structural path maintain a finite summary:

- `observedKinds`: set of JSON instance kinds; distinguish mathematical integers from nonintegral numbers and simplify `integer | number` into `number`.
- Object observations: number of object occurrences, exact property-name set, number of **object** occurrences containing each property, plus child shape summaries.
- Array observations: number of arrays, count of empty arrays, total encountered items, and union summary of all item values.
- Root records observations: count of admitted record objects (separate from source rows pruned before materialization).
- Bounded depth, names, schema nodes, schema bytes, total observations, exact work and accumulation limits.
- Evidence location identities are **typed structural paths** (property-name segment versus array-item segment). A user-facing `/*` display path is not a JSON Pointer, because the wildcard `*` would collide with a literal object key named `*`. Do not key dependency or descriptor evidence by that display string.

The **types** of two different object shapes merge into a union of observed property types, *not* into a schema pretending that every property is mandatory. An array of documents with different metadata fields therefore has a single item contract with appropriately optional fields.

### Example

```json
[
  {"id":"one","summary":null,"tags":["math"]},
  {"id":"two","tags":[]},
  {"id":"three","summary":"Hello","tags":["notes"]}
]
```

The default schema relevant fragment is:

```json
{
  "type":"array",
  "items":{
    "type":"object",
    "properties":{
      "id":{"type":"string"},
      "summary":{"type":["null","string"]},
      "tags":{"type":"array","items":{"type":"string"}}
    }
  }
}
```

`summary` is observed absent in one entry, null in one, string in another. It is **not required** under conservative `structural-v1`; the evidence report describes all three observations. `tags` is an array, and item `string` is supported by observed nonempty arrays even though one array was empty.

## 3. Strict rules for exact numerics

JSON Schema's `integer` describes **mathematical integral values**, not tokens spelled without a decimal point. An exact parsed JSON value `1.000` belongs to `integer`; `1.0000000000000000001` belongs to `number`. Swift-JSON's exact numeric value model must decide this without binary Float rounding or signed/unsigned machine-width coercion.

Never infer `minimum`, `maximum`, `multipleOf`, `exclusiveMinimum` or `enum` from sample extrema under the default profile. A sample maximum of 100 does not establish that 101 is invalid. If authored policies intentionally promote such observations, record their origin and version and run strict model/Swift qualifications before activation.

## 4. Null, absent, empty, and deleted

- Object property not present: **missing**, outside the JSON instance's value set. May inform `required` **only** under an explicit inference policy; never auto-create `null`.
- Present property with JSON `null`: observed `null` type for that field; may appear in a union such as `{"type":["null","string"]}`.
- Empty string `""`: observed string; not missing/null.
- Empty object `{}`: object type with no inferred properties. Does **not** imply no properties are permitted (`additionalProperties: false`).
- Empty array `[]`: array type with zero item type observations; `items: true` or an equivalent unconstrained item schema is appropriate unless declared constraints restrict it.
- Deleted property or record on refresh: the frozen schema is **not** recomputed to accommodate the deletion. Requiredness and identity checks may reject it depending on their independent policies.

## 5. Variants and conditional schemas

One array of records may contain article/tutorial/reference variants. The default synthesizer produces a merged **conservative item schema**; it does not silently infer a discriminator or invent `oneOf` branches. `oneOf` requires exactly one matching branch; superficially different shapes can overlap and reject valid records. For semantic variants, provide an authored tagged-union declaration, a full authored schema, or an explicit qualified variant synthesis profile.

Cross-field correlations, conditional validation (`if/then/else`), `dependentRequired` and recursive schemas cannot generally be inferred from finite observations as durable intended rules. They are valid *authored* schema capabilities and must not be lost in validation or descriptor application.

## 6. Synthesizer proof obligations

- Deterministic summary merge: permutation of independent record order does not change the schema (though the records-root output order itself is significant).
- Sound overapproximation of all admitted target values: every value observed must satisfy the synthesized structural assertions.
- No undercount on delete/reuse: exact incremental summaries need per-contribution counts and properly scoped invalidation; otherwise recompute from the full eligible target.
- No implicit narrowing by sampled prefixes. A selected-scope materialization may be complete for **its declared scope**, but its inferred schema is not evidence about excluded source material.
- Finite resource caps on observation, summary size, schema depth/bytes and compile/validation work. Failure is candidate failure, not silent truncated inference.
- Explicit completion: `schema.finalize` is forbidden if the logical target or required inputs remain provisional.

## 7. Model oracle and caveats

`proof/f04_model.py` demonstrates streaming admission of **records** to one summary and no full target array retention inside the synthesizer. Its `document` admission accepts a prebuilt Python value; the model does not prove Swift async streaming, disk staging or Swift's exact numeric machinery. `jsonschema` in Python is used for the independent Draft 2020-12 check, with an **explicit custom Decimal-aware integer type checker** because the library's default integer type check does not handle exact Decimal integer values. See tests and qualification gaps.
