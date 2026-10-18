# Annex C — Exact Normalization, Source Hints, Schema Synthesis and Semantic Boundary

**Status: proposed contracts.** This annex depends on publicly qualified Swift-JSON JSON/Schema capabilities and, later, the `JSONTransform` product from the separate 1.7.0 implementation train. It does not presume that branch has finished.

## C.1 Three models, not competing JSON engines

| Plane | Data model | Authority | May contain unqualified data? |
|---|---|---|---|
| Source evidence | Envelopes, lexemes, raw table rows, source-native tokens, provenance | Acquisition provider + decoder | Yes |
| Structural representation | Exact Swift-JSON `JSON` and optional source-backed `JSONDocument` | Swift-JSON | Yes until validated |
| Qualified semantic content | Content Entry / Field facade over canonical JSON + body/resources + schema descriptors | Content compiler | No, only after qualification |

Do **not** invent a second general-purpose, recursively structured `DataValue` for the middle plane. A source-native token tree should exist only where a format cannot map faithfully to JSON. Its lifetime ends at explicit normalization (or at a reported failure).

The public Content Value API is semantically distinct from raw JSON, but its **physical storage** may hold an exact JSON payload with type/descriptor handles rather than duplicating all scalar and container storage. This decision is compatible with the earlier Content Value + Shared Descriptor architecture; its precise Swift implementation remains open.

## C.2 Declared normalization semantics

Every normalized field MUST have an attributable mapping operation and policy. Examples:

| Raw source | Default admitted form | Conversion only when declared |
|---|---|---|
| CSV `00123` | `.string("00123")` | Exact integer with schema/field policy (or remain code) |
| CSV `true` | `.string("true")` | Boolean (`true`/`false`) with declared spelling policy |
| CSV empty field | `.string("")` | Null only if explicit blank-as-null operation |
| CSV short row/missing cell | absent | Fill using explicit default, reject, or remain optional |
| JSON explicit `null` | `.null` | Must not become absent without intentional operation |
| JSON exact decimal | `.number(JSONNumber)` | Never implicitly promote to `Double` |
| TOML local date | source-native date token | Qualified exact ISO-style string or semantic date with provenance |
| TOML `inf` / `nan` | source-native nonfinite | Reject or declared tagged/string projection; no JSON number |
| YAML nonstring map key | source-native key | Explicit canonical key conversion with collision detection, or reject |
| Binary bytes | bounded resource/byte token | Encoded string/resource reference via declared profile |
| Markdown source body | separate `ContentSourceBody` | Prepared body and representations only in semantic stage |

Normalization MUST NOT be locale-sensitive or dependent on wall-clock time unless the build explicitly supplies a frozen clock/locale as a declared input. Implicit Unicode NFC normalization is prohibited; exact decoded scalar spellings remain distinguishable according to Swift-JSON's key identity.

## C.3 JSONTransform semantics and content semantics are different

**General structural transforms** (`map`, `select`, `sort`, `group_by`, `getpath`, `setpath`, arithmetic, joins on JSON arrays) belong in Swift-JSON's public transformation library. **Content-specific transforms** resolve Content Entry identities and relationships, attach body/resource semantics, compile descriptors, and qualify prepared representations.

The Content compiler may *orchestrate* a JSONTransform plan but may not fork its runtime with a second value engine. A JSONTransform plan accepts only caller-supplied exact JSON/records; it cannot discover files, fetch a URL, or certify HTML.

```mermaid
flowchart TD
    S["Source record + native hints"]
    J["Exact JSON normalized candidate"]
    P["JSONTransform compiled plan"]
    C["Content Schema / semantic qualification"]
    E["Content Entry"]
    S --> J
    P -."operates on exact JSON".-> J
    J --> C --> E
```

Potential optimizations may fuse exact decoding, record extraction and filtering where preservation/evaluation rules are proven equivalent; they must not skip full source completion or final schema validation.

## C.4 Schema strategies and provenance

**Every sealed owning collection has a particular compiled JSON Schema and additional Content Schema qualification rules.** The schema strategy is one of:

1. **Authored** — approved JSON Schema + qualified content extension. Strongest domain authority when authored appropriately.
2. **Declared/generated** — explicit Swift/manifest field declarations converted into an immutable JSON Schema. The compiler checks the resulting schema before using it.
3. **Inferred** — deterministic structure inferred from normalized candidate observations. The schema may be weak, never silently content-authoritative beyond the observed structure.

The `ContentSchemaOrigin` record MUST state origin category, producing plan/version, source observation coverage, policy, confidence limitations and canonical schema identity. Unknown origin and unknown constraint strength must not masquerade as authored declarations.

### External schema hints

```text
SourceSchemaHint
  origin: source provider + source record/location
  evidenceType: SQL column / GraphQL field / CSV header / decoder native token / sample observation
  suggestedType / nullability / key / format / description
  coverage: known columns, observed values, complete source or bounded sample
  authority: observational; never a validator verdict
```

A SQL `NOT NULL` hint may strengthen a proposed schema only when an explicitly selected policy trusts the provider metadata and the normalized values meet that condition. A GraphQL schema description may be displayed as a *source description* or copied through an approved mapping; it must not silently become an authored Content Schema description.

## C.5 Synthetic schema inference algorithm — proposed minimum

