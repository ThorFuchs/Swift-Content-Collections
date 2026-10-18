# Swift Content Collections
## Architecture Baseline v0.1 — Semantic Content Compiler and Host-Bound Presentation

**Date:** 16 October 2026  
**Status:** CONSOLIDATED DESIGN DRAFT; architectural direction agreed in the design conversation; detailed APIs, resource limits, and qualifying implementation not yet approved or built.  
**Audience:** Swift-JSON, Swift Content Collections, Swift-Liquid, Swift-Liquid-Vapor, CLI and future output-adapter maintainers.  
**Normative vocabulary:** **MUST**, **MUST NOT**, **SHOULD**, **MAY** indicate proposed architectural requirements for ratification, not claims about current released source.  
**Source of truth:** This document and its accompanying decision register supersede inconsistent earlier sketches on the points identified below.

> **Thesis:** Swift Content Collections is a portable, schema-qualified **content compiler**. It acquires authorized source material through host-controlled adapters, executes exact and bounded transformations, establishes meaningful content identities and types, validates effective schemas and semantic invariants, and publishes immutable sealed generations. Separate hosts bind finite, authorized environments for Swift-Liquid or other output consumers. Swift-Liquid never becomes a content loader or a JSON query language.

> **Two key axioms:** **The content compiler prepares meaning; the host binds the environment; Liquid expresses presentation.** **Only qualified, sealed content crosses into presentation.**

---

## A. Decisions at a glance

| ID | Architecture decision | State |
|---|---|---|
| CC-001 | The public product is **Swift Content Collections**, not Swift JSON Collections | Agreed |
| CC-002 | Content is a **compiled semantic product**, not a thin wrapper around JSON | Agreed |
| CC-003 | **Exact Swift-JSON** is the computational carrier, canonical parse/transform substrate and Draft 2020-12 validator | Agreed |
| CC-004 | Content values have **dedicated content semantics**, distinct from raw JSON syntax; physical storage is not prescribed | Agreed direction |
| CC-005 | **Every collection has a compiled schema**; authored schema is optional, silent schema drift is forbidden | Agreed direction |
| CC-006 | Entries and fields expose **schema-derived descriptors**, backed by shared immutable metadata | Agreed direction |
| CC-007 | Source acquisition, normalization, joins, reference resolution, transformations and representation generation occur **before** rendering | Agreed |
| CC-008 | Only a **complete, sealed generation** is consumer-visible; failed refresh preserves the previous generation | Agreed |
| CC-009 | **Host-bound environment**, with `site`, `page`, optional `content`; Liquid cannot load collections | ADR-001 accepted |
| CC-010 | Content representations (`plain`, `htmlText`, `html`, etc.) are **explicit, prequalified and output-context scoped** | Agreed direction |
| SL-001 | Swift-Liquid has **closed System Values & Views**, conceptually `ValueView` and `ObjectView`; no arbitrary public Drop callbacks | Agreed direction |
| SL-002 | Swift-Liquid introduces **dot-dollar system access** (`field.$descriptor`, `field.$html`) without changing ordinary dot/bracket resolution | Agreed direction |
| SL-003 | System-property names/behavior are owned by Swift-Liquid; Content Collections maps into this contract | Agreed |
| CC-011 | Liquid, Vapor, static publishers and CLI are **optional consumers**, never dependencies of the portable core | Agreed |
| CC-012 | The five-peer SSG reference group is **Astro, Hugo, Jekyll, MkDocs, Zensical**; these are precedents, not compatibility targets | Agreed |

**Previously explored direction superseded:** The early idea that `ContentCollectionsLiquid` must expose each semantic field as an object requiring `field.value` is replaced by the dual-facet System Value design. The early expectation of *zero* Swift-Liquid changes is superseded by a **closed runtime-value addition plus narrowly scoped lexer/parser extension**, with a strict Shopify-core compatibility guarantee for existing valid expressions. The old plain-dot system property names (`.descriptor`, `.html`, `.value`) are superseded by `.$descriptor`, `.$html`, `.$value`.

---

## B. Scope, non-goals and product identity

### B.1 Product purpose

Content Collections MUST be useful even when **no HTML** is produced and **no Liquid** is involved. Examples: validated documentation corpora, knowledge bases, product records, publication catalogs, RSS inputs, datasets destined for JSON/CSV, PDF/EPUB manuscripts, search indexes and Swift/Vapor application data. A collection entry does not intrinsically correspond to a route, file, page or template.

A Content Collection is a **named, schema-governed set of entries** with stable identities, semantic values, declared relationships, deterministic ordering and source provenance. A **derived collection view** is a named, immutable projection/selection of entries; it does not own or duplicate the entries by default. A **sealed generation** is the indivisible published result of successful compilation/qualification across all participating collections and their required derivations.

### B.2 Explicit non-goals

- Not a Jekyll, Astro, Hugo, MkDocs or Zensical compatibility clone; familiar `site`, `page`, `content`, layouts and collection terminology are optional authoring conventions.
- Not a new JSON parser, query evaluator, JSONPath language, schema engine or general-purpose database/ORM.
- Not a CMS, user-authentication system, Vapor request router or unrestricted plugin execution system.
- Not a promise that every output adapter, filesystem/network source, CLI operation or Swift runtime is available on every platform.
- Not a generic public interface for arbitrary user-defined Liquid Drops or invocation-time property callbacks.
- Not automatic HTML safety for arbitrary placement, nor a replacement for contextual output encoding.
- Not automatic inference of factual/editorial meaning from data alone.

### B.3 Five-peer architectural reference set

