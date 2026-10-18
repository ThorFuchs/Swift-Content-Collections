# F-02 — Architecture Contract

**Scope and status:** Proposed logical contract, not executed Swift. Resolves one physical source feeding several target materializations, without changing the two collection topologies (`document` and `records`) or the universal exact Source JSON value model.

## 1. Problem stated precisely

A file `library.json` may contain `site`, `authors`, and `articles`. The developer declares three independently qualified collections. Each needs distinct subtrees, root modes, optional identity policy, schema strategy and F-01 origin facts. We cannot (a) assume a source is repeatable, (b) let three independent iterators consume one single-owner cursor, (c) allow native selection for `authors` to drop `articles`, (d) allocate an unbounded three-way in-memory broadcast, or (e) certify any branch before the required source/decoder/extractor completion and generation-wide checks.

## 2. Minimal model

```
Authorizing host + compilation plan
  └── SourceID / acquisition attempt / projection group
      └── UNIQUE ContentSourceSession (provider + decoder + extractor)
          └── finite, pull-driven source structural units (provisional)
              └── branch-aware routing, backpressure, optional bounded spool
                  ├── siteSettings: branch-specific Source JSON view → JSONTransform → document root
                  ├── authors:      branch-specific Source JSON view → JSONTransform → records root
                  └── articles:     branch-specific Source JSON view → JSONTransform → records root
  └── matching source receipts + ALL branch receipts + semantic checks
      └── atomic seal/activation of the full candidate generation
```

This fan-out is a **compiler-level coordination mechanism**. It is not a new format parser, a custom JSON transformation language or a runtime content graph. Branch materialization remains the existing `JSONTransform` authority.

## 3. Correctness contract

1. **Exactly one owner:** A source attempt has one provider-session consumption authority, even though several branches depend on it. A new attempt or replay is explicitly counted and authorized.
2. **Branch semantics are independent:** Each branch sees exactly the values permitted by *its* selector, in its specified order and shape. The coordinator's union of selections is a private execution optimization, **not** the Source JSON root seen by every branch.
3. **One projection profile per compatible group:** Sharing the decoder requires the same format semantics, decoder version/options, framing and representation profile, compatible selection/coverage/authority constraints, and compatible source attempt. A shared filename alone proves nothing.
4. **Selection is not mapping:** Union selectors only choose native source units or original fields/subtrees. Renames, coercions, joins and content-specific interpretation are deferred to `JSONTransform`.
5. **Source coordinates survive selection:** Physical JSON Pointer/CSV record ordinal/filename facts remain their original observed coordinates; a selected view's array indices may be compacted as part of the versioned projection profile. Do not confuse the two.
6. **One input may generate 0, 1 or N outputs per branch:** `JSONTransform` owns this cardinality under finite quotas. Selection does not imply per-unit output cardinality.
7. **No unbounded fan-out buffering:** Branch delivery is demand-regulated. If progress requires retention or replay, the plan must reserve/charge bounded resources and fail on overflow.
8. **Completion is global for the candidate build:** Branch readiness is provisional. A completed source envelope requires provider/decoder/extractor receipts; every participating target requires a transformation completion receipt; semantic qualification and the single generation barrier must pass.
9. **First fault aborts the coordinated attempt:** A failing branch invalidates the candidate build (default all-or-nothing scope); the coordinator cancels/cleans other work and leaves the previous active generation intact. Independent publication units require separately authored builds, not implicit partial sealing.
10. **No revision upgrade:** A single read proves observation of one attempt, not a source-side transaction. Replay and multi-source consistency have separate evidence requirements; F-05 decides admissible policy strengths.

## 4. A small but essential identity distinction

A physical source `SourceID`, the projection group (`SourceID` + decoder contract), the source-unit locator, the branch-specific Source JSON view and the final `ContentEntryID` are *five different identities*. The optimizer must not merge them. For example, author key `ada` is source JSON data; the file's origin path is F-01 evidence; the article's materialized `id` field is developer-authored; the compiler's entry index is semantic qualification.

## 5. Source-input view semantics

For an object with three members, the compiler may parse one stream and route `/site`, `/authors` and `/articles` to separate target input bindings. A branch selector `columns:[id,title]` and another `columns:[id,price]` can use a union decode of `[id,title,price]` but **must not** give either branch the other's columns. Native filtering is branch-specific; the merged requirement is an implementation detail.

