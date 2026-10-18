# F-01 — Source Facts & Materialization Input Binding

**Swift Content Collections · Architecture chapter F-01 · 17 October 2026**  
**Status:** Proposed logical contract for review. No production code or public Swift API has been qualified.  
**Scope:** Close E2E-006 from the 13-case Source-to-Seal stress test. Explicitly **not** a resolution of F-02 multi-consumer fan-out, F-03 metadata inheritance/dependency scheduling, F-04 empty-schema policy, or F-05 remote consistency.

## Decision in one sentence

**Source JSON describes the source's admitted data; source facts describe how it was observed; the Content compiler may admit an explicitly approved, read-only JSON projection of selected source facts as a *separate named input* to the one general-purpose JSON-to-JSON materialization engine.**

A content-entry ID may instead be derived from source provenance by a separate declared identity policy without publishing the locator as an ordinary content field.

## 1. The boundary we are fixing

UC-05 reads `posts/research.md` and projects it, by format contract, into:

```json
{"frontMatter":{"title":"Research"},"body":"# Research\n"}
```

Its provenance may state that the admitted record came from the logical, root-relative file path `posts/research.md`. The developer might want (a) an independent stable entry ID tied to that path, (b) a `slug` field in the canonical content, or both. The Source JSON cannot reveal that path without compromising the data/evidence separation. Conversely, putting file paths into Source JSON in the decoder would cause format-dependent transformations and leakage of implementation metadata into domain data.

**We need two independent contracts:** a provenance-aware compiler identity policy; and an explicit metadata-to-JSON binding usable by `JSONTransform` when the target *data* must contain metadata-derived values.

## 2. Three channels (not three engines)

| Channel | Owns | Ordinary Content JSON? | Who may use it? |
|---|---|---|---|
| **Source JSON** | Exact, profile-defined projected source values, possibly streamed | Yes, source-level only | Any authorized materialization plan |
| **Source facts and evidence** | SourceID, attempt, locators, observed revision, integrity and completion, trust and coverage | No | Acquisition coordinator, identity/provenance/diagnostic and qualification services |
| **Materialization fact binding** | Versioned, finite, allowlisted, safely projected JSON view of chosen facts | Only as an *explicitly named input*; not automatically in target | One developer-authored `JSONTransform` plan, subject to host policy |

These are *data channels*, not alternative recursive value models. Source JSON and optional admitted fact bindings both use native Swift-JSON `JSON`; source facts retain typed evidence independently. No second query language, no special template context and no ambient filesystem/URL access appear in `JSONTransform`.

### 2.1 Exact logical sequence

1. Host authorizes source grant, profile, selection and permissible fact exposure.
2. Adapter emits exact JSON records/document fragments and typed source-origin handles. It may prune native source units under an explicitly declared coverage contract.
3. The compiler's **Materialization Input Binder** checks declared fact dependencies, host policy, availability, stability and resource limits.
4. If requested, the binder projects *only* allowlisted source facts as a distinct immutable JSON input, aligned to the corresponding source record (or document). It never mutates Source JSON.
5. The one `JSONTransform` engine consumes the bound inputs and performs all generic selection, reshaping, renaming, computation and joins.
6. The compiler independently establishes any declared ContentEntryID, validates identity uniqueness/stability, establishes target schema, performs semantic qualification and seals only after all required source/stage receipts complete.

A missing or rejected fact is an error under a plan that requires it, not `null`, an empty string, or an invented default. An *optional* fact is present only if the plan explicitly models absence, and this absence must be expressible unambiguously.

### 2.2 Named-binding implementation preference

The semantic binding set is `data: JSON`, and—only when declared—`origin: JSON`. If the public `JSONTransform` host interface eventually supports named inputs as intended, use them. If its tested first version admits only one root, a temporary *explicitly distinguished* composite transform input can model the same semantics:

```json
{
  "data": {"frontMatter":{"title":"Research"}, "body":"# Research\n"},
  "origin": {"logicalRelativePath":"posts/research.md","fileStem":"research"}
}
```

This ephemeral wrapper is **neither the canonical Source JSON nor the canonical Content Collection root**. The source data `data.origin`, if any, stays an ordinary content property and does not shadow the separate binding `origin`. The package shall choose one public semantics for collision-free namespacing and qualify any wrapper optimization as equivalent; two divergent access conventions would be a design failure.

The public `JSONTransform` product is **planned** in Swift-JSON 1.7. Its actual API, named bindings and optimization behavior are not yet certified by this chapter.