**Astro:** entries/loaders, schemas/references, build-time versus live data. **Hugo:** content trees, taxonomies, page resources and independent output formats, with a cautionary example of acquisition inside templates. **Jekyll:** read → generate → render → write phases and Liquid `site`/`page` ergonomics. **MkDocs:** staged file/navigation/Markdown processing and late `page_context` binding. **Zensical:** revision-aware source facts and derived relation graphs. The legacy `Structural.zip` and `Pipeline.zip` archives inform operation inventories and plan designs, not directly importable code. See `SOURCE-BASIS.md`.

---

## C. Architectural decomposition

```text
Host permissions, configuration, exact manifest (CLI) or native Swift configuration
               |
      [C0 Acquire authorized sources]       <-- file / inline / HTTPS / database providers
               |
      [C1 Decode + admit exact data]         <-- Swift-JSON; JSON/JSONL, adapters for more
               |
      [C2 Normalize + transform]            <-- versioned checked plans; exact values
               |
      [C3 Compile/identify output schema]   <-- authored, generated, or frozen inference
               |
      [C4 Validate + assemble entries]      <-- JSON Schema + content-semantic checks
               |
      [C5 Derive + qualify]                 <-- references, views, bodies, representations
               |
      [C6 Seal qualified generation]        <-- all-or-nothing publication
               |
               +-----------------+-------------------------+
               |                 |                         |
      [Host binds Liquid]   [Structured exporter]   [Other domain consumer]
               |                 |                         |
      Prepared finite         JSON/CSV/etc.           search, PDF, EPUB...
      System Environment
               |
      Swift-Liquid: ValueView for output / ObjectView for dot-dollar access
               |
      Swift-Liquid-Vapor / CLI publisher / static site host
```

**Key boundaries:**

1. **Acquisition boundary:** providers obtain source material; pure transformations and schemas MUST NOT perform ambient file/network/database I/O.
2. **Qualification boundary:** candidate content and diagnostic failure states MUST NOT be exposed as sealed content.
3. **Presentation boundary:** the host captures exactly one sealed generation and prepares one explicit finite environment; no invocation-time content loading.
4. **Language boundary:** `Swift-Liquid` owns grammar and System Values & Views; `ContentCollectionsLiquid` maps prepared semantic values to that contract but cannot define new system operators.
5. **Publication boundary:** output adapters own encoding, final context safety, route/path collisions and atomic artifact publication; they cannot silently modify the canonical sealed content.

### C.1 Source provider / format decoder separation

`ContentSourceProvider` conceptually obtains **authorized bounded bytes or typed source records** and provenance. `ContentFormatDecoder` parses them to an exact admitted representation. A JSON file, JSON over HTTPS, and JSON stored in a database MUST NOT require three independent JSON engines. Conversely, supplying pre-admitted JSON directly from Swift MUST NOT require any filesystem or HTTP capability.

Candidate providers: inline/host-supplied exact JSON; explicitly scoped local JSON and JSONL; CSV with schema-defined parsing; optionally Markdown plus front matter; eventually YAML/XML/SQLite/SQL/Fluent/HTTP. Capability and platform qualification are per adapter, not inferred from the core library. Remote sources require authentication and SSRF/redirect/size/time restrictions; credentials never enter the render environment.

### C.2 Transform/compiler layer

The Content compiler owns the **semantic plan**: source mappings, named collections, identity extraction, field renaming/selection, missing/null-aware defaults, exact joins, typed conversions, declared computed fields, filtering, deterministic ordering, grouping, references, indexes and prepared views. Swift-JSON owns exact parsing/value equality, JSON Schema, JSON Patch and available navigation operations. A richer Swift-JSON filter runtime currently used by the CLI requires an independently reviewed **public library API** before a separate Collections package can import it. Do not duplicate this evaluator.

The legacy operation catalogue comprises sequences, objects, trees, combinators and accumulations. It is an **inventory**, not a promise to ship 62 qualified transformations. Reject the legacy use of magic missing/error strings, collapsed null-vs-absence, lossy `Double` joins, suppressed selector errors, unsafe mutable ASTs and synchronous wait-on-async bridges.

### C.3 Consumer adapters

- `ContentCollectionsLiquid` (working name): maps canonical/derived Content Values, descriptors and qualified representations to **existing system names defined by Swift-Liquid**, with explicit limits and exposure policy. Must not compile schemas, fetch sources or join data during rendering.
- `Swift-Liquid-Vapor`: continues to manage Vapor 5 rendering/delivery. Existing public `LiquidObject` flows stay valid. Adding a new System Environment overload is a separate Swift-Liquid/Vapor integration decision, not a reason to make Vapor depend on Content Collections.
- `swift-content` (working name): separate CLI orchestrator; interprets a strict versioned manifest, prepares/seals generations, binds an output profile, renders or exports; **not** a new loader tag inside the existing `liquid` CLI.
- Other exporters: consume qualified content, not a Liquid-rendered HTML surrogate.

---

## D. Core semantic entities and stable identity

### D.1 Object vocabulary

| Concept | Logical identity | Essential contract |
|---|---|---|
| `ContentCollectionDefinition` | Stable collection name and definition version | Governing schema, entry ID policy, source mappings, views and semantic constraints |
| `ContentEntry` | `(collectionID, entryID)` | Qualified fields, body/resources as applicable, relations, provenance and effective descriptor |
| `ContentValue` | Value within one sealed generation | Content-semantic value; may have multiple prepared representations; **not** a raw JSON parser result |
| `ContentField` | `(entryID, exact field path)` | Presence and semantic value with an effective descriptor handle |
| `ContentDescriptor` | Shared descriptor reference | Type/meaning/constraints/format/annotation origins; immutable per generation |
| `ContentRepresentation` | `(qualified field, representation key, policy/version)` | Prepared, validated target-format output, or explicitly unavailable optional representation |
| `ContentReference` | Typed target collection+entry identity | Required references resolved and qualified before seal; optional links explicit |
| `ContentView` | Stable view name + definition ID | Ordered/filtered/derived set of entry identities; no new owning entity by default |
| `ContentGeneration` | Provenance-bearing generation identity | Immutable published graph with validated indexes/descriptors/relationships |
| `ContentBody` | Entry-local body identity | Format-aware source, derivatives and provenance; optional, not mandatory for data entries |
| `ContentResourceReference` | Resource identity and revision | Metadata/reference to associated binary or other resource; not an implicit file read |

