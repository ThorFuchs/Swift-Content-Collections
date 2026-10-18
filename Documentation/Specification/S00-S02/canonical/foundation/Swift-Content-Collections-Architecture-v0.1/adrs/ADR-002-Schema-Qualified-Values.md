# ADR-002 — Mandatory Schemas, Semantic Values and Inherited Descriptors

**Date:** 2026-10-16  
**Status:** Architecture accepted in principle; public type storage and effective-annotation conflict algorithm require qualification.  
**Owners:** Swift Content Collections, dependent on Swift-JSON schema engine.  
**Supersedes:** Early design of plain JSON entry data with optional schema metadata.

## Decision

A **published Content Entry** is not merely a successfully parsed JSON object. It is a semantic content entity governed by a **compiled schema and content qualification contract**. Every field and entry exposes its governing *effective* descriptor. A user may omit an authored schema; the compiler may generate one, but no collection may be published without a named/identified compiled output schema. Content semantics such as dates, URLs, rich bodies, references, qualified representations and visibility add extra checks beyond ordinary Draft 2020-12 validation.

The public value model is content-oriented. The current exact Swift-JSON value model remains authoritative for parsing, exact decimals, key identity and schema assertions, but it is an **intermediate representation**, not the published content API itself.

## 1. Schemas must be compiled, but authors may omit them

Three paths:

| Origin | Example | Compiler responsibility |
|---|---|---|
| Authored | `articles.schema.json` | Compile supplied Draft 2020-12 and content-semantic extension; validate normalized entries |
| Declared-generation | Swift type/manifest declaring `title: text`, `publishedAt: date` | Emit deterministic JSON Schema and compile it; preserve declaration origin |
| Inferred | Host imports an array of known records without a schema | Infer a bounded, explicit candidate schema, freeze/version it, validate; never silently widen after a source drift |

**Must not claim:** inferred schema validates real-world business meaning it could not observe. If insufficient data exist (e.g., empty collection) the author must supply declarations or accept a weak-schema profile whose limitations and public claims are explicit. A production profile may require a minimum strength of constraints. A permissive schema can be compiled, but its existence is not equivalent to strong validation.

An actively used schema is a *versioned contract*. If a source changes type on refresh, fail the candidate unless a schema migration is authorized. Do not regenerate a more permissive schema automatically.

## 2. JSON Schema versus Content Schema

`ContentSchema` conceptually includes:

```text
  CompiledJSONSchema (exact normalized JSON assertions)
        +
  ContentSemanticPlan (typed dates/URLs/references/content bodies/qualifiers)
        +
  DescriptorResolutionPlan (annotations and effective variants)
        +
  SchemaIdentity + Origin + Version + Provenance
```

The Content compiler **must preserve standards semantics**: `format` may be annotation-only; `contentEncoding`, `contentMediaType` and `contentSchema` are not automatic codec or sanitizer assertions; `default` is not value insertion; `readOnly`/`writeOnly` do not confer authorization. An explicit Content Schema extension (working name `x-content`) defines extra executable qualifications. Required unknown operations fail compilation rather than being ignored.

## 3. Semantic values and presence

The conceptual `ContentValue` vocabulary includes null, text, boolean, exact number, date, URL, list, record, body, and typed reference. `ContentNumber` retains exact JSON numeric semantics until an output adapter explicitly chooses a representation; it is never silently coerced to binary Double. A body may include source-media-type plus qualified representations. Binary/resource data should normally be referenced with provenance rather than implicitly read as part of a field accessor.

For record fields:

- `field` absent: allowed only where the schema/semantic contract permits it.
- `field` present `null`: a qualified nullable value, not equivalent to absence.
- `field` present empty string/list: actual values, not error sentinels.
- operational transform/decoder/validation failure: **no ContentValue is created**; candidate cannot seal.

The public API may expose `ContentField` as a view of a semantic value plus a descriptor reference even if internally the data are backed by canonical JSON with typed overlays. A dedicated public semantic contract does not require a second JSON parser or copying every scalar into a boxed hierarchy.

## 4. Descriptor semantics

