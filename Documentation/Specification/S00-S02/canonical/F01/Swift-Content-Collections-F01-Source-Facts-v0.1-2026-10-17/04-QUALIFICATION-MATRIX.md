# F-01 — Qualification Matrix

The following are **proposed acceptance scenarios**, not executed Swift Content Collections integration tests. P01–P08 have a small Python *model oracle* in `proof/verify_model.py` to check the illustrated fixture facts; the rest require public Swift 6.4/Swift-JSON integrations and platform-specific providers.

| ID | Scenario | Required result | Gate |
|---|---|---|---|
| F01-P01 | Markdown source and origin separate | `data` has no synthesized `slug`, `id`, `origin` | Model oracle |
| F01-P02 | Explicitly admitted safe fact input | `origin.logicalRelativePath` and `origin.fileStem` available as named JSON input | Model oracle |
| F01-P03 | No implicit source metadata access | Without `origin` binding, source path is unavailable to JSONTransform | Model oracle |
| F01-P04 | Identity from qualified origin | Source path independently indexes a target record; no `id` auto-inserted | Model oracle |
| F01-P05 | Filename-stem collision | Two `intro.md` in different directories have different path identities but equal stems | Model oracle |
| F01-P06 | Namespace collision | Source JSON field `origin` does not replace dedicated origin binding | Model oracle |
| F01-P07 | Unsupported facts prohibited | In-memory JSON path request has explicit failure, not fabricated empty path | Model oracle |
| F01-P08 | Keyed JSON keys are data | Author map key can become ID without provenance binding | Model oracle |
| F01-P09 | Host denied path publication | Source can be read, metadata-as-content binding rejected | Swift host gate |
| F01-P10 | Root-relative confinement | Symlink traversal or path escape cannot manufacture allowed metadata | Provider security |
| F01-P11 | Redaction | Raw URL query, absolute physical path, headers and secrets never automatically exposed | Provider/binder review |
| F01-P12 | Path rename, unchanged content | Source-derived ID and slug dependencies are invalidated | Dependency integration |
| F01-P13 | Path policy and Unicode/case | No accidental canonicalization or collision, cross-OS profile consistent | Apple/Linux/WASI qualification |
| F01-P14 | Source row ordinal | Positional facts not accepted as durable identity without explicit weaker contract | Identity gate |
| F01-P15 | Multiple entries per file | Path-only ID collision rejected; composite identity authorized only if qualified | Semantic gate |
| F01-P16 | Unrequested provenance | No retention or projection of arbitrary fact dictionary in transform frame | Metered binder |
| F01-P17 | Cancellation/late error | Provisional fact binding never yields a sealed generation on failed source | Source-to-seal test |
| F01-P18 | Selected-scope coverage | Binding metadata does not elevate partial source coverage | Source receipt integration |
| F01-P19 | Source data `origin` field exists | Content member `data.origin` remains distinct from `origin` binding | JSONTransform external consumer |
| F01-P20 | Large streaming folder | Binder consumes one source unit at a time; bounded peak fact retention | Resource benchmark |
| F01-P21 | Source path used for slug | Target schema sees the transformed JSON field; source schema remains untouched | Target schema integration |
| F01-P22 | Cache key correctness | Changing identity or origin field invalidates downstream entries/views | Generation refresh integration |
| F01-P23 | Unknown projection field | Compile-time/profile error where profile capability is known | Plan compiler |
| F01-P24 | Source attempt/lineage precision | Distinguish logical source ID and observed attempt; no fabricated offsets | Provenance test |
| F01-P25 | Global transform needing multiple inputs | Input binding alone does not claim fan-out or join correctness | F-02/F-03 deferred proof |
| F01-P26 | Origin field missing at runtime | Typed error, no null or fabricated default, previous generation unaffected | Full integration |

## Acceptance requirements

The F-01 public capability is ready for implementation acceptance only after:

1. At least one file-backed `ContentSourceRecord` carries exact JSON and private provenance separately through an actual pull session.
2. A host-authorized explicit fact binding reaches **the public** `JSONTransform` product without private CLI imports, an ambient filesystem access route, or an independently implemented transformation engine.
3. One records collection uses path provenance solely for identity; another opts into path-to-slug as content; both produce expected exact JSON and descriptor behavior.
4. The metadata binder has a total and visible finite-resource budget; cancellation, source failure and missing fact errors abort without publication.
5. Root confinement, secret redaction, path canonicalization, collision and rename behavior are covered on qualified targets.
6. Actual runtime/Swift tests are distinguished from illustrative Python model checks.

**Scope limit:** passing F-01 does not claim global fan-out/replay, joins, inheritance, empty-schema strength or remote transactional consistency.
