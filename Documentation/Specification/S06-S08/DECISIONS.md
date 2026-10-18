# Decisions and inherited-rule reconciliation

All earlier normative chapters and 218 inherited detailed rules remain in force. These decisions refine their open shapes. No source archive is modified.

| ID | Decision | Consequence |
|---|---|---|
| D-S06-01 | Entry IDs are exact, nonempty strings scoped to a records collection; policy may be none, optional or required. | Numeric/null/empty IDs are rejected under V1, not silently stringified. Source-origin identity requires an explicit admitted binding. |
| D-S06-02 | ContentReference is an already resolved same-generation entry relation. | Missing input, explicit allowed null and optional unresolved target have separate declared results. Errors never become unresolved. |
| D-S06-03 | Stored views have stableMembers or generationLocal lifetime mode. | Stable mode requires stable IDs for every selected entry. Generation-local mode admits anonymous entries and never exports positional identity as durable. |
| D-S06-04 | View selection returns validated member tokens/ordinals through the qualified JSONTransform binding. | Row-value equality cannot recover owner identity; copying or changing rows is a new target. Actual sibling syntax remains S04. |
| D-S06-05 | Default view duplicates are rejected; preserveOccurrences is explicit. | View position, owning ordinal and stable ID are distinct. Same bytes in different owners remain different members. |
| D-S08-01 | Candidate phase, immutable seal status and active-selection history are separate axes. | Pipelined acquisition/materialization can overlap; sealed metadata is not mutated to active/superseded. Selection is store-owned history. |
| D-S08-02 | Build/generation/store/request allocation IDs are independent opaque 128-bit values. | Generation addresses can be allocated before artifacts; the manifest digest is not embedded in itself. Store admission checks uniqueness. |
| D-S08-03 | SCCV-1 defines exact numeric value using normalized bounded sibling text; original number lexemes are source provenance, not persisted value identity. | Constructed and parsed equal numbers encode equally. Source spelling, whitespace/escapes and raw bytes need an explicit source capture artifact; no lossless-source claim follows from value storage. |
| D-S08-04 | SCCV-1 preserves object insertion order even though JSON semantic equality is order-independent. | Revision equality is conservative observable-product equality, not a universal JSON equality test. Reordered objects may get different revisions. |
| D-S08-05 | SHA-256 raw blob identity and domain-separated typed artifact revision are distinct. | Equal bytes do not merge roles, qualification, ownership or policy; hashing alone grants no trust. |
| D-S08-06 | Activation compares the full captured ContentActiveState token, including monotonic selection epoch and authority revision. | This refines the old generation-ID-only CAS sketch and prevents intervening authority/selection changes from being missed. |
| D-S08-07 | Activation request IDs bind an immutable request and have queryable commit disposition. | Repeating the same committed request returns its original receipt even if a later generation is now active. Changed arguments under the same ID fail. |
| D-S08-08 | V1 does not silently rebase seals, roll back selection, clear pins or recycle generation IDs. | A new plan/build must requalify against the current predecessor. Retired collection pins remain tombstoned to prevent accidental rebootstrap. |
| D-S08-09 | Explicit generation reads may open a retained verified seal that never activated. | This is a deliberate explicit read, marked as such; active opens and default current catalogues cannot select it implicitly. |
| D-S08-10 | Durability is an admitted backend profile, distinct from sealing. | A process-resident in-memory seal is useful but cannot satisfy a persistent crash-durability requirement. S09 must qualify native persistence. |

## View clarification

The original F03 chapter recommended persistent compiled views over identified records only, while allowing strictly generation-scoped positional views as a possible extension. S01 subsequently fixed that anonymous records may appear by generation-local locator. This packet implements that explicit second mode. SCC-F03-008's identified-member requirement is mode-qualified: stable IDs in stableMembers; checked generation/collection/ordinal identity in generationLocal. SCC-F03-009's prohibition on durable positional identity remains unchanged.

## Encoding clarification

Canonical content is exact JSON value meaning, not the original JSON source token stream. Normalized numbers retain every decimal value bit of meaning without preserving token spelling. A public JSONNumber reconstructed by preparation may therefore expose a normalized originalLexeme; callers must use source provenance/capture for original spelling. The codec uses public numericText(style:.normalized,limits:) and bounded parsing, not package-only components or a copied decimal implementation. Implementations must make resident and stored preparation follow the same admission profile.

## Kept open deliberately

S04 actual JSONTransform call shapes; S09 physical formats for paged tables/indexes, single-database activation transaction, blob persistence, multi-process pins/GC and recovery; S10/S11 concrete backends; S12 renderer bridge; S13 manifest authoring/CLI; S14 numerical quotas/diagnostic wire format; S15/S16 platform/CI/scaffold/handoff. These are assigned work, not implied claims of completion.
