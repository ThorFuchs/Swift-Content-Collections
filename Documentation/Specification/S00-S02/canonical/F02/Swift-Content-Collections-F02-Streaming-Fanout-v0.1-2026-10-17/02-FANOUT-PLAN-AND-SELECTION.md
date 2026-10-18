# F-02 — Compilation Plan, Selector Union and Branch-Specific Views

## 1. Compile the complete consumer set before opening a source

The host authorizes each source; the developer authors materialization definitions. A compiler planning phase must know all materializations, and for each, its SourceID, projection profile, native selector (if any), F-01 source facts, target root, JSONTransform plan, output limits, source verification coverage and required source consistency. It produces an immutable **Acquisition Fanout Plan**, grouped by actually compatible sources and projection profiles.

Required planning sequence:

1. Resolve all named source bindings and target names; reject duplicate target name or unsupported dynamic source discovery.
2. Verify host grants for each branch and the effective union (union never increases actual authority).
3. Partition by exact semantic decoder/profile and acquisition scope. A physical path shared by incompatible formats is not proof of compatibility.
4. Normalize selectors *within their native coordinate system*: CSV row/column; JSON Pointer/subtrees; folder paths. Do not recast CSV row window semantics as JSON target predicates.
5. Compute a **coverage-preserving selector union**, respecting overlapping selectors, file-glob scope and branch-specific order.
6. Determine whether the adapter can implement the union by physical skip, streaming decode-and-discard, or broader strict decode. Reject impossible selections or over-budget fallback.
7. Reserve scoped source/branch/aggregate budgets and choose a fanout execution strategy.
8. Bind F-01 metadata permissions and planned origin alignment per unit. No implicit metadata joins.
9. Freeze a deterministic plan identity and input dependency ledger; only then open the unique cursor(s).
10. Retain immutable routing tables and per-branch completion conditions for auditing.

## 2. Selection union does not equal branch view

Suppose a CSV has columns `[sku,title,price,currency,description]` and rows 0–100000:

```
branch publicListing: rows [0,1000), columns [sku,title]
branch priceExport:   rows [500,1500), columns [sku,price,currency]

physical scanner may need: rows [0,1500), columns [sku,title,price,currency]
  publicListing sees only original 0...999, cols sku/title
  priceExport sees only original 500...1499, cols sku/price/currency
```

The row window union is actually `[0,1500)` in this example, but disjoint windows should remain disjoint for pruning when supported. A selector union may intentionally over-read for implementation reasons, but never change the *logical result*. The source locator for row 500 remains physical row 500; the branch may present it at view-array index 0.

Field subsets are just projections of original columns, retaining original field names, order policy and exact values. They do **not** rename keys or turn CSV strings into numbers. Missing/null/empty remain distinct per profile.

## 3. Nested JSON and UC-08

Input:

```json
{"site":{"title":"Research Library"},"authors":[{"id":"ada","name":"Ada"}],"articles":[{"id":"time","authorId":"ada","title":"Time"}]}
```

Authored branches:

- `settings` selects `/site`, root=`document`, JSONTransform identity projection.
- `authors` selects `/authors`, root=`records`, JSONTransform identity projection, entry identity from `id`.
- `articles` selects `/articles`, root=`records`, JSONTransform identity projection, entry identity from `id`.

One strict JSON event parse may route the three selected subtrees without materializing the full parent document. **But** the public Swift-JSON 1.6.0 `JSONEventSequence` returns grammar events, not qualified subtree paths/assembled nested JSON values. The router must maintain a correctly metered path stack and a construction state, or upstream Swift-JSON must expose a qualified native subtree selection API. It cannot invent a second JSON grammar or evade core parser quotas. For full-root branch requests, it may need staging of the full root under finite limits.

When a nested object member is absent, a branch requiring it fails with a typed selection-not-found error after the relevant source scope completes; it must not silently receive JSON null. If two selectors overlap, the coordinator must either share immutable selected values with accounted leases or construct separately under the budget—not drop an overlapping subscriber.

## 4. Native selector lattice, not arbitrary expressions

Recommended initial typed selector capabilities:

- `all`;
- CSV or structured-record ordinal ranges and named original columns;
- filesystem/folder globs with explicit matching/path order;
- JSON subtree selectors by exact JSON Pointer, with explicit handling of array indices and wildcard projections where supported by a qualified streaming router;
- NDJSON record ordinal windows;
- provider-indexed pages/ranges where actual provider capability is documented.

A `JSONTransform` expression that depends on dynamic keys, arbitrary recursive walks, joins or aggregate summaries is **not** itself a source selector. Planner dependency analysis may later derive safe over-approximations and push them down, but must default to broad input when it cannot prove them. Any optimizer rule has an equivalence obligation against unoptimized semantics.

## 5. Requirement-compatibility matrix

| Difference among branches | One decoder? | Coordinator strategy |
|---|---|---|
| Same JSON profile, different JSON Pointer paths | Yes in principle | Merge path demand, route separately |
| Same CSV headers profile, different columns/windows | Yes in principle | Union windows/columns, isolate branch views |
| One strict whole-source read + one selected-scope read | Yes if grants allow | Full verification satisfies branch's stricter request; do not claim transactional consistency |
| Different CSV delimiter/header policies | No as a single decoder | Separate projection groups; bounded raw capture or qualified reread |
| Same file path but different physical grant identities | Not automatically | Host must authorize compatible merged scope or plan separate attempts |
| Two branches require different source representations | Not automatically | Plan separates projection groups or rejects; never reinterpret silently |
| One branch requests original object root; another nested array | Yes in principle | Shared parse; root branch needs bounded assembly/staging |
| Branch with inferred schema and branch with authored schema | Yes | Schema choices are downstream; no effect on decoder |
| Source unit contains F-01 origin fact requested by one branch | Yes | Fact binding per branch only; other branch never receives it |

## 6. Record order, path and lineage

A routed unit has (a) the source attempt's ID, (b) a format-defined original locator, (c) one or more branch assignments, and (d) the branch-local view coordinate determined after selection. **Never use branch-local index as provenance.** Transformation may reorder or duplicate values; each output carries at least the set of contributing source-record references when observable. Precise field lineage is not claimed. Identified entries must still qualify stable keys independently of source offsets.

## 7. Which part of this is *not* F-02?

If `articles` are joined with independently acquired `authors.json`, that is a multi-source JSONTransform operation and dependency/consistency contract, addressed in F-03/F-05. F-02 guarantees that the one `library.json` stream can reliably serve all requesting targets without semantic interference. It does not define arbitrary multi-source scheduling or a site renderer.