Input selectors are *typed plans* produced before source open. On complex expressions with unknown field dependencies, the optimizer falls back to a conservative broader read, not a guessed projection. The source provider may be capable only of full scanning; a requested partial view does not by itself promise reduced physical I/O.

## 6. Source-native special cases

- **CSV:** union selected row windows and column names. Decode/discard nonretained cells with correct quoting and header behavior; keep source row ordinals and exact cell text. Missing required columns fail the appropriate branch.
- **JSON object/array:** use strict event parsing, path-aware routing and per-branch value assembly; validate unselected syntax when whole-source certification is requested. Nested-path assembly is a *public API integration gate* in Swift-JSON, not assumed shipped.
- **Markdown folder:** one ordered source-file stream feeds posts and index-derived views; F-01 paths can bind to branches separately. Format projection remains `{frontMatter,body}`; content title derivation and navigation precedence are later operations.
- **NDJSON:** record-local fan-out is natural, but EOF, late records and provisional stream completion remain mandatory.
- **Remote/API:** one logical provider source can produce pages/records, but unless the provider supplies snapshot guarantees the attempt's consistency strength remains limited; F-05 owns publication-policy interpretation.
- **Incompatible decoder profiles:** same bytes parsed once as YAML versus JSON, or CSV-with-headers versus headerless, cannot use one decoder. Either create distinct qualified groups, use a bounded raw-byte capture/replay with separate decoders, or reject within the configured budget.

## 7. Laws for provisional constitutional amendment

- **SCC-F02-001 — Unique acquisition owner.** Each source attempt is consumed through one exclusive session cursor, controlled by the build coordinator.
- **SCC-F02-002 — Complete consumer declaration.** The coordinator gathers *all* branches of the generation before computing source-native selection. Undeclared dynamic consumers cannot acquire the live session.
- **SCC-F02-003 — Qualified projection grouping.** Only semantically compatible format/projection profiles may share a decoder and selector union; regrouping never silently widens authority.
- **SCC-F02-004 — Branch view isolation.** Every target receives only its own selected logical Source JSON view; merged native selection is never an extra visible field/record.
- **SCC-F02-005 — Identity and origin preservation.** Original source locators and F-01 origin binding remain attached to routed units and can never be replaced by compacted branch array offsets.
- **SCC-F02-006 — Bounded lossless routing.** No drop-oldest/newest stream buffer, unlimited queue or unmetered spill/replay is permitted.
- **SCC-F02-007 — Deterministic order.** For a fixed source observation, profiles, selectors and materialization plans, routed values and target order are deterministic according to their declared order contracts.
- **SCC-F02-008 — Single acquisition certification.** Provider/decoder/extractor completion is certified once for an attempt and referenced by all its branches; target completion receipts are distinct.
- **SCC-F02-009 — No early independent publication.** Neither branch success nor a JSONTransform short-circuit can seal before required source coverage and every generation obligation completes.
- **SCC-F02-010 — Terminal failure atomicity.** Any terminal source/branch error aborts the candidate generation, cleans staging and preserves the active generation.
- **SCC-F02-011 — Replay equivalence.** Replay is allowed only with evidence of equivalent admitted source bytes/units, projection profile and selected scope; a matching weak revision hint alone is not sufficient.
- **SCC-F02-012 — Staging integrity and finite quotas.** A spill/replay store has bounded bytes, records, handles and lifetime, with integrity and cleanup checks; it is not an additional semantic source.
- **SCC-F02-013 — Dependence-aware refresh.** Group, selector, decoder, fact binding, transform plan and source revision are all cache/invalidation inputs. Unknown dependencies cause conservative invalidation.
- **SCC-F02-014 — Source consistency remains independently assessed.** One pass or a full byte digest does not establish a remote multi-page snapshot.
- **SCC-F02-015 — No second transformation engine.** Selection/routing cannot rename, compute, join, coerce, aggregate or interpret target schemas.
- **SCC-F02-016 — Portability and API qualification.** Swift 6.4, Linux and relevant WASI/Apple targets, plus actual `JSONStreaming` and `JSONTransform` composition, must be independently tested before public API freeze.

## 8. Acceptance status

**Architecturally closed (proposed):** one owned input, coordinated branch-aware selection, bounded lossless dispatch, independent target roots, terminal receipts, no partial seal. **Implementation-open:** exact Swift async handoff, qualified nested-path streaming assembler, generic vs type-erased router, spill strategy, replay snapshot pinning, concurrency scheduling and retained-value accounting. These are qualification gates, not reasons to introduce a new collection topology.
