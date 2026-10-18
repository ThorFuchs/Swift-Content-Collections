# F-04 — Standards and Implementation Evidence

## JSON Schema Draft 2020-12 (normative target dialect)

- Core vocabulary and applicator semantics: https://json-schema.org/draft/2020-12/json-schema-core
- Validation vocabulary: https://json-schema.org/draft/2020-12/json-schema-validation
- Official release notes: https://json-schema.org/draft/2020-12/release-notes
- Specification entry point: https://json-schema.org/specification

Grounded observations:

1. An instance is a JSON value with primitive types `null`, `boolean`, `object`, `array`, `number` or `string`. `integer` is a mathematical subset of numbers, not a separate representation type.
2. `required` restricts **presence** of object properties. A missing property is not a present `null` value.
3. `items` in Draft 2020-12 is the homogeneous array-item applicator; `prefixItems` is for positional tuple positions. Do not use Draft-07 tuple assumptions.
4. `oneOf` is exactly-one-success, not a convenient synonym for any variant union. `anyOf` permits multiple branches; `type` arrays cover primitive unions.
5. `$ref`/`$dynamicRef` and nested applicators have contextual semantics. Declared keyword inspection is not sufficient to resolve effective instance annotations.
6. Standard 2020-12 `format` is an annotation by default; assertion needs the appropriate vocabulary/option. `default` does not automatically mutate an instance.
7. Array `uniqueItems` is equality of **entire** elements, not a unique `sku`/record-ID index; the latter is an SCC semantic rule.

## Pin: Swift-JSON v1.6.0 repository evidence

GitHub source snapshot: `ThorFuchs/Swift-JSON`, commit `f975ac1c5a18af9b422db0994cbc551fd37eee2f` (2026-10-16). Inspection was read-only.

- `Sources/JSONSchema/Compilation/JSONSchemaCompiler.swift`: immutable compiler, offline registry, bounded schema compilation, meta-schema and reference treatment.
- `Sources/JSONSchema/Compilation/CompiledJSONSchema.swift`: immutable compiled plan, reusable across tasks, `validate` convenience and declared node inspection.
- `Sources/JSONSchema/Evaluation/JSONSchemaValidator.swift`: independent evaluation state and resource budgets.
- `Sources/JSONSchema/Limits/JSONSchemaOptions.swift`: optional format assertions, annotation collection and validation options.
- `Sources/JSONSchema/Inspection/JSONSchemaNodeView.swift`: **explicitly does not infer an effective schema**; direct declarations and initial reference targets are not instance-applicable descriptors.
- `Sources/JSONSchema/Documentation.docc/OfflineValidation.md`: schema documents/registry supplied explicitly, no network lookup at validation.

Pinned source links:

- https://github.com/ThorFuchs/Swift-JSON/blob/f975ac1c5a18af9b422db0994cbc551fd37eee2f/Sources/JSONSchema/Compilation/JSONSchemaCompiler.swift
- https://github.com/ThorFuchs/Swift-JSON/blob/f975ac1c5a18af9b422db0994cbc551fd37eee2f/Sources/JSONSchema/Inspection/JSONSchemaNodeView.swift
- https://github.com/ThorFuchs/Swift-JSON/blob/f975ac1c5a18af9b422db0994cbc551fd37eee2f/Sources/JSONSchema/Limits/JSONSchemaOptions.swift

**What this does not establish:** Swift-JSON does not (in the inspected schema module) implement SCC's target-schema synthesizer, a user-facing inference-strength report, schema freeze/promotion protocol, full instance-effective `ContentDescriptor` semantics, or asynchronous integration with JSONTransform. These are architecture/implementation tasks proposed for SCC, not preexisting product features.

## Peer crosscheck (Astro, Jekyll, Zensical, Hugo)

F03's upstream peer reports established materialization and derivation behaviors. F04's comparison is narrower:

| Peer | Relevant behavior | Boundary implication for SCC |
|---|---|---|
| Astro | Loader entries may be checked by optional developer Zod schema; entry-oriented | SCC makes target compiled JSON Schema mandatory but permits inference bootstrap; must still provide good authoring ergonomics |
| Jekyll | Data files produce Ruby objects available as site data; no universal mandatory inferred JSON Schema | SCC's additional schema report is a product commitment, not something Jekyll has demonstrated end-to-end |
| Zensical | Strong document/page semantics and metadata pipeline; no generic automatic JSON Schema for every published collection | Effective schema/descriptor must be independent of publisher page model |
| Hugo | Data decoding and content adapters can turn structured values into pages; schema inference not a general content-adapter authority | A source schema or page configuration cannot substitute for qualified target schema |

This comparison is **conceptual**, not an implementation-performance ranking. It does not assert parity with peers' publishing features or source-format fidelity.