**Identity:** IDs are logical and independent of source filename, URL, or publish path. Canonically equivalent but Unicode-scalar-distinct spellings MUST NOT silently alias. Names usable through Liquid dot notation may additionally require explicitly assigned presentation aliases; aliases are collision-checked. Source order and content view order are separately specified.

### D.2 Value model (semantic contract, physical representation open)

```swift
// Illustrative semantic surface — not implemented, not API-locked.
public indirect enum ContentValue: Sendable {
    case null
    case text(String)
    case boolean(Bool)
    case number(ContentNumber)    // exact JSON-number semantics, not implicit Double
    case date(ContentDate)        // admitted/normalized date semantics
    case url(ContentURL)          // admitted URL semantics
    case list([ContentValue])
    case record(ContentRecord)
    case body(ContentBody)
    case reference(ContentReference)
}
```

Every exposed node is associated with its schema-derived semantic descriptor. This can be realized through `ContentField`/value handles pointing into a shared table, rather than attaching metadata to every enum payload. Do not introduce a second independent JSON parser, number comparison engine, or mutable tree implementation merely because the semantic facade has an enum.

**Canonical value versus representation:** `ContentValue.text("A & B")` remains the canonical text. HTML-text escaping, Markdown interpretation, rendered/sanitized HTML, Base64 decoding and other output representations are **separate declared products**; they do not silently replace the canonical source value. The Content model is not HTML-centric.

**Missing and null:** absent optional field ≠ present `.null` ≠ empty `""` ≠ empty `[]` ≠ failed conversion. Errors are out-of-band and cannot be encoded as magic content sentinels. Required fields without acceptable values prevent sealing. Nullability and requiredness are independent constraints. A `default` schema annotation alone never inserts a value; an explicit normalization step can.

### D.3 Owning collections and derived views

An entry MUST have a defined owning collection. Prepared `recent_articles`, `published`, `research`, `by_year` and `featured` views are **bounded, ordered, inspectable derivations** that retain entry references and derivation provenance rather than duplicating an independent mutable copy of each record. Relationships may be expanded into presentation views to an explicitly bounded depth, but a recursive association must not cause infinite expansion or unmetered size amplification.

### D.4 Correctness means qualified, not omniscient

"Every Content Collection is correct" means a **published** collection has passed **all declared** output-schema assertions, content-semantic rules, required references, approved representation derivations, identity/collision checks and resource limits. It does **not** assert editorial truth, universal safety of string interpolation, or that a weak automatically inferred schema carries the business semantics of an authored schema.

---

## E. Mandatory schemas and shared descriptors

### E.1 Every collection has a compiled schema

Every collection definition MUST yield a specific immutable `CompiledJSONSchema` for the **normalized JSON-representable validation plane**. In addition, the Content compiler applies semantic constraints not expressible by standard JSON Schema (typed dates, output representations, trust policy, reference integrity, etc.). `ContentSchema` is therefore a compound contract: compiled standard assertions **plus** compiled content semantics.

Three schema origins are recognized:

1. **Authored:** JSON Schema explicitly provided, with qualified references and optional Content Schema extension.
2. **Generated from declarations:** compiler derives JSON Schema from explicit Swift/manifest field definitions; generation is stable/versioned.
3. **Inferred from admitted data:** compiler proposes the observable shape, then **freezes it as a versioned contract** rather than silently widening on the next refresh. Inference does not fabricate field purpose, validity of a date, permission to publish, or expert prose descriptions.

An empty/ambiguous source that lacks enough information to infer meaningful shape MUST either supply explicit declarations or use a documented **weak-schema policy**. Existence of a trivially permissive compiled schema is not itself proof of a meaningful domain guarantee. Production profiles MAY enforce a minimum schema strength; schema changes require explicit migration/requalification, not automatic drift.

**Schema validation occurs after value-changing normalization** and again where later semantic derivations alter schema-governed fields. Operational validation failures and resource exhaustion throw, they are not `isValid=false` and cannot be converted to a published warning. Required invalidity blocks seal.

### E.2 Descriptor is an ergonomic semantic surface

All accessible entries and fields MUST expose an effective `ContentDescriptor` even if the authored schema supplies no description. Fields such as `title` and `description` have deterministic non-optional **string** accessors; an unknown description is `""` with an explicit `descriptionOrigin: absent`, not fabricated editorial content. Metadata is not mixed into ordinary user data: a field literally called `description` and its descriptor description are independent.

A proposed descriptor vocabulary:

| Property | Contract |
|---|---|
| `title: String` | Human-facing field/entry label; fallback policy and origin recorded |
| `description: String` | Semantic description, always accessible, may be empty |
| `type` / `semanticKind` | Qualified content type and meaning |
| `format` / `encoding` / `mediaType` | Declarations with explicit assertion/qualification status |
| `required`, `nullable` | Parent-membership and admitted-value constraints, independently derived |
| `deprecated`, `readOnly`, `writeOnly` | Preserved annotations, not automatic security/authorization rules |
| `default`, `examples` | Bounded optional annotations, never implicit data mutation |
| `schemaIdentity`, `schemaOrigin`, `effectiveVariant` | Read-only schema/branch identity and provenance |
| `representations` | Declared, qualified availability and policy information |
| `visibility` | Separate Content publication policy, not inferred from JSON Schema `readOnly`/`writeOnly` |

