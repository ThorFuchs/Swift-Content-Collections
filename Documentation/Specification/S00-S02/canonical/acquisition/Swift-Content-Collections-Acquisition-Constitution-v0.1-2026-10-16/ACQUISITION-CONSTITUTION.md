# Acquisition Constitution v0.1

**Project:** Swift Content Collections  
**Status:** PROPOSED — normative upon ratification; not an implementation or compatibility claim  
**Date:** 2026-10-16  
**Scope:** source-provider authority; format interpretation; record extraction; transition to exact JSON; source hints and schema authority; resource, security, provenance and completion contracts.

## 0. Purpose and scope

Swift Content Collections is a **schema-qualified semantic content compiler**. This constitution defines the ingestion boundary from caller-supplied values or authorized external sources to candidate records ready for normalizing and compiling into Content Entries. It does not specify a general-purpose ETL runtime, a new JSON value engine, a new JSON query language, a new database CRUD framework, or render-time loading.

The normative chain is:

```mermaid
flowchart TD
    A["C0 · Host policy and authority"]
    P["C1 · Source provider / session"]
    D["C2 · Format decoder"]
    X["C3 · Record extractor"]
    R["Unqualified source records + observations"]
    N["C4 · JSON normalization / JSONTransform"]
    S["C5 · Content Schema selection or synthesis"]
    V["C6 · JSON Schema validation"]
    M["C7 · Semantic assembly and relations"]
    F["C8 · Derived views and content"]
    Q["C9 · Prepared representation qualification"]
    G["C10 · Seal immutable generation"]
    H["C11 · Host binding / presentation"]
    A --> P --> D --> X --> R --> N --> S --> V --> M --> F --> Q --> G --> H
    A -."governs bounded work".-> G
```

The arrows express *logical contracts*, not requirements for one materialized array per stage; a provider may yield already structured records and bypass byte decoding. The compiler may fuse stages when it preserves observational and failure semantics. Stage C11 is a separate host operation, never part of source acquisition.

## I. Constitutional laws — authority and ownership

**AC-001 — Host authority.** The host MUST provide explicit, scoped authority for every non-memory source before acquisition begins. A manifest declares requested sources, but is not itself an authority grant. 

**AC-002 — No ambient privileges.** Providers MUST NOT silently inherit unconstrained filesystem, network, database, process or credential privileges merely because an adapter is registered.

**AC-003 — Single responsibility.** Providers obtain source data; decoders interpret a declared format; extractors choose candidate source records; normalizers perform structural operations; the Content compiler assigns semantics and validates them.

**AC-004 — No renderer-initiated work.** Liquid, its `.$` system-property access, renderer filters and presentation hosts MUST NOT initiate new acquisition, decoding, schema inference, or required content transformations. All required representations are prepared before publication.

**AC-005 — Repository authority.** General JSON-to-JSON parsing, patching, navigation and query/transformation semantics belong to **Swift-JSON**. Swift Content Collections MUST NOT duplicate its exact number engine, general query VM or Draft 2020-12 validation implementation. The proposed public `JSONTransform` product is a dependency once qualified; no CLI-private symbols are dependency interfaces.

**AC-006 — No universal adapter monolith.** Source provider, format decoder and record extractor MUST be independently identifiable and composable where meaningful. An adapter named `CSVHTTPImporter` may exist as a convenience, but must delegate to the same HTTP transport and CSV grammar implementations.

**AC-007 — Format-specific exceptions.** Database and in-memory providers MAY produce already structured records rather than a byte stream. They MUST still satisfy the same source-reference, provenance, completeness and normalization contracts.

**AC-008 — One publication authority.** Only Content Generation sealing/activation may publish Content Entries. An adapter returning data is not publication.

## II. Source specifications, capabilities and selection

**AC-009 — Explicit source declaration.** Every source MUST have a stable host-assigned `SourceID`, a provider selector, a locator, a decoder or direct-record profile, an extractor plan, and a declared source policy. Relative locators MUST resolve against an authorized host base—not process working-directory accidents.

**AC-010 — Immutable grants.** Source grants MUST bind permitted operations and confinement (for example approved root directories or HTTPS destinations), not simply boolean `canRead` flags. Grants MUST be unforgeable in the intended trust model and unavailable to templates.

**AC-011 — Explicit adapter registration.** Providers, decoders and extractors MUST have versioned identifiers and declared capabilities. Ambiguous or duplicate registration MUST be rejected rather than resolved by last-registration-wins order.

