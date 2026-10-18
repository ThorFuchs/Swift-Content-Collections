# F-04 — Empty, Sparse, Heterogeneous, and Nested Values

This is the hardest design area, because **validity** and **informative constraint strength** must remain distinct.

## Empty records (`[]`)

An authored `records` mode declares array-of-objects. With no admitted elements, the strongest purely structural schema justified by that declaration is:

```json
{"$schema":"https://json-schema.org/draft/2020-12/schema", "type":"array", "items":{"type":"object"}}
```

It accepts empty arrays and any arrays of JSON objects. It cannot assert field types, required fields or future ID stability. Explicit `identity: sku` is a separate semantic requirement: when there are no records, uniqueness is vacuously satisfied; future records must provide conforming, unique IDs under that declared policy.

**Publication policy:** allow weak first-run schema with explicit report by default for ergonomic CSV bootstrap; optionally `minimumStrength: requireItemDeclaration` or an authored schema. Do not claim all businesses need the same policy. Freezing a weak schema creates a stable contract but **not** meaningful future field-drift detection.

## Empty document values (`{}`, `[]`, `null`, `""`)

A `document` root can legitimately be any exact JSON value. These four examples each produce different assertions: object, array (unconstrained items), null, and string. An empty object does not mean there are no permitted properties; an empty array cannot reveal item types. Unlike records mode, `document` mode has no implicit object-item declaration.

## Sparse objects, observed null, and heterogeneous fields

Example: `[ {"n":null}, {}, {"n":"x"} ]` has an observed optional `n` field whose observed values have types `null|string`. The default schema may constrain *values when present* to null/string while leaving `required` absent. The evidence retains `present=2`, `absent=1`, `observedNull=true`.

**Policy switch:** `observed-required-v1` promotes universally present fields to `required`. This can be operationally useful after freezing but is not proof that the requirement reflects business intent. `required` is deliberately not inferred from a field appearing in a single record by default.

## Mixed document variants in one records array

A homogeneous `items` schema is useful, but **does not imply identical records**. Default inferring an open object with union-typed properties is conservative. A schema with `oneOf` or discriminator `const` fields is separately authored or generated from explicit declarations. For variant-specific titles/descriptions/descriptors, evaluation must resolve the actual matching branch rather than grabbing a union of titles from inapplicable branches.

## Nested arrays and recursive document trees

The simple model reports observed item shapes as one `items` union schema. For a DOM-like tree, children may be text nodes and element objects; their mixed kinds are structurally representable in Draft 2020-12. An authored recursive schema using `$ref` or `$dynamicRef` may assert much more than observational inference, including element tag names or content constraints. A compiler must not invent a recursive fixed point solely because similar shapes appear at multiple depths.

## The strictness paradox

If the first observed target contains only `[{"price":20}]`, then both these schemas accept it:

- `{"type":"array","items":{"type":"object","properties":{"price":{"type":"integer"}}}}`
- `{"type":"array","items":{"type":"object","properties":{"price":{"type":"integer"}},"required":["price"],"additionalProperties":false}}`

The second is stricter, but the added assertions have **no independent justification** from the sample alone. Our default chooses the former. An author can explicitly require stronger behavior. This prevents the system from selling conjecture as contract.

## Proof-oriented acceptance examples

| Case | Expected truthful result |
|---|---|
| Header-only CSV | Empty records, item object imposed by root, zero field evidence |
| CSV `"00123"` | Field `string`, never `integer` |
| CSV `"true"` | Field `string`, never `boolean` |
| `1.000` exact JSON value | JSON Schema `integer` by mathematical value |
| `1.000000000000001` | `number`, not integer after lossy Double rounding |
| `null` and missing | Distinct recorded observations |
| Mixed `"v"`, `5`, `null` | Open observed type union, no implicit `oneOf` |
| All records have `id` | Recorded as universally present; `required` only per policy/author declaration |
| Empty nested list | `items: true`, evidence gap |
| New unknown property on refresh | Permitted by open inferred schema unless additional authored/frozen constraints disallow |
| Unresolved author ID | Semantic F03/F05 failure even when inferred JSON Schema accepts |
| Huge field-name cardinality | Quota failure, not arbitrary grouping or silent truncation |