### E.3 Shared descriptor storage

Repeated fields across 100,000 entries MUST NOT require copying a verbose schema description 100,000 times. A sealed generation owns an **immutable compiled schema snapshot** and an **interned descriptor table**. Entries/field handles retain lightweight generation-scoped `DescriptorID`s. Public metadata access resolves through the snapshot without user-visible manual schema traversal.

A descriptor handle has **generation-local** validity; serialization and cross-generation references require an explicit stable schema identity, not process `Hasher` values or raw array indices. Cross-generation descriptor equality/compatibility is an independently defined operation.

### E.4 Effective schema is not always a static property path

`$ref`, `$dynamicRef`, `allOf`, `oneOf`, `anyOf`, `if/then/else` and evaluation-scoped annotations can yield instance-dependent applicable declarations. The current Swift-JSON compiler exposes *raw declared annotations* and *actual evaluation annotations* separately. The Content compiler MUST NOT assume `schema.node("/properties/title").description` always yields a unique effective descriptor.

**Proposed resolution policy:** inspect qualified evaluation annotations and branch identities for each admitted value; when multiple effective declarations agree, intern one descriptor. When they legitimately differ, intern a branch-qualified variant descriptor. When their public meaning conflicts without an explicit disambiguation rule, refuse to seal that field or require an explicit Content Schema override. Dynamic reference targets are not guessed by static inspection. This policy needs a focused qualification prototype before public API freeze.

### E.5 Schema extension for content semantics

Draft 2020-12 `type`, `format`, `contentEncoding`, `contentMediaType` and `contentSchema` keep **their standard semantics**. `format` is an annotation unless the selected assertion vocabulary/policy enforces it; `contentEncoding`/`contentMediaType` do not on their own verify Base64, parse the payload, or sanitize HTML.

A namespaced extension (working spelling `x-content`, exact vocabulary and discovery/versioning TBD) declares content-semantic qualification steps and named representations. Its unknown *required* operators or undeclared trusted output policies MUST fail Content Schema compilation. The extension is interpreted by Content Collections, not silently reinterpreted as ordinary Draft 2020-12 assertions.

---

## F. Prepared representations and output-context safety

### F.1 Representation is a qualified output product

A field may offer one or more named representations. Each is the product of a declared, finite transformation performed **during preparation**, with a recorded source value, target interpretation, qualifier and policy version. Reading one is a pure lookup, not a request to execute a converter. A representation may be required or explicitly optional; missing required output blocks seal.

Initial vocabulary to test:

| Key | Meaning | Output caveat |
|---|---|---|
| `plain` | Plain unescaped human-readable Unicode text | HTML authors still need `| escape` |
| `htmlText` | HTML-entity-encoded **text-node** content | Not HTML attribute, JS, CSS or URL safe |
| `html` | Qualified HTML **element-content fragment** | Only under explicit sanitizer/trusted-converter policy, not universally safe |
| `markdown` | Approved Markdown representation/source | Not necessarily HTML-safe |
| Future `json`, `latex`, `rss` ... | Context-specific prepared representations | Qualified under separate adapters/policies |

The above strings are **not** new fundamental Liquid Unicode string types. They are different named, qualified representations of a Content Value. Content descriptors record which representations exist and how they were produced. `htmlText` and `html` MUST NOT be synonyms for `raw` or `escaped`; their target contexts and trust proofs differ.

### F.2 Embedded encoding example

A source string marked `contentEncoding: base64` may remain a JSON string, but the Content compiler must execute an additional strict codec check if its Content Schema contract requires Base64 validity. Decoded byte-size, input-size and CPU budgets apply; if `contentMediaType` declares `image/png`, validating Base64 alone does **not** establish a valid PNG. No source-level annotation is automatically a sanitizer, trust grant, or network-fetch authority.

### F.3 Rich-body preparation

An article's Markdown source can be preserved while preparation derives excerpts, headings, plain text, read time, resolved links and a sanitized HTML-fragment representation. These derivatives MUST retain source and converter/qualifier provenance. The compiler may prepare profile-specific derivatives in a separate **presentation preparation** stage, but they MUST be complete and qualified before the Liquid render invocation. The core representation of content never assumes a universal HTML page.

### F.4 Escaping and trusted HTML

Escaping is contextual. In an HTML template:

```liquid
{{ article.title | escape }}
{{ article.title.$htmlText }}
{{ article.body.$html }}
```

First expression escapes canonical text at render time; second inserts **already HTML-text encoded** Unicode; third inserts a **prequalified element-content HTML fragment**. The second must not be escaped again (double escaping). The third MUST NOT be assumed valid inside an HTML attribute, JavaScript string or CSS. Swift-Liquid's existing default output does not autoescape, and the existence of a `.$html` label alone is not a full-context safety proof. A trusted-template policy and/or later static output-context checker is separate. The strict host profile MUST NOT grant arbitrary user strings `html` status by mere declaration.

### F.5 Representation failures

Invalid source, unavailable converter, sanitizer rejection, exceeded quotas and missing required representation are **typed preparation failures**. Optional not-requested representations remain explicitly unavailable, never silently `""`. In an opt-in strict System Value profile, accessing a declared-but-unavailable representation is a typed error; existing ordinary Liquid missing-field behavior does not change.

---

## G. Processing stages, ordering and transaction boundaries

These are semantic stages, not an obligation to execute each as one pass. A compiler may fuse pure operations if it preserves dependency order, qualification and evidence.