**AC-012 — Deterministic dispatch.** Selection MUST be explicit by default. A convenience resolver MAY derive a decoder from filename extension or declared Content-Type only when candidate mapping is unambiguous and policy-authorized; its resolution MUST be recorded. A suspicious or contradictory MIME type does not override an explicit approved format.

**AC-013 — No implicit JSON fallback.** A missing file extension, unknown MIME type, failed parser, or `http(s)` scheme MUST NOT automatically select JSON or a more permissive dialect. JSONC/JSON5 require separately named profile and decoder.

**AC-014 — Credentials separated.** Credentials MUST come from a host-owned scoped secret provider; they MUST NOT be embedded in serialized source manifests, provenance, error text, cache keys exposed to users, or Content Entries.

**AC-015 — Side-effect boundary.** Initial built-in providers MUST be read-only. Database writes, schema alteration, hooks, arbitrary scripting and remote mutations are out of acquisition scope.

**AC-016 — Explicit portability.** Semantic core MUST NOT require platform-specific APIs. Filesystem, HTTP, SQLite, native binary or Apple metadata decoders are separately qualified and optional. A package declaration is not proof of execution on Linux/WASI/mobile.

## III. Provider session and source-envelope contract

**AC-017 — Source session.** Every nontrivial acquisition MUST create a bounded, invocation-owned session recording source identity, provider identity/version, requested and resolved locator, authorization profile, and acquisition start/completion status.

**AC-018 — Payload forms.** A provider MUST return either a bounded byte stream, a bounded structured-record stream, or a previously admitted in-memory value. A provider MAY additionally supply resources or schema hints as clearly typed side channels.

**AC-019 — No early success.** A provider's success MUST mean all required bytes/records have completed and that any required transport, checksum, trailing-data and end-of-stream checks have succeeded. Producing a useful prefix is not completed acquisition.

**AC-020 — Source revision evidence.** The envelope MUST describe the available revision evidence: strong immutable snapshot, content digest, provider revision/token, weak timestamp/ETag, or unknown. No weak indicator may masquerade as a cross-source atomic snapshot.

**AC-021 — Observable count.** Observed (not merely declared) byte count, record count, completed stream status and retained-budget accounting MUST be reportable. Declared `Content-Length` is a hint, not sufficient proof of body size or completeness.

**AC-022 — Provenance per record.** A produced source record MUST retain a locator within the acquired source (e.g. JSON pointer, CSV row, Markdown file/body range, database primary key) and the source revision reference when available.

**AC-023 — Identity layers.** `SourceID`, `SourceRecordLocator`, and `ContentEntryID` are independent concepts. Source-record position is not automatically the content entry's durable identity; collection identity policy belongs to the Content compiler.

**AC-024 — Deterministic enumeration.** Multi-file and paginated providers MUST expose deterministic ordering for equivalent observed source snapshots. Directory ordering MUST NOT depend on filesystem enumeration order. Hashing and collision policy must preserve exact names, including Unicode-scalar distinctions where relevant.

**AC-025 — Source snapshot honesty.** Providers that cannot establish a consistent snapshot MUST declare the limitation. Multi-provider builds MUST NOT claim globally consistent input simply because the output generation itself is immutable.

**AC-026 — Source changes mid-read.** Detection and handling of file/network/database changes during acquisition MUST be explicit: restart a bounded session, report uncertain revision, or fail according to policy. Silent mixing of incompatible source revisions is forbidden under a snapshot-required profile.

## IV. Decoder constitution

**AC-027 — Specified format profile.** Every decoder MUST declare format/version/dialect/feature coverage, encoding policy, resource budgets and known unsupported constructs. A restricted parser MUST NOT advertise full language conformance.

**AC-028 — No I/O in decoding.** Decoders MUST consume admitted bytes/records and MUST NOT open files, resolve network URLs, fetch included resources or use ambient shell commands. YAML tags or XML entities cannot bypass this rule.

**AC-029 — Strict syntax and full completion.** Malformed syntax, duplicate prohibited members/keys, invalid character encoding, ambiguous structure, and trailing data MUST produce typed failures. Silent repair is forbidden unless a separately named, explicitly requested normalization dialect defines it.

**AC-030 — Preserve source distinctions.** The decoding and extraction path MUST distinguish: field absent, explicitly null, empty string, empty collection, whitespace-only string, decoder error, and unsupported source-native type, until explicit normalization decides otherwise.

**AC-031 — Preserve lexical identity.** Scalar texts and keys MUST NOT be Unicode-normalized, case-folded, numerically rounded, trimmed or locale-coerced without explicit policy. A source text `00123` stays text when decoded as CSV.

