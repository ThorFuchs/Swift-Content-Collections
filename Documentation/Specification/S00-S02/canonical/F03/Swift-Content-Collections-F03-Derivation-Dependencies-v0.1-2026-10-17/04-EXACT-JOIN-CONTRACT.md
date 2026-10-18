# F-03 — Exact Cross-Source Joins

## 1. One engine

A join is a JSON-to-JSON content transformation with explicit named Source JSON inputs (`posts`, `authors`, optionally F-01 `origin`). **JSONTransform owns actual join evaluation, filtering, key extraction, projection and output cardinality.** The Content compiler owns plan admission, predeclared inputs, optional typed cardinality/match policies, resource limits, dependency evidence and downstream qualification. This is not a second join evaluator.

## 2. Join plan contract

For a post with `authorId="ada"` and authors keyed by `id`, the developer states:

- left/right producer identities and their completion/consistency obligations;
- key selectors with exact type/collation/Unicode semantics; default **exact JSON equality**, no string-number coercion;
- cardinality constraints: `manyToOne` for many posts → one author; `oneToOne`, `oneToMany` and unconstrained joins only when explicitly admitted;
- missing/null handling as *distinct states*; match policy (`required`, `optional`, `dropUnmatched`) is authored, not inferred;
- duplicate right-key handling: fail for a `manyToOne`/`oneToOne` declaration; no last-write-wins;
- permitted output shape and output sort order; tie-break rules must be deterministic;
- bounded index/staging/spill budget and conservative fallback if dependencies cannot be established precisely;
- contribution provenance: at least left and matched right source-record origins, not purported per-field lineage.

## 3. Example

```
posts Source JSON = [{id:"a1", authorId:"ada", title:"Time"}, ...]
authors Source JSON = [{id:"ada", name:"Ada"}, ...]

Authored join: posts[*].authorId == authors[*].id
  cardinality = manyToOne
  missing = error
  result = {id, authorId, title, authorName: match.name}

Materialized articles JSON = [{"id":"a1","authorId":"ada","title":"Time","authorName":"Ada"}]
```

`authorName` is **newly materialized target data** and must pass the article target schema. Separately, the semantic `authorId` relationship may remain a validated ID-valued reference. A reference-only view would not copy `authorName`.

## 4. Tricky cases

- `"00123"` vs `123`: not equal under strict exact semantics unless developer performs an explicit JSONTransform conversion. Conversions and loss/overflow behavior must be qualified.
- A missing left `authorId` is not JSON null and not a falsey empty string; plan handles each explicitly.
- Author key appears twice: right-side uniqueness/cardinality violation, even if both copies have identical payloads.
- Two source revisions arrive from different API pages: a successful join says *nothing* about snapshot consistency; F-05 controls allowed consistency grade.
- A join that needs future right-side values may require completing/indexing the right side or staging left rows; never assume arrival order implies right-side completeness.
- A late malformed source record, after all needed join outputs have been produced, aborts whole-source-verified generation.
- Input cardinality can expand dramatically; the plan must reject/limit pathological `N×M` joins, not promise constant memory.

## 5. Incremental dependency semantics

For `manyToOne`, a row `post(a1)` depends on its own source record **and** on key lookup `authors[id="ada"]`. That lookup dependency must be invalidated when the author is inserted, deleted, changed or when the right-index keyspace changes in an unprovable way. A missing optional author creates a **negative dependency** on that key. Global right-uniqueness is also a keyspace property; inserting a duplicate right key can invalidate an otherwise unchanged join.

A join predicate that performs arbitrary dynamic traversal may have only conservative collection-global dependencies; narrower claims require runtime-evidenced sound read-sets from a qualified transform.