| Stage | Owner | Inputs → outputs | Failure behavior |
|---|---|---|---|
| P0 Configure/authorize | Host/CLI | Versioned manifest/Swift config; explicit capability grants | Invalid config prevents acquisition |
| P1 Acquire | Provider | Bounded source bytes/typed records + provenance | No candidate publication |
| P2 Decode/admit | Decoder/Swift-JSON | Exact parsed/admitted source values | Reject malformed/over-quota input |
| P3 Normalize/transform | Compiled content plan | Canonical candidate fields and source-derived values | Typed failure, no error sentinels |
| P4 Compile/resolve schema | Content + JSONSchema | Authored/generated/frozen schema plans, descriptor candidates | Invalid/unsupported schema fails |
| P5 Validate/assemble | Content compiler | Schema-conforming entries, IDs, optional body/resources | All required invalidity fails |
| P6 Derive/qualify | Content compiler | Relationships, deterministic views, metadata variants, approved representations | Required unresolved/invalid blocks seal |
| P7 Seal/activate | Generation publisher | Immutable complete graph + integrity/provenance information | Atomic activation or retain prior |
| P8 Bind environment | Host/projector | One generation + exposure + page/request selection → finite System Environment | No hidden acquisition or unbounded query |
| P9 Render | Swift-Liquid | Preparsed template + prepared environment → text | No content mutation or source loading |
| P10 Publish | Vapor/CLI/output adapter | Completed target artifacts | Atomic output policy; collision checks |

**Transform order:** explicit source transformations precede admission against the **normalized output schema**. Each value-changing subsequent derivation is separately checked. Schema `default` is not an operation. Metadata precedence (collection defaults, record attributes, host overrides, computed values) must be declared and provenance-backed; implicit merge rules are forbidden. Source acquisition is outside Liquid regardless of host.

### G.1 Sealed-generation publication

The compiler constructs **Candidate G(n+1)** without mutating **Sealed G(n)**. All required source, schema, semantic, reference, representation, index and compatibility checks must succeed before publishing a new immutable generation. Activation uses one atomic logical pointer/snapshot swap. Overlapping requests retain G(n) as long as needed; a request never mixes G(n) values with G(n+1) references.

If prepared templates or representation qualifiers have generation-sensitive dependencies, the host activates a **compatible bundle** of generation + prepared representations + template set atomically. The invariant is not merely “JSON didn't change mid-render”; it covers the whole render's semantic environment. A failed G(n+1) retains the last known-good G(n), with diagnostics outside the content graph. No partial pages or side-effectful output escape a failed qualification step.

### G.2 Immutable snapshot does not imply live database snapshot

A dynamic/per-request source may eventually build a host-controlled request-local generation; that is a distinct feature with authentication, caching, consistency and lifetime policies. A sealed in-memory content generation cannot automatically guarantee source-database transaction consistency across unrelated providers. Such source guarantees must be explicit. **Dynamic collections are deferred**, but when introduced they still must finish acquisition before the corresponding Liquid invocation.

---

## H. Swift-Liquid System Values & Views (closed built-in feature)

### H.1 Rationale and peer precedent

LiquidJS supports Drops whose `valueOf()` determines ordinary scalar behavior while properties remain separately navigable; liquid-rust distinguishes `ValueView` and `ObjectView` in its model. We adopt **the conceptual two-facet model**, but not arbitrary public user-implemented Drops, callbacks, reflection or network-capable property resolution. This is a general Swift-Liquid feature, not limited to Content Collections.

The current released Swift-Liquid `LiquidValue` is a closed enum of null, bool, integer, finite Double, string, array and object; it converts `LiquidObject` to an invocation-local `RuntimeObject`. The new model MUST preserve ordinary values' behavior and must be explicitly admitted from trusted host code. Construction does not automatically establish content-schema guarantees; `ContentCollectionsLiquid` supplies those after sealing.

### H.2 Two independent facets

**`ValueView`** is the primary admitted Liquid value used for direct output, truthiness, comparisons, arithmetic, filters, iteration and ordinary serialization. **`ObjectView`** is the system-owned, read-only property facet used when the parsed expression has a system-property access segment. A value may have both facets; this does not turn a string into an ordinary dictionary. System views contain no arbitrary host property callbacks. Their representation and descriptor lookup are precomputed, shared/immutable and finite.

### H.3 Dollar-prefixed dot notation

Proposed grammar, activated only in the extension-enabled language profile:

```text
ordinary-access ::= "." Identifier
system-access   ::= "." "$" SystemIdentifier
literal-access  ::= "[" LiquidExpression "]"
```

Examples:

```liquid
{{ article.title }}
{{ article.title.$value }}
{{ article.title.$descriptor.description }}
{{ article.title.$descriptor.type }}
{{ article.title.$plain }}
{{ article.title.$htmlText }}
{{ article.body.$html }}
{{ article["$descriptor"] }}
```

`article.title` uses the **primary ValueView**. A parsed `.$name` segment navigates only the closed **system namespace**. `article["$descriptor"]` remains an **ordinary literal-key lookup**; `article.descriptor` is an ordinary property and never reserved by the system. `$` is not made a legal start for arbitrary roots, filter names, assign targets or custom Drop names. The parser MUST preserve the system-segment kind; lowering it to an ordinary string lookup loses the collision guarantee.

In the standard Shopify-core profile, the new syntax remains **rejected**; other valid Shopify syntax and behavior are unchanged. In Swift-Liquid's explicit extended profile, the lexer recognizes `$` only after `.` in the correct expression context, and only built-in declared system property names are accepted. This is a narrow syntax extension, but full runtime qualification is **not** a tiny lexer-only change.

### H.4 Closed system namespace, provisional v1 vocabulary

| System property | Contract |
|---|---|
| `.$value` | Explicit undecorated primary Liquid value; rare disambiguation tool |
| `.$descriptor` | Read-only system descriptor with fields such as `title`, `description`, `type`, `format`, `required`, `nullable`, `deprecated` |
| `.$plain` | Prequalified plain-text representation, where available |
| `.$htmlText` | Prequalified HTML text-node encoding, where available |
| `.$html` | Prequalified HTML element-content fragment, where available |
| `.$markdown` | Prepared Markdown representation, when declared |

