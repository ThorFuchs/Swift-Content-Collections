# F-04 — Decisions and Implementation-Open Questions

**Status:** 22 proposed logical rules; implementation details still unqualified. Do not mistake this document for user ratification or production code.

## 1. Proposed constitutional rules

1. **SCC-F04-001 — One mandatory authoritative target schema.** Each owning document/records Content Collection must carry exactly one compiled Draft 2020-12 target schema, independently of original source format.
2. **SCC-F04-002 — Root topology is authored.** `document` or `records` is declared before materialization and is never inferred from file extension or source JSON root type.
3. **SCC-F04-003 — Four schema authorities.** Authored, declaration-generated, first-run inferred, and frozen inferred schemas have distinguishable source and guarantees.
4. **SCC-F04-004 — Source/target contract separation.** Source schema metadata may guide explicit transformations but does not automatically become the target schema.
5. **SCC-F04-005 — No authored-validation fallback.** A failed authored/declared/frozen schema validation cannot silently invoke inference to accept the data.
6. **SCC-F04-006 — Complete target prerequisite.** No inferred schema may finalize from partial, failed or cancelled materialization. Source and target declared-scope completion are distinct F05 claims.
7. **SCC-F04-007 — Constructive first inference.** Bootstrap synthesis constructs a descriptive schema and integrity-checks it against the completed target; this is not evidence of independent content correctness.
8. **SCC-F04-008 — Empty records truthfulness.** An empty `records` root implies an array of objects from authored mode and zero field-type evidence, not guessed fields.
9. **SCC-F04-009 — Empty/nested uncertainty disclosure.** A missing observation or empty nested array must produce a valid but appropriately weak schema and an explicit evidence gap.
10. **SCC-F04-010 — Missing/null/empty distinction.** Absence, present null and present empty values remain distinct in inference summaries and output assertions.
11. **SCC-F04-011 — Exact numerical semantics.** Numeric inference uses exact Swift-JSON mathematical values, including mathematical integrality; no Double rounding or fixed-width coercion.
12. **SCC-F04-012 — Conservative structural default.** No speculative requiredness, closedness, enums, patterns, limits, formats, uniqueItems or business semantics are inferred by default.
13. **SCC-F04-013 — Opt-in observed assertions.** Promoting observed common fields to `required` or other supported assertions requires a declared versioned policy with evidence of its observational origin.
14. **SCC-F04-014 — Explicit variant semantics.** Do not invent `oneOf` discriminants or branch annotations from heterogeneous records by default. Authored/declared variants are allowed.
15. **SCC-F04-015 — Schema/evidence separation.** The emitted ordinary JSON Schema is the validation contract; inference reports include observation coverage and authority/strength gaps outside the schema instance data.
16. **SCC-F04-016 — Deterministic finite synthesis.** Summary construction, field sorting, schema bytes and compiler work have finite quotas; overflow fails rather than discarding observations.
17. **SCC-F04-017 — Atomic first freeze.** Bootstrap schema and candidate content activation are coupled under the same immutable generation; failure preserves previous active state.
18. **SCC-F04-018 — No silent widening of frozen schemas.** Refresh uses pinned schema authority. Evolution requires explicit proposal and version transition; incompatible candidates fail.
19. **SCC-F04-019 — Applicable descriptor distinction.** Immediate raw declarations are not effective instance descriptors. Resolve only applicable successful annotations and explicit conflict policy.
20. **SCC-F04-020 — Schema annotations do not mutate content.** `default`, `format` annotation, titles and descriptions are not normalization/conversion/HTML instructions.
21. **SCC-F04-021 — Dependency/reuse soundness.** Schema revision/profile/target selection/transform inputs participate in F03 invalidation; deletion correctness and negative dependencies require safe recompute or proven exact deltas.
22. **SCC-F04-022 — Coverage and content semantics remain separate.** Schema qualification cannot upgrade acquisition completeness, cross-source consistency, identity/reference validation or final F05 sealing claims.

## 2. Implementation-open questions

- **F04-O01:** Precise Swift 6 value-ownership API for a bounded, pull-driven synthesizer consuming `JSON` object records while the target is simultaneously staged for sealing.
- **F04-O02:** Exact `JSONTransform` output event/stream integration; stage-global transforms and revalidation barriers.
- **F04-O03:** Whether first bootstrap should require replay of staged target or accept a proof-by-construction certificate for restricted inference profiles; default design requires independent integrity validation.
- **F04-O04:** Public syntax and source of schema declarations, including type/required/format annotations and tagged variants.
- **F04-O05:** Versioned inference-profile surface, minimum-strength policy and migration rules for earlier weak frozen schemas.
- **F04-O06:** Schema artifact canonicalization, logical identity and proof of stable cross-platform exact numeric handling.
- **F04-O07:** Full Swift-JSON schema-engine integration for compiler/validator format vocabulary options and supported references, including explicit offline registries.
- **F04-O08:** Effective descriptor resolver API through `allOf`, `oneOf`, `$ref`, `$dynamicRef`, conditional schemas and context-dependent annotations.
- **F04-O09:** Deterministic conflict/precedence policy for multiple applicable titles/descriptions and other annotations.
- **F04-O10:** `document` root with large nested streamable structure: staging vs streaming synthesis and validation cost bounds.
- **F04-O11:** Observable method for schema strengthening/weaking diff (semantic inclusion is not assumed decidable for all recursive schemas); developer review controls.
- **F04-O12:** Exact persisted freeze/activation commit protocol (co-designed with F05) and rollback of cache artifacts.
- **F04-O13:** Cache-safe incremental inference evidence after deletions/renames/join membership change; initial implementation may fully recompute.
- **F04-O14:** Target source-selection coverage fingerprint and linkage to F05 consistency policy without claiming whole original-source validity.
- **F04-O15:** Meaning of `records` for byte-stream-backed, lazy or resource-indexed entries and interaction with Content Body representations.
- **F04-O16:** Serialization quotas, schema property order, inline `$defs` reuse, recursive schemas and descriptor interning performance.

## 3. Recommended gate sequence

1. Incorporate the 22 rules as **proposed** constraints of the provisional baseline.
2. Finish F05: consistency, selected-scope verification, multi-source evidence and atomic generation activation.
3. After the *whole* architecture is coherent, run one real Swift 6.4 integration using `JSONStreaming`, a qualified `JSONTransform` materialization, `JSONSchemaCompiler/Validator` and a frozen schema candidate. Cover: empty corpus, sparse/null, exact large/decimal numbers, incompatible refresh and schema-evolution policy. Compare clean vs incremental results; measure bounded staging.

**Logical F04 gate:** conditional pass. The static model and actual schema specification agree on the basic laws. Effective descriptors, persistence and streaming performance remain unproven.
