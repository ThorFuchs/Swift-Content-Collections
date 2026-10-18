# Annex B — Decoder to source-record handoff

**Purpose:** Define the exact boundary between interpreting a source format and selecting unqualified content candidates. The Content Schema compiler remains downstream and has sole schema authority.

## B.1 Minimal representation without a competing `DataValue`

The common path should deliver **exact Swift-JSON `JSON`** plus provenance metadata, not another general-purpose JSON-like tree. Formats that contain values unrepresentable in strict JSON may temporarily use **narrow format-owned typed cells or events** until an explicit normalization decision is made.

Conceptual source record:

```swift
// PROPOSED, NOT COMPILE-TESTED; placeholders deliberately unresolved.
public struct ContentSourceRecord: Sendable {
    public let source: ContentSourceID
    public let attempt: ContentSourceAttemptID
    public let locator: ContentSourceRecordLocator
    public let structure: ContentSourceStructure
    public let body: ContentSourceBody?
    public let resourceReferences: [ContentSourceResourceReference]
    public let hintReferences: [ContentSourceHintReference]
    public let provenance: ContentSourceProvenanceReference
}

public enum ContentSourceStructure: Sendable {
    case exactJSON(JSON)
    case tableRow(ContentSourceTableRow)
    case documentFields(JSON)
    case formatNative(ContentScopedNativeFields)
}
```

`ContentScopedNativeFields` is **not** a public recursive universal variant in v0.1. It stands for a narrow, adapter-owned tagged row/token representation that cannot leak past normalization. Where portability and Swift access control permit, keep the actual type internal to the TOML/YAML/XML adapter and export only explicitly mapped JSON fields.

Record payload variants may be simplified after end-to-end API proof. The invariant is that decoded source-native distinctions persist until an intentional conversion or error, rather than being flattened prematurely.

## B.2 Two adjacent contracts: events and records

**Decoded events** are syntax or document objects with source locations (e.g. JSON root, NDJSON value, CSV header, CSV data row, Markdown metadata, Markdown body). **Source records** are selections made by the extractor. The extractor may emit zero, one or multiple records for a decoded document, but each emitted candidate retains a reconstructible source lineage.

| Format | Decoder output | Extractor rule | Source record payload |
|---|---|---|---|
| Strict JSON document | Exact JSON root + optional source map | Root, array elements or explicit pointer | Exact JSON |
| JSONL/NDJSON | One strictly parsed exact JSON value per line | Every line or selected values | Exact JSON with line/offset locator |
| CSV/TSV | Header and *textual* cells, explicit row-width policy | Named columns, row subset | Text row or normalized exact JSON strings |
| Markdown | Optional declared front matter + exact authored body | One document or declared segments | Metadata JSON + separate body |
| TOML | Typed source tokens including native local date/time | Declared object paths | Explicitly mapped JSON or narrow source-native |
| SQLite structured input | Rows with driver-reported cell types and column metadata | Row selection / declared key | Candidate row structure + metadata hints |

A direct in-memory `JSON` source can skip byte decoding and still passes through an explicit extractor/identity/provenance contract. It must not manufacture byte offsets that never existed.

## B.3 Distinctions that cannot be erased by the decoder

1. **Absent:** the source field/column is not present. In CSV this may be a short row under a selected profile; it is not an empty quoted string.
2. **Explicit null:** a native null token such as JSON `null`. CSV text `null` is not the same thing without policy.
3. **Present empty string:** `""` in a text field or CSV empty cell. Distinct from whitespace-only strings.
4. **Present empty array/object:** valid structured value, neither absent nor null.
5. **Unsupported source-native kind:** TOML nonfinite, binary blob, nonstring YAML key, etc. Must be retained in narrow type or rejected explicitly.
6. **Decoder failure:** not a value; cannot be normalized into `null` or used to fill missing fields.

No decoder should perform automatic date inference, numeric coercion, case folding, NFC normalization, default insertion, header guessing or arbitrary embedded-resource fetching.

## B.4 Exact locator and identity model

Use three separate identities:

