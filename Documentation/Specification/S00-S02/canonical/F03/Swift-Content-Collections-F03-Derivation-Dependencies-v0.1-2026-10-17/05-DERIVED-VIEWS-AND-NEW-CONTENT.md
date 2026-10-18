# F-03 — Derived Views vs Derived New Content

## 1. Definitions

**Reference-only view:** An ordered, finite selection of immutable, already schema-qualified **identified entries** from a sealed candidate graph. The view stores stable entry references and an order; it **does not copy, mutate or enlarge** owning content JSON. Example: `recentPosts`, `categoryResearch`, `navigationPostOrder`. It requires qualified IDs, membership evaluation and deterministic sort/ties.

**Derived new content:** A newly constructed JSON record/document, or any transformation that changes fields, emits a summary/aggregation record or reinterprets a source. It becomes a newly named owning `document` or `records` target and needs **its own target schema**, identity policy (if any), semantic checks and generation proof.

**Plain query:** A host/runtime may query a sealed collection with JSONTransform; that is not a stored derived view unless declared during compilation, versioned and sealed. This keeps runtime output projections separate from compilation truth.

## 2. Blog example

Owning `posts` records (identified by durable `id`) are schema-qualified. A `recentPosts` view filters published entries and sorts by declared date descending, with `id` as stable tie-break. Output is conceptually `[(posts,"p3"), (posts,"p1")]`. A `category/research` view similarly selects entries whose qualified categories include `research`.

The publisher may create HTML from those entries. Page HTML files, URL collisions, and template execution do not belong to the Content Collection itself.

A different operation, `authorProfiles`, might aggregate post counts or concatenate excerpts; this **changes JSON content** and therefore is not a reference-only view. It must be materialized as an independent document or records root and validated or inferred under that target's schema.

## 3. Views over anonymous records

A `records` root need not have a durable entry identity (UC-01). For an anonymous CSV table, exposing a sort/filter of records can be done by JSONTransform as new target JSON. In a single immutable generation, a *temporary* positional view may be admissible, but it **must not** masquerade as cross-generation stable entry references. We recommend v0.1 persistent compiled views only over identified records.

## 4. Descriptor and representation obligations

A view references the original entry and its shared effective descriptor; it does not re-infer or copy a schema. A new derived record instead has its own applicable descriptor governed by its target schema. A body representation must be declared and prepared under its own context policy; selecting an existing qualified entry does not automatically convert Markdown to trusted HTML. Derived view order may depend on a prepared title, but that prerequisite is explicitly represented in the stage DAG.

## 5. Invalidation and absence

Views depend on (a) currently referenced entries, (b) the population from which selection was made, including future possible matches, (c) the filter and sort plan versions, (d) relevant schema/descriptor and representation facts, if used. If a new post enters the corpus, a `latest` view must update even though the post was not a previous member. Therefore **recording only positive view members is unsound**; a qualified membership/keyspace dependency or a conservative whole-collection invalidation is mandatory.

Deleting an entry invalidates every referencing view, and its identity must not be silently reassigned to another record. Duplicate IDs fail semantic qualification, not last-wins.