**AC-032 — Narrow source-native representation.** Some source formats have constructs outside JSON (TOML local date, nonfinite values, binary blobs, XML mixed content). A decoder MAY retain such constructs in a narrow ephemeral source-format projection or typed source field until normalization; this MUST NOT grow into an independently authoritative general-purpose `DataValue` library.

**AC-033 — No silent lossy conversion.** Unsupported native values MUST be rejected, retained as explicit source-native tokens for a later declared conversion, or projected by a documented qualified policy. Silent `Double` approximation, textification, and missing-to-null coercion are forbidden.

**AC-034 — Bounded complex syntax.** YAML aliases/anchors, XML nesting, CSV multiline quoted fields, TOML nested tables, base64/binary payloads and archive decompression MUST carry finite size, nesting, expansion, work and cancellation limits. The limits apply *before* dangerous allocation when possible.

**AC-035 — Decoder source evidence.** Decoder diagnostics SHOULD report source byte offsets, line/column, path/row and appropriate source excerpts, redacted and budgeted. If a source format cannot provide exact spans, it MUST declare the weaker location quality.

**AC-036 — No parser-driven schema authority.** Decoder-generated structure and inferred type hints are observations only. A decoder MUST NOT silently decide Content Schema requiredness, default values, global identity or public field descriptions.

## V. Record extraction and mapping boundary

**AC-037 — Explicit extractor.** Every source adapter MUST select a record-extraction policy: root as one record, array elements, JSON Pointer selection, table rows, Markdown documents, database result rows, or a declared custom extractor.

**AC-038 — Distinct body/resources.** Rich document source MUST preserve authored body, extracted front matter, and referenced resources as separately identifiable elements. A parser MUST NOT automatically inline attachments or sanitize/convert Markdown at this stage.

**AC-039 — Ambiguity fails.** Header presence, JSON array-vs-object extraction, missing path, duplicate selected keys, CSV row-width mismatch, and front-matter boundary ambiguity MUST follow explicit policies, not silent first-available guesses.

**AC-040 — Source record is unqualified.** Extracted records MUST be typed as **candidate/unqualified source records**, never directly as `ContentEntry`. An extractor cannot certify Content Schema success.

**AC-041 — Source hints are evidence.** Provider SQL column metadata, GraphQL response schema, CSV headers or format-level types MAY be collected as source hints with origin and confidence/coverage. Hints MUST NOT bypass canonical Content Schema compilation.

**AC-042 — Stable extraction trace.** Each candidate SHOULD retain the planned operation identity, record ordinal/locator, and source-to-field mapping provenance, sufficient to locate errors back in the input.

## VI. JSON normalization and semantic authority

**AC-043 — One exact JSON carrier.** Normalized structural candidates MUST be representable by native exact `JSON` values from Swift-JSON, without a second general-purpose JSON AST.

**AC-044 — Explicit conversion.** Mapping and coercion from source-native types to JSON MUST be declared (including dates, binary, null tokens, Booleans, decimal policies and text encodings). Decoder defaults may preserve source strings; normalization must not pretend a content type was source-proven when inferred heuristically.

**AC-045 — JSONTransform reuse.** Filtering, mapping, grouping, sorting, structural joins, arithmetic, path operations and generic JSON-to-JSON transformations MUST use Swift-JSON's public `JSONTransform` once qualified; no parallel interpreter in Content Collections. Prior to that qualification, implement only small explicitly scoped transformations using existing public Swift-JSON operations.

**AC-046 — No transformation I/O.** JSONTransform receives caller-supplied JSON values/cursors and returns JSON results. It MUST NOT itself acquire source content or resolve content relationships.

**AC-047 — No premature semantic IDs.** Content identity and relationship resolution are compiler stages performed after structural normalization. The extractor may carry provisional record locators as evidence but cannot declare them authoritative entries.

**AC-048 — Materialization policy.** Preparation MAY stream when possible and materialize when required (joins, schema inference, sorts, relations), but MUST have bounded total-record/retained-resource policies and MUST NOT quietly promote a potentially unbounded provider into an unbounded in-memory collection.

**AC-049 — Failed transforms stay failed.** Wrong-kind, invalid conversion, quota/cancellation and unhandled language failures MUST remain typed failures. No invalid JSON value may be silently treated as `null`, `false` or an empty record to force publication.

