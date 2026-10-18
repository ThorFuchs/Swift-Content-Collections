# F-02 — Adversarial Counterexamples

These are negative traces for tests, not claims that the currently installed libraries already reject them.

## CE-01 — Source union accidentally becomes public input

`list` selects `id,title`; `pricing` selects `id,price`. A naïve early union emits `id,title,price` to both JSONTransform plans. Then `list` with identity mapping yields a third field and its inferred schema differs. **Required:** independently selected branch JSON views; private union is not observed.

## CE-02 — Independent reread combines revisions

Read `authors` from `library.json` revision A, then the file changes and `articles` is read from revision B. Same pathname, different meanings. **Required:** one coordinated attempt, or qualified equal-revision replay. Matching filename/mtime alone is not evidence of equivalence.

## CE-03 — Fast branch vs stopped branch

One branch consumes 50 million rows quickly; another branch waits to sort all records. An unbounded broadcast fills memory. **Required:** coordinated backpressure, finite spool or replay; never drop rows.

## CE-04 — Selected branch reaches EOF but source has a malformed tail

`settings` is obtained from the first object member; malformed JSON follows later. A naïve router certifies settings early. **Required:** whole-source terminal decoding when that coverage was requested; all branch results remain provisional until receipt.

## CE-05 — Duplicate selector identity

Two branches both request `/articles`. Router removes duplicates from the union and incorrectly routes to one subscriber. **Required:** minimal union parse is allowed, but per-branch multiplicity of assignments is retained; each receives its own view.

## CE-06 — Source location confused with selected view offset

Pricing branch selects original rows 500–999, making its first logical element index 0. If its Content Entry ID is derived from compacted index, refresh/insertion corrupts identity. **Required:** independent typed original locator, never a position-derived durable ID.

## CE-07 — Selector drift under an optimizer

Compiler sees `project: *` yet decides to prune all but `id,title` because the target schema currently mentions only those. Additional properties are valid and should remain. **Required:** optimization must prove equivalence to unoptimized mapping; dynamic/wildcard reads force broad selection.

## CE-08 — Incompatible CSV interpretation

One branch treats line 1 as headers; another treats it as data. Sharing a single parsed-record stream changes at least one branch's JSON. **Required:** incompatible projection groups with a bounded raw capture or qualified reread; otherwise fail.

## CE-09 — Missing JSON Pointer treated as JSON null

`/authors` is absent; selector returns null and schema inference accepts it. **Required:** distinguish missing/selection failure from explicit source `null`, and fail if selection was required.

## CE-10 — Spool silently truncates

A branch queue reaches its cap; fallback evicts oldest units. **Required:** producer backpressure or terminal quota error; no lossy fallback.

## CE-11 — Branch completes but its sibling fails schema qualification

`siteSettings` passes, `articles` has duplicate `id`. A naïve partial commit updates settings but leaves old articles. **Required:** one generation barrier; zero new visible targets on failure.

## CE-12 — Source schema constrains source root but is applied to extracted target

A root document schema is used as if it governed `/articles` standalone. **Required:** target-specific authored or inferred schema independent of source projection; source-schema checks are optional separate operations.

## CE-13 — Two sources share a revision label but not content

A remote provider returns the same weak ETag across changed page bytes. Replay marks content equal from label alone. **Required:** evidence sufficient for declared equality; no false upgrade of snapshot consistency.

## CE-14 — Named F-01 origin leaks across branches

`publicPosts` requested `origin.fileStem`; `internalAnalysis` didn't. A broadcast wrapper injects all origin facts into both. **Required:** branch-scoped allowlisted origin binding and no source JSON modification.

## CE-15 — Cross-source join confused with shared-source fanout

A branch needs `posts.csv` AND `authors.json`. Planner assumes both are one shared physical stream. **Required:** separate qualified attempts and explicit named transform inputs; multi-source dependency/consistency semantics in F-03/F-05.

## CE-16 — Empty branch wrongly treated as absent branch

A branch selects a valid empty array. A router that equates zero routed items with missing selector fails or omits receipt. **Required:** explicit branch selection existence and root shape separate from item count; `[]` valid for records.
