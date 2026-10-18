# ADR-005 — Host-Controlled Preparation, Sealed Generations, and Environment Binding

**Date:** 2026-10-16  
**Status:** Accepted architecture boundary, implementation and incremental scheduling TBD.  
**Builds upon:** ADR-001 Host-Bound Environments (2026-10-16), consolidated here rather than reproduced verbatim.

## Decision

**Content acquisition and transformation are host-controlled compilation operations.** Neither Liquid syntax nor ordinary Liquid property lookup can load data, create a collection, call a JSON query engine, evaluate schema assertions, or execute an on-demand content converter. Swift Content Collections creates **immutable, schema-qualified generations**. An application host or CLI selects a generation, chooses a finite exposure profile, binds page/local data, and passes only prepared values to a renderer or exporter.

The same semantics work whether the host is a Vapor 5 application, local CLI, a static publisher, a WASI-compatible processor or some other Swift client. Platform-specific source/provider behavior is not silently inherited from the portable core.

## 1. Three kinds of preparation

1. **Content compilation.** Resolve source formats, normalize and validate values, derive typed relations and views, prepare required representations, seal a complete generation. May require authorized source I/O at its beginning.
2. **Environment preparation.** Select an already sealed generation, select which entries/views/descriptors/representations are permitted for the output or request, construct a finite immutable System Environment. It may fail on authorization, projection limits, or unavailable required representation but does **not** acquire new source data or compute arbitrary joins.
3. **Template compilation/execution.** Parsing/inspection uses only template source and the approved in-memory partial bundle. Execution receives one bound System Environment; any template-local variables remain invocation-local and cannot mutate the generation.

Template compilation need not await data acquisition and may be reused across generations. Environment binding occurs at render time. Publication is a separate output target operation.

## 2. Source and decoder APIs

Conceptual source boundary:

```swift
protocol ContentSourceProvider {       // package-internal or public shape TBD
    func acquire(_ request: SourceRequest, authority: SourceAuthority) async throws -> SourceBatch
}

protocol ContentFormatDecoder {
    func decode(_ source: SourceBatch, limits: DecodeLimits) throws -> [AdmittedSourceRecord]
}
```

These are **not** proposed open general host-code callbacks inside a render invocation. A host chooses/provider-registers trusted, explicitly authorized source implementations. Core collections and transformation operations do not implicitly read the filesystem or network; an inline or preadmitted JSON source needs no source capability.

Source capabilities are scoped independently: files with bounded roots and symlink policy, HTTP with explicit destinations and redirect/SSRF limits, databases with granted query/credential policy, etc. Credentials remain within source adapters, never Liquid contexts.

## 3. Compiler stage contracts

| Phase | Operation | Requirement |
|---|---|---|
| Configure | Manifest or Swift code -> compiled plan | Reject invalid version, unknown required feature, forbidden capability |
| Acquire | Provider -> bounded source batch | No ambient I/O, record provenance |
| Decode | Bytes/records -> exact JSON carrier | Strict errors, count/depth quotas, scalar-exact keys |
| Normalize | Mapping/filter/transform/join | Deterministic ordering, explicit missing/null rules, exact numbers |
| Schema | Authored/generated/frozen compiled plan | Required standard and content semantics qualified |
| Validate | Normalized record -> candidate semantic fields | `isValid=false` rejects; operational errors throw |
| Derive | References, taxonomies, views, representations | Typed joins, bounded graph, qualified derivations |
| Seal | Whole candidate -> immutable published generation | No partial valid output, provenance retained |
| Bind | Generation+profile+request -> finite System Environment | One generation, no unauthorized data |
| Render | Template+environment -> completed output | No loader/query/codec callbacks |
| Publish | Output adapter -> target artifact/response | Context safety, output-path collision rules |

A compiler may arrange or fuse stages according to dependencies, but it MUST preserve the contract that semantic values are validated *after* relevant transformations, and all declared required representations exist and are qualified before exposure.

## 4. Versioned, deterministic transformation plans

The old `Pipeline.zip` implementation teaches useful plan organization: stages have typed input/output shapes (one record, sequence, keyed alignment, etc.), compiled expressions and diagnostics. The new system should retain versioned immutable plans, explicit operation inventory, provenance and source-fingerprint propagation, but **not** import the old `RhoeJSONCore` executor or its error sentinels, mutable AST and lossy numeric policy.