A `ContentDescriptor` is an immutable, read-only, schema-derived view. An entry/field always has one. Fields `title` and `description` are always accessible string values; an unknown description is `""` with origin metadata `absent`, not an invented explanation. The descriptor may expose type, format, nullability, requiredness, examples, default annotation, deprecation, schema identity, visibility and prepared representation inventory. Metadata values may themselves be unavailable in a profile, but the **descriptor object** exists.

`required` is meaningful relative to a parent record. A top-level entry descriptor need not mark itself required. Likewise, a field may be optional but non-null when present; or mandatory but nullable.

Data property names and descriptor fields **do not share a namespace**. In Swift, descriptor is a dedicated property/accessor on `ContentField`. In Liquid, the published metadata view is accessed through `.$descriptor`; ordinary `.descriptor` remains a content property.

## 5. Shared physical representation

Conceptual layout:

```text
Sealed generation
 ├── compiled schema store: schema identities / immutable plans
 ├── descriptor table: DescriptorID → title, description, resolved constraints ...
 ├── entry table: ContentID → record/body/references/provenance
 └── field handle: (entry ID, exact key-path, DescriptorID, value handle)
```

The `DescriptorID` is **generation scoped**, optionally an interned stable descriptor/variant fingerprint for caching. It is not a portable reference without schema and generation identity. A 100,000-entry collection shares descriptors for structurally identical fields rather than repeating descriptions. Duplicate descriptor records may be interned; incorrect merging of distinct effective metadata is forbidden. The system must account for descriptor variants in quotas.

## 6. Evaluated annotations matter

Raw JSON Schema path inspection exposes declarations, *not necessarily the effective schema*. `allOf`, `anyOf`, `oneOf`, `if/then/else`, `$ref` and `$dynamicRef` may all affect applicable branch metadata. The current Swift-JSON code exposes:

- `CompiledJSONSchema.node(at:)` → immediate declaration and initial reference targets.
- `JSONDeclaredAnnotations` → raw declared metadata, separate from evaluation.
- `JSONValidationResult.annotations` (when requested) → annotations from successfully evaluated branches, keyed by instance and schema keyword locations.

**Compiler rule:** derive published field descriptors from the successfully qualified effective schema context. Agreements can share one interned descriptor. Meaningfully different variants get separate descriptor IDs. Conflicting descriptions/policies without an explicit combination or override rule must fail qualification rather than arbitrarily taking whichever description appears first. Inferred meta-properties must record their provenance. The precise resolution algorithm is a focused design spike.

## 7. Example

```json
{
  "$schema": "https://json-schema.org/draft/2020-12/schema",
  "type": "object",
  "properties": {
    "title": {
      "type": "string",
      "title": "Article title",
      "description": "The public heading of an editorial article."
    }
  },
  "required": ["title"]
}
```

Proposed developer experience:

```swift
let article = generation.collection("articles").require("introduction")
article.descriptor.description               // entry description or ""
article.field("title")!.value                // .text("...")
article.field("title")!.descriptor.title     // "Article title"
article.field("title")!.descriptor.description
// "The public heading of an editorial article."
```

All snippets are conceptual. Neither a `ContentField` API nor `ContentSchema` extension exists as a qualified package feature today.

## 8. Falsification tests

1. A source with authored schema validates; invalid required field prevents generation seal.
2. Omitted authored schema results in a compiled generated schema with an explicit origin.
3. New source type on reload does not silently regenerate the schema.
4. Empty source does not fabricate domain meaning; weak/strong schema policy is explicit.
5. Missing, null and empty remain different.
6. Two canonically equivalent but scalar-distinct keys remain distinct.
7. Descriptor title/description access exists on each field, with sharing shown by memory/profile inspection.
8. Same field path across two conditional schema variants returns correct distinct effective descriptors.
9. Contradictory effective annotations fail or use an explicitly approved resolution policy, never accidental precedence.
10. `default`, `contentMediaType`, `readOnly` annotations alone do not mutate, sanitize or authorize anything.

## Open implementation questions

Storage of semantic values; generation-wide inference policy; effective annotation merge algorithm; descriptor ID serialization; optional targeted metadata projection; exact public type names. None of these reopen the mandatory-schema or shared-descriptor architecture decisions.