The exact vocabulary spelling/casing is **provisional** pending API review, but the **closed ownership and `$` namespace principle is an agreed architecture decision**. Availability and field semantics are established by Swift-Liquid; a host may supply values only through validated, typed constructors. Arbitrary unknown names or dynamic resolvers are not publicly registrable.

Ordinary intrinsic Liquid access (`size`, `first`, `last`) remains unchanged. On system values, `.$descriptor` is distinct from ordinary `.descriptor`; `.$value` can explicitly access an underlying object member named `descriptor` via `.$value.descriptor` if needed. Bracket property lookup continues to use literal user keys, not implicit system access.

### H.5 Primary behavior dispatch

| Liquid operation | System Value semantics |
|---|---|
| `{{ field }}` | Render primary value, preserving ordinary output rules |
| `{% if field %}` / `default` | Interpret primary's standard truthiness/blank semantics |
| `field == other`, `contains`, ordering | Apply compatible primary semantics and existing Liquid coercion rules |
| `field | escape`, `upcase`, `json`, arithmetic | Operate on primary; no descriptor leakage into output |
| `{% assign f = field %}` | Pass through **the same qualified System Value** |
| `{% assign f = field | upcase %}` | New ordinary string; old descriptor MUST NOT be falsely retained |
| `field.$descriptor.description` | Read-only descriptor-backed text |
| `field.$html` | Precomputed representation lookup, never renderer-time conversion |
| `field.size`, `field.first`, `field.last` | Existing intrinsic primary behavior |
| `for item in field` | Iterate primary collection when iterable |
| `render` with an explicit binding | Preserve System Value in isolated partial scope |
| `where`, `map`, `sort`, `uniq` | Use primary values for comparison; selecting/reordering existing values MAY preserve their identity, **newly computed values** lose unproven decoration |

`ContentCollectionsLiquid` must not expose full source documents or internals through `.$descriptor`; its metadata projection uses explicit visibility allowlists and finite limits. Missing/unknown system representation access can be strict in the extended profile without changing ordinary missing-member Liquid semantics.

**Resource qualification:** system values participate in cumulative context admission, recursion/loop budgets, property-resolution work, retained representation bytes and descriptor handle admission. Shared metadata storage does not authorize unmetered access or output. Closed system property reads MUST NOT perform I/O, asynchronous callbacks, schema compilation or transformations. Existing custom `LiquidFilter` callbacks remain general-purpose trusted host functionality; the strict Content Collections hosting profile installs no effectful callbacks.

### H.6 Public API evolution remains open

Current `LiquidValue` is publicly switchable and the engine has existing `render(..., context: LiquidObject)` overloads. Adding an enum case may break exhaustive client switches. The architecture **does not yet prescribe** whether implementation uses an added enum case, an additional typed `LiquidSystemEnvironment`, or another nonbreaking internal representation. A source-compatible context path is preferred. Whichever path is chosen MUST prove that nested arrays/objects, assignment, loops, filters, partials, and render metrics preserve semantics. It must not create an open arbitrary-Drop API.

---

## I. Host environments: Vapor, CLI and other consumers

### I.1 Host-binding contract

**The host creates the content environment; Liquid consumes it.** Hosts select one sealed generation, an exposure profile, requested page/entry and finite derived views, then prepare an immutable System Environment. `site`, `page`, `content` are **conventions**, not new Liquid keywords. Nothing is injected from Vapor requests, process environment, secret configuration or all collections by default.

- `site`: bounded permitted public collections and site-level prepared metadata; `site.collections.articles` represents a named **prepared view**, not a lazy database.
- `page`: current selected entry, approved resolved relationships, bounded page-local views.
- `content`: optional approved prepared body/representation, with no automatic HTML trust.
- Additional host values: explicit, authorized and documented.

The Liquid invocation may create/shadow its own local variables through standard language constructs; it cannot modify the sealed generation. `{% render %}` uses isolated partial scope; any `site`/`page` dependencies of a partial are explicitly passed. Template parsing/inspection is data-independent and can run before content loading; environment binding occurs at render time.

### I.2 Vapor host example — illustrative API

```swift
// Pseudocode, not a buildable source contract.
let snapshot = try await contentCompiler.prepare(
    definitions: [articles, authors], sources: admittedSources
).seal()

let publisher = ContentGenerationPublisher(initial: snapshot)

app.get("articles", ":id") { request async throws -> View in
    let generation = publisher.capture() // exactly one generation
    let article = try generation.requireEntry("articles", id: request.parameters.get("id"))
    let environment = try liquidProjector.bind(
        generation: generation,
        page: article,
        profile: .publicSite
    )
    return try await renderer.renderLiquid("articles/detail", environment: environment)
}
```

`ContentGenerationPublisher`, `bind`, `seal()` and the System Environment-aware Vapor overload are **proposed**, not existing APIs. The existing sibling adapter's `renderLiquid(_:context: LiquidObject)` remains the compatibility anchor. Avoid modifying its separate pre-release workstream before the adapter contract is independently qualified.

### I.3 CLI host example — illustrative manifest

```yaml
version: 1
sources:
  authors: { provider: directory, path: ./content/authors, format: json }
  articles: { provider: directory, path: ./content/articles, format: json }
collections:
  authors:
    source: authors
    identity: /id
    schema: ./schemas/author.schema.json
  articles:
    source: articles
    identity: /id
    schema: ./schemas/article.schema.json
    references:
      author: { from: /author_id, to: authors, required: true }
presentation:
  public:
    expose: [articles, authors]
    maximumEntries: 100
    onCapacity: fail
    strictSystemValues: true
```