- `ContentSourceID`: stable **logical declaration** selected by host.
- `ContentSourceAttemptID`: one **attempt**; increments or changes on retries. Distinguishes repeated reads of same logical source.
- `ContentSourceRecordLocator`: coordinates **within observed input** (e.g. line/row number and byte range, JSONPointer tokens, source file path under granted root, database primary key or cursor row index) with explicit stability and precision.

`ContentEntryID` is determined *later*, after normalized JSON and declared identity rules. A row-number locator is a diagnostic position; it is not stable identity after sorting/insertion. The mapper records lineage for transforms that split, coalesce or join multiple source records.

A strong source location can be a typed path using exact JSONKey/scalar spellings. A location derived from a parser that does not track byte positions must be marked `approximate` or `logical` rather than claiming byte-exactness.

## B.5 Hints: diagnostics and synthesis inputs, not assertions

`ContentSourceSchemaHint` may identify SQL column type/nullability, CSV header name, API schema description, GraphQL field metadata, inferred source-native date token or sample observation. Record hint provenance, sampling coverage, metadata trust class and observed-versus-declared status.

The Content Schema compiler owns:

1. Source-record normalization to exact JSON under a declared mapping/transform plan.
2. Authored, declared-generated or inferred schema selection.
3. Synthetic schema inference *from normalized admitted candidates*, not first raw source sample.
4. Schema compilation/validation, effective descriptor derivation, freezing/evolution and semantic qualification.

A late invalid source record invalidates any provisional inference result. The report may retain provisional observations as diagnostic evidence, but no content schema from that failed attempt is eligible for publication.

## B.6 Example: CSV to source records to normalized JSON

Suppose the source is:

```csv
id,title,priority,notes
00123,"Alpha, Beta",03,
00124,Gamma,04
```

With explicit header profile and a *declared* permissive short-row policy, the decoder yields text cells. For row 2, `notes` is **present empty string**; for row 3, `notes` is **absent**, not null. No string is implicitly promoted to a number.

A later normalization plan may declare:

- `id`: preserve text (`"00123"`);
- `title`: preserve Unicode text;
- `priority`: parse exact non-negative JSON integer (03 -> 3, if the selected numeric grammar admits leading zero source text);
- `notes`: preserve empty when present and omit when absent, or reject omission under an authored schema.

Normalized exact JSON candidates after that **explicit** mapping:

```json
{"id":"00123","title":"Alpha, Beta","priority":3,"notes":""}
{"id":"00124","title":"Gamma","priority":4}
```

Any schema attached after normalization governs these candidates; no CSV decoder invented requiredness, nullability, semantic formatting or an article description.

## B.7 Rich document body and linked resources

Markdown source body remains distinct from metadata fields; decoding must not render Markdown to HTML, sanitize it, or follow external media links. The extractor may attach a bounded `ContentSourceBody` reference carrying source media type, byte/character spans, encoding and file identity. A body representation is prepared later by semantic qualification with an explicit output profile.

For directory acquisitions, resources are references to authorized observed locators, not implicit additional downloads. Resolving a reference into bytes requires an explicit source capability; it must be covered by authority, budget and provenance.

## B.8 Handoff boundary and proposed events

Where a format needs streaming events, use a **closed internal event family** rather than an extensible universal AST. Candidate events might include `.documentStarted`, `.record(JSON, location)`, `.tableHeader`, `.tableRow`, `.sourceBody`, `.documentEnded` and `.schemaHint`; their actual cases vary by decoder profile and need not be a single public enum.

The extraction contract is **versioned and deterministic**: the same completed source observation, format profile, extractor specification and normalization inputs yield the same candidate records and lineage, excluding explicitly declared nondeterministic sources with weaker guarantees.

`ContentRecordExtractor.finish()` may fail for a missing required root, unknown header, wrong row width, missing expected field, duplicate selected key, unsupported extraction policy or incomplete metadata/body separation. Its completion count and lineage coverage must agree with the envelope.

## B.9 What must not cross this seam

- No `ContentEntry` or sealed-generation constructor.
- No schema-generated description or default insertion by a decoder.
- No unrestricted recursive `DataValue` model.
- No `JSONTransform` runtime in a format decoder. Structural JSON transformation belongs to the normalization stage.
- No render-time `load` tag, raw HTML trust elevation, or direct Liquid projection.
- No unbounded auto-collection of input into arrays, hidden output caches or unaudited fallbacks.