**AC-050 — JSON bridge is a boundary.** Canonical Content Entry JSON export excludes noncanonical descriptors/representation artifacts unless explicitly requested by a separate format. After any value-changing JSON transformation, importing into Content Collections creates a new candidate requiring schema and semantic requalification.

## VII. Schema hints, synthesis and content qualification

**AC-051 — Mandatory compiled schema.** Every published collection MUST have a particular compiled Draft 2020-12 JSON Schema for its normalized structural fields and a separate, qualified Content Schema semantic contract.

**AC-052 — One schema authority.** Content Schema compiler alone selects authored schemas, generates from field declarations or infers from normalized candidate observations; it is also the authority for versioning, freezing and migration. Providers and decoders supply evidence only.

**AC-053 — Inference after normalization.** Synthetic schemas are inferred from *admitted normalized candidates*, not raw CSV text or the first observed database row. Inference MUST reconcile all relevant observations under a finite, declared coverage/sampling policy.

**AC-054 — Conservative inference.** Unknown nonnull type, mixed observed types, empty arrays and all-null fields MUST remain explicit uncertainties; optional vs required presence follows a published policy. Business meaning, safe HTML status, email/date assertions and editorial descriptions MUST NOT be fabricated from examples.

**AC-055 — Freeze the schema.** An inferred or generated schema MUST become an explicit versioned/frozen contract before publication. Subsequent refreshes validate against it. Schema widening or drift requires an explicit schema-evolution operation; it is not an automatic workaround for invalid input.

**AC-056 — Weak schema honesty.** Empty/ambiguous data MAY produce a clearly labeled weak schema when a profile explicitly allows it; the existence of a compiled permissive schema does not prove meaningful domain integrity. Production profiles MAY require declared fields, identities or strength thresholds.

**AC-057 — Full semantic qualification.** Successful Draft 2020-12 validation alone is insufficient. Stable identities, duplicate checks, required references, semantic value conversion, prepared representations, visibility and policy guarantees MUST also pass before sealing.

**AC-058 — Effective descriptors.** Content Entry/Field descriptors MUST derive from effective compiled schema annotations and branch-qualified variants; raw static declarations alone are insufficient with `allOf`, `anyOf`, `oneOf`, `$ref` or dynamic scope. Descriptors SHOULD share immutable interned storage per generation.

**AC-059 — No implicit defaults.** JSON Schema's `default` remains an annotation. Inserting defaults is a separately declared normalization action and must be reported in value provenance.

## VIII. Source consistency, boundedness and transactionality

**AC-060 — One build scope.** Acquisition and compilation MUST operate within one explicitly bounded candidate build scope. Per-source budgets and a total job budget MUST both apply where supported.

**AC-061 — Distinct budget domains.** Limits SHOULD cover source bytes, compressed/uncompressed bytes, records, depth, parser work, string/number lengths, schema hint volume, concurrent sessions, HTTP redirects/pages, retained memory accounting, diagnostics and output artifacts. Logical reservation does not claim a hard RSS or remote CPU bound.

**AC-062 — Work before allocation.** Native operations MUST fail before violating limits when the resource can be predicted. Work totals are monotonic; terminal failure cannot be cleared by resetting counters or retrying within a supposedly fresh invocation without policy.

**AC-063 — Cancellation.** Each layer MUST propagate cancellation as a distinct operational terminal outcome, release owned resources and avoid installing partial generations. Source completion is not inferred from a cancelled iterator.

**AC-064 — Retry safety.** Retries MUST be explicitly bounded and authorized only for idempotent/consistent operations. Each retry is accounted; partial outputs cannot be silently concatenated with a different source revision.

**AC-065 — No default best-effort publishing.** A malformed source record or failed decoder/transform/qualification MUST block candidate publication by default. Optional quarantine/skipping requires an authored completeness policy, bounded diagnostics and explicit excluded-record counts; no silent drops.

**AC-066 — No hidden cache authority.** Caches may accelerate reads but must partition by source locator, authorization identity, provider/decoder/extractor versions, source revision, transformation/profile identity and relevant options. Cached bytes are untrusted until applicable integrity/admission checks; cache hits do not automatically prove source freshness.

**AC-067 — Deterministic generation.** Given the same admitted source snapshots, exact byte/value policies, adapter/compiler versions, transformation plans, schemas and configuration, compilation SHOULD be reproducible. Nondeterministic time, random IDs, unordered map iteration, locale and network state MUST NOT silently influence semantic content.

**AC-068 — All-or-nothing activation.** Failed C0–C10 MUST leave the last successfully activated generation intact. A candidate generation becomes visible atomically and only after final qualification and required source completion. No consumer mixes entries from different generations without an explicit host transaction.

