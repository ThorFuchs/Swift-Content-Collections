# F-03 — Thirteen-Case Replay

Original UC-01…UC-12 are preserved from the earlier source-to-seal atlas. UC-13 is the explicit XML mixed-content adversary added in that stress test. This document asks only what F-03 adds; it does not re-prove F-01/F-02/F-04/F-05.

| ID | Source-to-target sketch | F-03 dependency/derivation requirement | Proposed result | Residual issue |
|---|---|---|---|---|
| UC-01 | CSV table → anonymous records | No derived metadata or join; content root depends on CSV selector/profile | No extra F-03 machinery | F-04 inference strength on empty corpus |
| UC-02 | CSV products → indexed records | Optional derived sort/view over stable SKUs; SKU identity changes invalidate views | Index and view dependencies sound | Exact index implementation |
| UC-03 | Keyed authors JSON → records | Source-object key enumeration is JSONTransform; dependencies on source keyspace | No metadata-specific engine | Public transform key enumeration qualification |
| UC-04 | TOML/YAML config → singleton document | Config inputs may be layered only when explicitly declared | Deterministic JSON overlay | Native type projection stays F-01/adapter concern |
| UC-05 | Markdown folder → posts | Path-derived ID and heading/title producer; later views | Origin/title producer changes recorded | Versioned Markdown heading producer |
| **UC-06** | Markdown docs + ancestor `.meta.yml` → documents + navigation view | Ordered ancestor scopes, missing-file watchers, effective metadata, title precedence, navigation-stage ordering | **Core F-03 pass, logical** | Exact JSONTransform merge semantics and metadata scope API unqualified |
| **UC-07** | Posts + `.authors.yml` → post/author collections + archive views | Strict author references, latest/category membership census, ordering, optional post-author join | **Core F-03 pass, logical** | View and reference stage API qualification |
| UC-08 | Nested JSON → site, authors, articles | F-02 branch plans; article→author key relations; view references | One source with several independently qualified targets | Public fanout router F-02 |
| **UC-09** | CSV metadata + Markdown bodies + JSON authors → joined articles | Many-to-one joins, bounded right indexes, source contribution ledger, multi-source refresh | **Core F-03 pass, logical** | F-05 multi-source consistency and public JSONTransform joins |
| UC-10 | Schema-qualified JSON → document | Identity transform, no derived stage unless explicitly requested | Do not add dependency complexity | Authored target schema conformance remains |
| UC-11 | Remote paginated catalog → records | Joining pages/aggregating output must track source coverage and keyspace change | Conservative collection-global dependencies | F-05 snapshot/selected-scope policy |
| UC-12 | Empty or evolved corpus → records | A zero-record view still depends on population census; later inserted row invalidates it | Empty view valid, negative membership tracked | F-04 inference quality/strength unresolved |
| UC-13 | XML mixed-content → document root | Ordered children remain content JSON; optional derived heading/representation policy | No graph topology required | XML projection fidelity unqualified |

## Cross-case adversaries

1. An unrelated file changes: do not invalidate an unaffected record if precise dependency proof exists; conservative over-invalidation is allowed.
2. A previously nonexistent closer `.meta.yml` appears: invalidate every page whose scope now includes it.
3. An optional missing author is subsequently inserted: invalidate that article's derived author field, even if its own post was unchanged.
4. A new post enters `latest`: invalidate view membership, even though it was never a prior view member.
5. Two concurrent targets both derive content from the same source: observe F-02 branch isolation and one completion barrier.
6. An article ↔ article reference cycle: represent as IDs; validation terminates. A derived stage dependency cycle: reject plan.
7. An anonymous row is reordered: do not persist a cross-generation reference by its old numeric index.
8. A derived summary emits a new record: it must have a fresh owning target and schema.
9. Any required source fails after useful derived records were produced: prior generation stays active.
10. A cross-source join with no verified snapshot guarantee: do not claim transactionally consistent source content.