### Bootstrap

1. Complete source acquisition/extraction for the selected inference observation scope. If sampling is allowed, record sample selection and incompleteness. A streamed inference stage may use finite structural accumulators when this produces the same results as complete observation.
2. Normalize candidates using declared structure-preserving/conversion plans (prefer exact JSON).
3. Collect per-field: occurrence count; explicit null count; observed JSON kinds; exact numeric classes/constraints only if policy; array element observations; object depth; source hint locations; available descriptions and declared identity policy.
4. Reconcile type sets conservatively: mixed kinds remain unions or explicit conflicts according to policy; all-null types remain unknown beyond nullability; empty array element kind remains unknown; absent fields are not null.
5. Construct the schema in one deterministic field ordering; explicitly select `required`, `additionalProperties`, allowed property names and nullable types based on **published inference policy**, not first-seen accident.
6. Compile the generated schema using Swift-JSON's `JSONSchemaCompiler` and validate every normalized candidate admitted to publication.
7. Record inferred strength/weakness and freeze the schema identity before sealing; persisted lock/reference policy depends on host workflow.

### Conservative initial policy

- The Content Entry **identity** is mandatory through an explicit ID policy (e.g. stable `id` field, manifest mapping or deterministic host identity); schema inference does not invent random IDs.
- All other observed fields MAY remain optional by default even when they occurred in every small sample, unless the selected inference policy explicitly declares `requiredByObservedPresence` (with coverage evidence).
- `additionalProperties: false` MAY be chosen only when the inferred field inventory is complete for the intended contract and frozen. It will then reject new fields until schema evolution.
- A field observed only as `null` is nullable with unknown non-null domain; fail if a domain-specific non-null type is required.
- A field with only empty arrays has unknown item type. Never claim `items: {"type":"string"}` from no sample.
- A field's `description` accessor exists but may be `""`; source name and observed values do not justify fabricated editorial prose.
- For zero entries, require declared fields or an explicitly opted-in **weak-schema** outcome, with documented absence of observational evidence.

### Example

Observed normalized candidates:

```json
[
  {"id":"a1","title":"Introduction","published":true,"summary":"Our first article"},
  {"id":"a2","title":"Second article","published":false}
]
```

A conservative, **illustrative** synthesized item schema:

```json
{
  "$schema": "https://json-schema.org/draft/2020-12/schema",
  "type": "object",
  "properties": {
    "id": {"type":"string"},
    "title": {"type":"string"},
    "published": {"type":"boolean"},
    "summary": {"type":"string"}
  },
  "required": ["id"],
  "additionalProperties": false
}
```

This **does not** assert that the article title should be optional in the domain. An authored/declared schema is the correct way to enforce that fact. The compiler's semantic-ID invariant also applies independently to the schema's `required` declaration.

## C.6 Freeze, validate, evolve

Inferred schema is a **bootstrap output**, not a live policy that widens itself whenever inputs change. A later candidate `{"id":"a3","published":"maybe"}` fails under the frozen schema unless an explicitly reviewed versioned evolution changes the contract. No silent regeneration, no partial publishing, no automatic content migration.

A schema lock/evolution record SHOULD contain:

- canonical schema JSON and hash/identity;
- selected JSON Schema dialect and compilation configuration;
- Content Schema extension version, qualified semantic profiles and annotation policy;
- inference algorithm version and source-observation coverage;
- source-to-field conversion rules and JSONTransform plan identity;
- explicit compatibility/migration outcome.

The exact persisted lockfile format and stable schema digest algorithm remain a follow-up architectural choice; a plain source code placeholder for `schemaHash` is not enough.

## C.7 Prepared descriptors are not schemas-in-the-entry

Every entry/field presents semantic descriptor properties (`title`, `description`, format, semantic kind, requiredness, provenance, representation availability). The actual immutable plan and duplicate descriptions belong to a generation-shared compiled schema/descriptor table.

When branches (`oneOf`, `anyOf`, `if/then/else`, `$ref`, `$dynamicRef`) affect applicable annotations, the Content compiler must resolve the *effective* metadata for that admitted value; a static `properties/foo` lookup is not sufficient. Conflicting description semantics require explicit precedence/override or refusal, not random first-annotation-wins.

## C.8 Canonical JSON export is deliberate and limited

A Content Entry should offer a direct exact JSON export of its **canonical structural fields**. That does not by itself export everything: authored body resources, provenance, schema references, prepared `.html`/`.plain`, descriptor variants and relationship indexes require an explicit richer archive representation or an export policy.

A transformed JSON value re-entering Content Collections is **unqualified**, even when derived from a previously sealed entry. It must be subjected to target schema and semantic qualification again. Generated `JSONDocument(root:)` cannot claim original source offsets unless preserving a validated original source map under a separate source evidence format.

## C.9 Conditions to freeze this interface

Before publishing the public Content Source/Schema API, prove:

- exact CSV/native TOML/date conversion without implicit numeric rounding;
- source hints cannot overwrite authored schemas;
- generated schema is stable for identical observations and order-independent under defined ordering policy;
- mixed/absent/null/empty cases yield precisely specified contracts;
- compiled schemas and effective descriptors agree across conditional references;
- new normalized field fails against frozen schema until explicit evolution;
- JSON export/re-import strips qualification and requires validation again.