## 3. Fact namespaces, availability, confidentiality

### 3.1 Minimum useful, versioned profiles

The initial filesystem profile should support, when actually observed and safely granted:

- `logicalRelativePath`: the exact logical path relative to the authorized, configured source root, expressed using a documented portable separator convention (recommended `/`). Never an absolute resolved filesystem path.
- `fileName`: the last logical path segment, as actually observed.
- `fileStem`: a *strictly documented, versioned* derivation of `fileName` (last extension policy and dotfile behavior defined). Do not claim it is globally unique.

A separate source-record profile may expose declared locators (`recordOrdinal`, `jsonPointer`) for diagnostics and controlled materialization **only if the provider actually observes them**. These may be positional, and must never be advertised as stable identities solely because they are nonempty.

In all profiles, the binder must declare each field's `availability`, `stability` (`durable-under-specified-change`, `positional`, `attempt-local`), `sensitivity` and `scope` before execution; these classifications are not automatically inferred from the value's spelling. On missing evidence, fail or use an explicitly declared optional path.

### 3.2 Not exposed by default

Physical paths, system directories, credentials, bearer tokens, cookies, raw signed URLs or query strings, request headers, database connection details, temporary cache paths, unreduced source bytes, and arbitrary source metadata dictionaries are **never implicitly bindable**. Revision digests, ETags, timestamps, decoder errors and source-consistency certificates remain evidence by default, not content inputs. Any future exposure requires a specific reviewed profile and both developer request and host authorization; reading a secret resource does not automatically authorize *publishing* its location.

A logical relative path is still potentially sensitive. It must be intentionally opted into content materialization, and its publication is an observable developer action.

### 3.3 Provenance isn't intrinsically trustworthy

A provider establishes that it *observed* a locator under its declared grant and profile; it does not establish that it is a durable business identity. A remote URI, database row ordinal, JSON array offset or an unreliable source-supplied document ID should not silently receive a stronger identity guarantee than its evidence supports.

Source-schema hints remain another optional evidence class, not part of these minimum binding profiles; they do not silently rename or coerce source JSON.

## 4. Identity and canonical data are independent

### 4.1 Identity-only (no origin JSON needed)

A records collection may declare that each emitted entry takes its ID from `sourceRecordOrigin.logicalRelativePath`. The compiler establishes a separate entry index. Neither Source JSON nor target JSON acquires an implicit `id` property. This applies when one source document gives one entry and the origin is sufficiently stable. If one file produces multiple records, **path alone cannot identify all of them**: the plan must provide an additional durable key or another justified identity rule.

### 4.2 Materialized field derived from a source fact

If the developer wants `slug: "research"`, the materialization plan opts into an `origin.fileStem` input and uses that in `JSONTransform`. This changes target JSON and target-schema inference, and must become a dependency for refresh. Two files `a/intro.md` and `b/intro.md` can share `fileStem="intro"` but retain distinct path identities; a uniqueness rule for slugs must separately catch collisions if required.

### 4.3 Keyed JSON is *not* filesystem provenance

For `authors.json` such as `{"ada":{"name":"Ada"},"ben":{"name":"Ben"}}`, the IDs `ada` and `ben` are **data keys in the Source JSON**. A qualified `JSONTransform` object-entry enumeration (preserving key and value, with deterministic ordering) is the natural mechanism. We should not teach the acquisition adapter to inject them as invented file metadata.

### 4.4 No claim of full field lineage

Every candidate carries at least a source-record-level provenance reference and the declared metadata dependencies actually consumed. A `JSONTransform` expression that aggregates or joins multiple sources requires a set of contributing provenance references, but *precise field-by-field lineage* may not be claimed unless the runtime can substantiate it. Join lineage is detailed under F-02/F-03, not invented here.

## 5. Streaming, memory and completion

A `ContentSourceRecord` logical unit couples one projected `JSON` fragment (or documented stream event) with its immutable `SourceRecordOrigin`. The binder works **per emitted source unit** under pull-driven demand, retaining only facts needed for that unit and the current transform state. No `Array<all records>` or replicated provenance table is required by the F-01 semantics.

Global sorting, joins, source fan-out, schema inference and document-root aggregation may need bounded staging; these are known, independently metered costs, not evidence that the binding itself requires eager materialization.

Record facts may be known provisionally before source EOF, but their availability **does not certify the source's completion**. Completing a selected-scope stream does not imply whole-source coverage. Cancellation or late decode/extract failure invalidates the candidate, and previously active sealed generations remain intact.