The **normative initial manifest** should be strict exact JSON. YAML is an **optional host configuration format**, with duplicate-key rejection, explicit tag/alias and numeric policies. The manifest never enters Liquid source. Its paths/URLs are interpreted under explicitly granted capabilities; inline JSON can be an authorized source, but cannot be created by Liquid tags. A two-stage CLI may later produce and reuse a verifiable `contentpack`; its binary format is not an architectural prerequisite.

### I.4 Static and other publication

HTML, JSON, RSS, CSV, PDF and EPUB adapters consume prepared content/representations independently. A publication adapter MUST independently qualify routes, output-path collisions, output-context encoding and atomic writes. The internal `ContentGeneration` is never defined as "already rendered HTML" and does not acquire new mutable state from a publisher.

---

## J. Portability and dependency boundaries

**Portable core:** Swift 6.4 / Swift language mode 6, with independently qualified Linux and WASI targets and appropriate Apple deployment targets. The underlying Swift-JSON core already has Linux/WASI qualification in designated lanes, but that does not automatically qualify new Content Collections adapters, Swift-Liquid, or Vapor on the same target. Qualify each target separately.

Recommended packaging **by ownership**, not final repo topology:

| Component/product | May depend on | MUST NOT depend on |
|---|---|---|
| `ContentCollectionsCore` | Swift-JSON core/schema/qualified navigation | Vapor, Liquid, ambient Foundation I/O provider |
| `ContentCollectionsCompiler` | Core + explicit reusable exact operations | HTTP server, template renderer |
| Optional file/HTTP/SQL/YAML providers | Core + platform-specific host APIs | Swift-Liquid syntax/evaluation |
| `ContentCollectionsLiquid` | Content Collections + Swift-Liquid public system contract | Vapor request, parser internals, runtime fetcher |
| `swift-content` | Content compiler + CLI host adapters + exporters | New Liquid tags, hidden source authority |
| Swift-Liquid System Values & Views | Swift-Liquid current engine/types only | Swift-JSON, Content Collections, Vapor |
| Swift-Liquid-Vapor | Swift-Liquid + Vapor 5 | Mandatory Content Collections dependency |

SwiftPM package/target placement of optional providers/adapters is an open packaging choice; avoiding a **mandatory** Vapor/Liquid dependency for users of portable core is mandatory. Note that SwiftPM resolves declared dependencies even when a product is optional in a manifest; a separate adapter package might be preferable for truly optional dependency resolution.

---

## K. Resource budgets, security, provenance and reproducibility

### K.1 Admission and finite work

Resource limits MUST exist across source bytes, decoded JSON depth/nodes and exact-number sizes, pipeline plan/source, transformation work, intermediate cardinality amplification, derived-view sizes, reference edges, schema compilation/evaluation, descriptor variant count, stored representations, environment projection and Liquid invocation. Caller callback work is outside native logical budgets unless separately governed; do not misrepresent logical quotas as RSS or wall-time guarantees. Checked integer arithmetic and early growth estimation are expected.

### K.2 Security and trust model

Untrusted sources cannot register code, acquire host authority or inject schema-defined unqualified "trusted HTML". Capabilities for file roots, URLs, credentials, database queries and template bundles are host supplied. Unapproved source fields remain private by default; emitted descriptors may contain sensitive metadata and therefore require a projection allowlist. No implicit request/body/header/cookie environment exposure. Projection is bounded; `for limit: 10` does not make a huge eager `site.collections` safe to admit. A compiler or renderer failure MUST NOT leak raw secrets in diagnostic messages returned over HTTP.

### K.3 Evidence and reproducibility

Each sealed generation SHOULD retain source identities and content digests, normalized source admission policies, compiled schema/Content Schema identities, transformation-plan versions, date/time/locale/seed policies, representation converter/qualifier versions and a stable generation identity. Do not use Swift randomized `Hasher` values as stable content digests. Provenance is inspectable privately, not automatically displayed in templates. Deterministic outputs require deterministic ordering, resource resolution and stable codec policies.

### K.4 Failure taxonomy

Distinguish: configuration/schema compilation failure; source acquisition failure; decode/admission failure; transformation failure; schema-invalid completed verdict; operational resource/cancellation error; unresolved required relation; ambiguous effective descriptor; representation unavailability/qualification failure; environment exposure/projection failure; Liquid runtime failure; publication/collision failure. **None becomes a content value.** Errors are structured and do not automatically grant a `last-good` generation unless a previous generation actually exists and is compatible.

---

## L. Architecture examples and traceable expected behavior

### L.1 Canonical source records

```json
{"id":"introduction","title":"Swift & Vapor","author_id":"ada","published":true,"body":"Hello **world**."}
```

Normalized entry concept: article has `id`, canonical `title = text("Swift & Vapor")`, resolved `author = reference(authors/ada)`, `published = true`, body format `text/markdown`, schema-derived descriptor for `title` and prepared `htmlText = "Swift &amp; Vapor"`. The external source's `author_id` is not necessarily exposed as a presentation field. Publication profile provides a bounded `recent_articles` derived view.

### L.2 Example Liquid template using the new syntax

```liquid
<h1>{{ page.article.title.$htmlText }}</h1>
<p>By {{ page.article.author.name | escape }}</p>
<aside title="{{ page.article.title.$descriptor.description | escape }}">
  {{ page.article.title.$descriptor.title | escape }}
</aside>
<article>{{ page.article.body.$html }}</article>
{% for entry in site.collections.recent_articles %}
  <a href="{{ entry.url | escape }}">{{ entry.title | escape }}</a>
{% else %}
  <p>No articles.</p>
{% endfor %}
```

No request to fetch content exists in this template. `.$html` is valid only if the selected profile supplied a qualified HTML element-content fragment; the sample insertion is between element tags. In the standard-only Shopify profile, `.$` syntax is intentionally rejected.

