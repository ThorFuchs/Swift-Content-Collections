# F-04 — From Compiled Target Schema to Effective Descriptors

An often overlooked boundary: **raw schema declarations are not the same as the annotations applicable to a particular instance**.

## Why this matters

JSON Schema supports `$ref`, `$dynamicRef`, `allOf`, `anyOf`, `oneOf`, `if/then/else`, and conditional evaluation. A field `title` can inherit applicable annotations through more than one branch. A naive `schema.properties.title.description` lookup cannot establish the description of an instance in a nested or conditional schema.

The Draft 2020-12 Core rules govern collection of annotations from successfully evaluated schema branches, and annotations must not be taken from failed branches. Where applicable annotations conflict, the Content Descriptor contract needs an explicit precedence/ambiguity policy, not arbitrary last-write-wins.

## Two API levels

1. **Declared schema inspection:** immediate keywords at a location, with no promise that they apply to a particular instance. Useful for editor tooling and debugging.
2. **Effective content descriptor:** after successful validation of an instance under a compiled schema, resolve applicable title, description, type, format, constraints and other declared semantic roles. Preserve branch/instance context; do not flatten into one global field schema when variants differ.

Exact Swift-JSON v1.6.0 source check (commit `f975ac1c5a18af9b422db0994cbc551fd37eee2f`): `JSONSchemaNodeView` explicitly says inspection **does not infer an effective schema**. `JSONSchemaOptions.collectAnnotations` and validator result facilities exist, but their present coverage must be qualified before using them for our full descriptor model. Content Collections must not assume inspection is effective-descriptor resolution.

## Descriptor rules

- Every exposed property can provide `title` and `description` as **present UI/API fields**; absent annotations yield empty strings with origin marker `notDeclared`, never fabricated prose.
- Distinguish `format` annotation from enforced format assertion (Draft 2020-12 default format-annotation vocabulary).
- `default` is a schema annotation, not an instruction to mutate JSON or fill missing values.
- Shared immutable descriptor instances may be interned by effective schema context *and applicable branch conditions*, not merely raw JSON field names. Evidence structural paths use typed property/array-item segments, never ambiguous `/*` display pointers as authoritative identities.
- `allOf` can apply multiple constraints; `oneOf` demands exactly one success; conditional/descriptive annotations must be resolved for the instance context.
- A source-provided title is not equivalent to an authored schema title. If an explicit mapping imports source metadata into target descriptor annotations, record that authority.
- A descriptor can indicate `inferred`/`authored`/`declaration-generated` and the effective schema revision. “Inferred field type” does not mean “known intended meaning.”

## Non-goals for F-04

Do not synthesize HTML from schema `contentMediaType`, imply a content schema title from a filename, fetch remote `$ref` resources, or use `default` to insert missing JSON. Prepared representations remain a later qualification stage, and Liquid's system property vocabulary remains controlled by Swift-Liquid.

## Minimum qualification scenario

Authored `oneOf` differentiates `article` and `tutorial`, with distinct descriptions. Validate an article. An effective descriptor for its `title` must not pick up the tutorial-specific annotation, and a conflicting/ambiguous successful-branch annotation must be handled by declared policy. Exact behavior must be validated against the actual Swift-JSON evaluation annotation APIs in the future integration gate; the independent F04 Python model does not pretend to implement this.