## 6. Failure and security gates

| Failure | Stage | Required outcome |
|---|---|---|
| Plan requests an unsupported fact field or profile | Plan preparation | Reject before source use where capability known |
| Plan requests a path for an in-memory JSON source lacking path evidence | Plan/evaluation | Reject with typed missing-capability error, not fabricated path |
| Host denies metadata publication | Host authorization | Binding denied, even when source bytes can be read |
| Relative path resolves outside authorized root due to symlink/race | Provider | Enforce root confinement; no path binding from invalid admission |
| Two records map to one ContentEntryID | Semantic qualification | Reject candidate, never overwrite first record |
| Two nonidentical files share same file stem | Mapping/semantic | Mapping may produce equal slugs; reject only if authored uniqueness/route policy demands it |
| Array ordinal used as claimed durable identity | Plan qualification | Reject asserted stability or require explicit weaker semantics; no silent durable promise |
| Source path changes but source bytes remain equal | Refresh | Recheck origin-dependent ID, fields, lineage and reverse dependencies |
| Content JSON already has `origin` property | Input binding | No shadowing or mutation; namespaces remain separate |
| Source available, but late invalid input remains beyond selected output | Acquisition finalization | Fail if whole-source verification claimed; selected-only coverage must be explicitly weaker |
| Caller requests nonexistent completion/digest as a content input | Binder | Reject; no provisional fact masquerades as completed evidence |
| Records are emitted before eventual source failure | Seal | Abort candidate; no partial publication |

## 7. Dependencies and caching

Treat a mapping's declared input dependencies as including both **content values** and **specific source-fact keys**. A record with unchanged Markdown bytes but changed path must be reconsidered if identity or a projected slug depends on `logicalRelativePath`/`fileStem`. Conversely, if a collection uses neither source-based identity nor metadata-derived content, a path change may leave its target JSON value unchanged, but the provenance and generation evidence still need correct revision accounting.

Do not claim fine-grained dependency discovery from opaque `JSONTransform` programs. When a plan cannot prove which origin fields were accessed, conservatively track the entire explicitly bound metadata object and invalidate appropriately. Fine-grained dynamic access tracing is an implementation optimization, not the correctness baseline.

A source-record identity policy that references path requires a declared *stable logical path namespace*; physical inode changes or equivalent content hashes do not necessarily preserve entry identity.

## 8. What we can now close, and what remains open

**Architecturally resolved:** distinction between source data and evidence; optional explicit metadata-as-JSON binding; source-provenance ID policy; namespace and sensitive-field barriers; streaming handoff and typed failures; no new transformation language.

**Still to qualify:** public Swift-JSON `JSONTransform` binding API and iterator ownership; exact logical-path normalization/field derivation profiles across Apple/Linux/WASI; source-profile support and permissions; runtime provenance capture; actual bounded stream tests and integrity/refresh integration. All are implementation gates, not reasons to add a third Content Collection topology.

**Future chapters, deliberately separate:** F-02 shared-source stream fan-out; F-03 inheritance/dependency and qualified joins; F-04 minimum schema strength for empty corpora; F-05 remote source-consistency policies.

## 9. Proposed constitutional amendment

**SCC-F01-001 — Explicit Source Fact Admission at Materialization**

> Source adapters shall produce exact canonical Source JSON according to their qualified projection profiles, retaining source facts as independent typed evidence. The Content compiler may provide explicitly declared, host-authorized, versioned and finite JSON projections of selected source facts as *separate inputs* to the existing JSON-to-JSON transformation engine. No fact may be silently merged into the canonical Source JSON, materialized target JSON or Content Schema.

**SCC-F01-002 — Provenance-based Entry Identity**

> An authored records collection may derive ContentEntryID from qualified source-origin facts under a separately declared identity policy. The ID remains external to canonical target JSON unless the authored JSON transformation independently constructs an ID field. Identity uniqueness and the declared stability guarantee must be verified before sealing; source locators and array ordinals are not automatically durable identities.

**SCC-F01-003 — Evidence and Data Separation**

> Source locators, verification receipts, credentials and source-schema hints shall not be treated as application content by default. Metadata exposure is allowlisted and independently authorized; the absence of evidence never produces an invented value. Provenance dependencies participate in refresh correctness, and no candidate may seal on provisional or incomplete source evidence.

**Decision disposition:** recommend **accepting the logical architecture** and carrying the exact Swift API and projection-profile definitions to a later qualification train.
