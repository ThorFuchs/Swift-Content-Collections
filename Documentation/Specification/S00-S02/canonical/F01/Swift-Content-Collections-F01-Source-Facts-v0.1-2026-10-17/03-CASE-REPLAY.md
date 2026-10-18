# F-01 — Replay Against the Existing 13-Case Atlas

We are resolving only the source-facts seam, not claiming the entire case passes.

| Case | Where origin/facts enter | F-01 result |
|---|---|---|
| UC-01 CSV anonymous rows | Row locator remains diagnostic and optional | No injected row ID; ordinary data unchanged |
| UC-02 CSV SKU | SKU is already in Source JSON | Identity uses content field; no facts binding required |
| UC-03 Keyed authors JSON | JSON object keys are *source data*, not path provenance | Preserve keys via JSONTransform's key-aware enumeration; no source facts binding |
| UC-04 YAML/TOML singleton | No path output required | Source JSON root preserves format projection; facts stay evidence |
| UC-05 Markdown posts | File-relative logical path supplies external ID; optional stem supplies materialized `slug` | Core F-01 resolved, assuming qualified filesystem path profile |
| UC-06 Docs metadata inheritance | Document logical paths identify paths and hierarchy; `.meta.yml` itself is another Source JSON | Path binding available, but inheritance computation/invalidation is F-03 |
| UC-07 Blog authors/tags | Post origin supports ID, path/slug derived field only if authored | Relationship qualification outside F-01 |
| UC-08 Nested JSON fan-out | JSON Pointer can locate contributing subtree | Consumer coordination and replay remain F-02 |
| UC-09 CSV + Markdown + JSON joins | Explicit provenance may identify contributing source records | Join/cardinality and lineage completion remain F-02/F-03 |
| UC-10 Complex authored-schema JSON | Source metadata not requested | Identity projection and target authored validation unaffected |
| UC-11 Remote paginated catalog | Page/origin facts remain qualified evidence | Raw signed URL not exposed; snapshot strength remains F-05 |
| UC-12 Empty corpus | No source records to bind | Origin cannot conjure a schema for nonexistent records; remains F-04 |
| UC-13 XML mixed-content | XML source element paths are *format data* when projected into JSON; byte offsets are provenance | Distinct channels preserve document order and diagnostics |

## A. UC-05 illustrative execution

1. Adapter emits `data={"frontMatter":{"title":"Research"},"body":"# Research\\n"}` and a typed origin with authorized logical path `posts/research.md`.
2. The compiler independently establishes an entry ID `posts/research.md` because the authored identity policy requests that qualified path fact.
3. If the developer requests `slug` in content, the host authorizes `filesystem-path-v1.fileStem` and the binder exposes `origin={"logicalRelativePath":"posts/research.md","fileStem":"research"}`.
4. JSONTransform maps title and body from `data`, and slug from `origin`, producing `{"title":"Research","slug":"research","body":"# Research\\n"}`.
5. Source completion, target-schema path, uniqueness, required representations and generation sealing proceed without changing Source JSON.

If one file produces two posts, the same path alone is *not* an eligible unique identity for both. An explicitly declared content key, qualified document section identifier or composite policy is required.

## B. UC-03 counterexample

`{"ada":{"name":"Ada"}}` is JSON with `ada` a property key. The correct operation is generic object-member enumeration inside JSONTransform, producing `[{"id":"ada","name":"Ada"}]`. There is no reason to ask a file adapter for an origin `objectKey` or inject a special schema hint.

## C. UC-06 depends on F-03

A directory hierarchy may look like `docs/.meta.yml`, `docs/guide/.meta.yml`, `docs/guide/page.md`. Source facts tell us `guide/page.md` is beneath `guide/`; however, deciding which ancestor metadata applies, its precedence, and the impacted dependency set is *not* a source-format projection or an input-binding operation. It is a declared materialization/derivation step using the one JSON transformation engine and a separate dependency coordinator. F-01 only supplies the safe path facts.

## D. Two independent changes in one source path rename

A rename `posts/research.md` -> `posts/revised.md` leaves Markdown data unchanged. It may nevertheless change the entry's external ID (identity policy), target `slug` (if projected) and reverse references. Any digest-based cache that keys only on content bytes is unsound for this plan.