A first declarative plan could support entry selection, pick/rename fields, explicit missing/null-aware defaults, exact date parsing, typed identity joins and deterministic sort/derived views. A broader JSON query language remains a Swift-JSON public API design question, not Liquid feature work.

An operation's input/output semantic plane must be explicit: untrusted source; admitted exact JSON; normalized candidate; qualified content; or target representation. Transform plans are statically checked where possible and fail at a known boundary otherwise. No transform may quietly swallow a required join-key error as null.

## 5. Generation activation

```text
currently published: G1 (immutable)
           |
start building G2 privately
           |
    acquire → transform → validate → derive → qualify
           |
       +---+---+
       |       |
    success  failure
       |       |
   seal G2    retain G1 + emit structured diagnostics
       |
 atomically activate G2
```

Each in-flight render captures one generation and a compatible prepared template/representation bundle. An update may be prepared concurrently, but no consumer mixes entry values from different generations. An invalid candidate cannot overwrite/alter existing G1 values, indexes, descriptors, representations or metadata.

The last-good fallback applies only if G1 is known valid and permitted to continue serving; on fresh startup with invalid sources, fail readiness instead of claiming success.

## 6. Host projection and read authority

`site`/`page`/`content` are Swift-Liquid host conventions, not language keywords. A projector compiles an explicit exposure plan against the generation and selected output profile. Collection views are already filtered/sorted and stored; the binder chooses *which* views/entries to expose, not a new unbounded query to run from Liquid.

**Examples:**

- `site.collections.recent_articles`: at most a declared number of permitted entries, already in required order.
- `page.article`: one selected qualified article.
- `page.article.author`: explicit bounded expansion/ready typed reference, not a runtime database query.
- `page.article.title.$descriptor.description`: read-only approved schema metadata from shared descriptor table.

If the resulting context exceeds projection quotas, fail explicitly; do not truncate without a declared view contract. Swift-Liquid also admits the entire supplied runtime context to its own budgets, so `for limit: 10` cannot make a huge global context inexpensive after the fact. Private fields and credentials are never automatically visible in a public profile.

## 7. CLI and Vapor hosts

- **Vapor:** host Swift code prepares a content generation at setup or independently controlled refresh; a request captures one generation, picks a page, binds a public/private profile, invokes the existing or extended Liquid adapter. Vapor 5 view-renderer setup is a separate package integration concern.
- **CLI:** `swift-content` (working name) reads a versioned strict JSON manifest describing sources, collections, schemas and output profiles; YAML MAY be a separately qualified decoder with strict duplicate-key/alias/number policies. This CLI can prepare and render but does not make source declarations legal in Liquid.
- **Static other outputs:** same sealed content graph can be projected to HTML, CSV, JSON, PDF/EPUB or indexes; each publisher owns target-specific encoding/collision prevention.

A future on-disk `contentpack` snapshot must preserve schema, value, descriptor and representation identity/integrity; do not guess its format in v0.1. A future per-request live source policy still runs the content loader **before** that request's Liquid invocation.

## 8. Strong evidence obligations

- Broken required reference refuses G2; G1 remains unchanged and renders byte-identically.
- Schema-invalid and operational-validation-error paths remain distinguishable.
- Different source adapters delivering identical admitted values can converge on semantically identical content if transformation plans and provenance rules permit.
- Descriptor and representation plans do not mutate during any Liquid render.
- Concurrent Vapor requests never mix generation identities.
- Unknown/misconfigured source authority cannot be acquired merely by a template string.
- Static and Vapor rendering give the same bytes when targeting the same profile, template, generation and compatible output policy.
- Missing/no prior G1 on initial startup is a readiness failure, not a silent empty collection.
- Linux/WASI core product gates are independent from hosting and per-provider qualification.

## Deferred beyond baseline

Incremental dependency scheduler, event-driven watchers, distributed cache, remote refresh, source consistency transactions across heterogeneous systems, auto-migration from Jekyll, synchronized hot-reload and on-disk generation distribution. The immutability, identity and provenance design keeps them possible without making them v0.1 requirements.