**AC-069 — Evidence-rich report.** Every attempt MUST be able to report which sources were requested/acquired/failed/skipped, revision strength, decoder versions, transformation/schema identities, counts, warnings, elapsed resource metrics where available, and precise terminal disposition. Secret values and potentially sensitive payloads are redacted.

## IX. Security and presentation boundary

**AC-070 — Filesystem confinement.** Local providers MUST constrain path resolution against granted roots and control symlinks, traversal, nonregular files, path races, duplicate selection and archive-extracted paths. A lexical string prefix alone is not sufficient confinement.

**AC-071 — Network confinement.** HTTP providers MUST enforce destination policy for initial URLs, redirects, DNS results, actual peer connections, retries and credential forwarding. Explicitly unauthorized private/loopback/link-local destinations MUST be denied; unsupported enforcement profiles must fail rather than claim protection.

**AC-072 — Safe database acquisition.** SQL adapters MUST use bounded prepared queries and read-only database capability. A text prefix check for `SELECT` is not an adequate read-only security policy; `sqlite3_stmt_readonly` is helpful but insufficient by itself to exclude indirect function/extension side effects.

**AC-073 — No code execution by data.** Source content, YAML tags, XML DTDs, Markdown directives, database metadata and downloaded files MUST NOT load plugins, execute arbitrary code, read extra files, or fetch resources unless the host has separately granted that exact operation in a distinct provider.

**AC-074 — Preserve schema/rich-content boundaries.** `contentMediaType` and `contentEncoding` annotations alone do not validate Base64, HTML or payload validity; Content Schema-qualified conversion and sanitizer policies are separate from acquisition. `.$html` later retrieves a prepared representation, never performs one.

**AC-075 — Separation from Liquid.** A `ContentCollectionsLiquid` adapter MAY later expose sealed fields, `.$descriptor` and prepared `.$plain`/`.$html` using Swift-Liquid's closed System Values & Views. The acquisition layer MUST NOT import or depend on Swift-Liquid or Vapor.

## X. Package, qualification and change control

**AC-076 — Modular but not fragmented.** One Swift-Content-Collections repository MAY provide independent SwiftPM products (semantic core, compiler, formats, source providers and optional Liquid adapter). Multiple products do not imply multiple JSON semantics or repositories.

**AC-077 — Contract-first testing.** Each provider, decoder and extractor MUST qualify the same interface invariants plus its own adversarial corpus, with actual source/host-specific evidence. A registered adapter without implementation or tests is not a supported capability.

**AC-078 — Portable core.** `ContentCollections` and schema/semantic compilation SHOULD remain portable across Apple and Linux, with WASI core scope decided by evidence. Network, database and filesystem providers are independently qualified on their available targets.

**AC-079 — Public API after probes.** All API sketches in the annexes are provisional. Public names should be frozen only after source-envelope/stream ownership, ephemeral native-value handling, schema synthesis, and source isolation have passed focused compilable prototypes.

**AC-080 — Supersession and verification.** Deviating from these rules requires an explicit new architecture decision and evidence. Neither the legacy Rhoe implementations nor this document constitute a performance, portability, security or release qualification claim.

## XI. Five non-negotiable examples

1. **`"00123"` in CSV**: stays Unicode text until an explicit transformation; it never silently becomes the number 123.
2. **Malformed YAML**: cannot be rescued by pretending it is JSON, a string, or an empty document; the decoder returns a typed failure.
3. **SQLite source**: its PRAGMA metadata can inform inference, but a database field is not a Content Schema assertion or a content identity.
4. **Mixed revisions**: multiple successfully fetched pages do not amount to a single snapshot unless the provider supplies evidence adequate for the selected consistency contract.
5. **Late source error**: even if 10,000 candidates have been decoded and semantically qualified, a later malformed byte prevents sealing; the active previous generation remains intact.

## XII. Constitutional acceptance criterion

A source-to-content acquisition implementation conforms only if an independent observer can verify:

- **authority**: why and by whom source access was permitted;
- **interpretation**: exactly which grammar/profile and conversion policies were applied;
- **identity**: what source and source record each candidate came from;
- **consistency**: what source revision and completeness guarantees are actually known;
- **semantics**: how source observations became normalized exact JSON and then schema-qualified Content Entries;
- **boundedness**: when limits, cancellation and errors stop the operation;
- **publication**: why and when the sealed generation became visible, with no partial activation.

See the annexes for the proposed Swift shapes, adapter-specific details and testable gates.