### L.3 Failure isolation truth test

- G1: valid articles+authors, sealed and being served.
- Candidate G2: article references nonexistent `authors/ada2`; normalization succeeds, required reference resolution fails.
- **Expected:** G2 cannot seal/activate; G1 remains available and produces exactly the same output for an equivalent render invocation. The failed G2 diagnostic is observable outside the Content Environment, with no partial article or magic error string.
- Follow-on: candidate G3 supplies `html` representation without the required qualifier; seal fails or disallows that representation according to declared policy. No implicit `raw` fallback.

---

## M. Cross-library API sketch (provisional)

```swift
// Content Collections public facade, conceptual only:
let entry: ContentEntry = generation.collection("articles").require("introduction")
let title: ContentField = entry.requireField("title")
title.value                   // semantic ContentValue.text(...)
title.descriptor.title        // shared schema-derived label
title.descriptor.description  // always a String, possibly ""
title.representation(.htmlText) // prepared qualified text, or explicit unavailable status

// Swift-Liquid system value conceptual mapping:
let systemValue = try SystemValue(
    primary: .string("Swift & Vapor"),
    descriptor: qualifiedPublicDescriptor,
    representations: qualifiedRepresentations
)

// Current ordinary context API stays valid:
let ordinaryOutput = try await liquid.render(
    template: "{{ name }}", context: ["name": "Ada"]
)

// Additional typed environment/context API is proposed, not implemented:
let preparedOutput = try await liquid.render(template, environment: systemEnvironment)
```

No assertion is made that these types or overloads currently exist. Concrete Swift design must preserve `Sendable`, avoid mutable / unchecked shared state, and qualify the effect of API additions on released Swift-Liquid clients.

---

## N. Decisions deferred to focused qualification (not architecture blockers)

1. **Swift storage:** direct recursive public `ContentValue` enum versus a semantic facade over exact Swift-JSON internals. The public semantic contract is settled; the representation is not.
2. **Schema synthesis:** precise inference algorithm, weak-schema threshold and schema migration/versioning policy; *mandatory compiled schema* is settled.
3. **Effective annotations:** handling contradictory annotations across successful alternatives; resolution policy and descriptor interning need a prototype.
4. **System Value transport:** adding a public enum case versus a new typed immutable environment alongside existing `LiquidObject` without breaking exhaustive client switches.
5. **Dot-dollar lexer:** exact byte/token construction, strict-mode diagnostics and compiler-path fast access, including nested bracket/dot mixtures.
6. **System property vocabulary:** initial closed names accepted in principle, final public spelling, versioning and type shape pending qualification.
7. **Projection limits:** exact budget values, charging of shared descriptors, and whether profile preprojection caches are materialized per generation.
8. **Typed HTML:** no general HTML-safety guarantee until an explicit qualifier and target-context audit exist; further output-context checking optional.
9. **Public transform plan:** minimal stable operator subset versus promotion of Swift-JSON query runtime into a separate public library product.
10. **SwiftPM packaging:** opt-in adapter packaging without forcing Liquid/Vapor on pure data users; exact supported Apple deployment floors and WASI host capabilities.
11. **Incremental refresh:** dependency-driven partial rebuild DAG and contentpack wire format—later optimization, not a v0.1 correctness requirement.

**What is *not* deferred:** collection correctness semantics, schema mandatory status, host-render boundary, no acquisition in Liquid, closed System Values & Views, `.$` namespace separation, primary-value behavior, sealed generation atomicity, explicit numeric fidelity and explicit output-context security semantics.

---

## O. Qualification principles before any release claim

Implementation sprint plans are intentionally out of scope here; however, the architecture is meaningful only with falsifiable proof obligations. The companion `qualification/ACCEPTANCE-CONTRACT.md` documents the initial matrix. Minimum cross-package evidence includes:

- Native exact JSON admission and a stable normalized Content Value with missing/null distinctions.
- Mandatory authored and synthesized schema paths; stable frozen inference and semantic descriptor publication.
- Evaluation-aware descriptor variants on a conditional schema; ambiguous metadata cannot silently pick an arbitrary branch.
- G1/G2 failure isolation, a required relationship and deterministic view ordering.
- Prequalified representations, strict absence errors and no transformation during a Liquid invocation.
- Liquid standard corpus unchanged; extended `$` access proves value/object facets in output, filters, equality, assignment, loops, bracket literals and partials.
- No accidental descriptor exposure in `json`/output filters, and no hidden file/network acquisition.
- Separate portability gates: portable core on qualified Linux/WASI; Liquid and Vapor hosts only on independently proven targets.
- Recorded source revision(s), exact toolchain, test exit codes and artifacts; source-only review never described as executed qualification.

---

## P. Source basis and change control

This baseline consolidates the 16 October 2026 architecture conversation and accompanying predecessor documents: ADR-001 Host-Bound Environments; SSG peer discovery; SSG stage cross-check; loading/transformation peer audit; `Structural.zip` and `Pipeline.zip` legacy source audit and v0.2 semantic review. Public source inspections include Swift-JSON schema compiler/annotation APIs, Swift-Liquid value/resolver/lexer, Shopify Liquid identifier grammar, LiquidJS Drop/valueOf and liquid-rust `ValueView`/`ObjectView` contracts. See `SOURCE-BASIS.md`.

**Change rule:** Proposals that (a) introduce source acquisition into Liquid, (b) allow unqualified entries to be published, (c) redefine ordinary Liquid property names as system names, (d) permit silent lossy JSON numeric conversion, or (e) grant universal HTML safety to any string **contradict the architecture** and require an explicit superseding ADR. Smaller implementation choices may be settled by tests without reopening these boundaries.

**End of architecture baseline v0.1.**
