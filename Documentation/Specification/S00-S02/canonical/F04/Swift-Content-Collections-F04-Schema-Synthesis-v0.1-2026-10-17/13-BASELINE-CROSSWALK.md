# F-04 — Crosswalk to Previous Decisions

This chapter **refines** the already-agreed source-to-seal decomposition; it does not replace F-01/F-02/F-03 or the Source Acquisition Constitution.

| Earlier architecture element | F-04 interpretation | Compatibility |
|---|---|---|
| Acquisition Constitution: provider/format/extractor evidence and mandatory compiled target schema | Format/source hints do not own target schema. Only compiled **target** contract qualifies materialized content | Preserved |
| Streaming Source JSON projection and native selection | Schema synthesis observes only the post-selection, post-transform target; does not infer from preselection source | Preserved |
| Developer-authored materialization: `document` or `records` | These modes impose root obligations before inference and distinguish same-shaped JSON inputs with different semantics | Preserved |
| F-01 source facts and path-derived identity | Source origins may inform the materialization when admitted; they never silently add schema constraints or normal content fields | Preserved |
| F-02 branch isolation and one source to many targets | Each target has its own schema authority even when sharing a qualified input source and parser receipt | Preserved |
| F-03 inferred-target schema obligation (SCC-F03-007) | New derived owning JSON targets require a new compiled schema; existing views of IDs do not become owning content | Preserved |
| F-03 schema/policy dependency fingerprint (SCC-F03-012) | Freeze revision, schema strategy/profile, declaration versions and selection/transform plan matter to cache identity | Made concrete |
| F-03 barrier honesty (SCC-F03-013) | Inference summary may stream, but first-run target-integrity check can require qualified staging/replay | Made concrete |
| F-03 O13: schema version invalidation | Schema change invalidates dependent validation and effective descriptor evidence | Partially resolved; implementation pending |
| F-05 upcoming coverage, consistency, and sealing | Schema inference does not assert completeness of original source or atomic external publication; F05 decides acceptance/activation | Explicit handoff |

## Known divergences from earlier sketches

1. Some early discussion referred to a generic inferred schema that could freely add `required` from universal observation. F-04 deliberately chooses a **conservative versioned default** instead and makes observed-requiredness opt-in.
2. Early architecture could be read as implying “schema inferred from the data validates the source.” F-04 explicitly says first bootstrap self-validation is an **integrity check on synthesis**, not independently authored conformance and not a check on original unmaterialized source.
3. The effective descriptor need is more precise: raw schema declaration inspection cannot be substituted for instance-applicable annotation resolution, especially in conditional/variant schemas.
4. An inferred, frozen empty-corpus schema can have extremely weak field constraints. It is a valid result, with a required evidence-strength disclosure and optional stricter publication policy.

None of these refinements introduces a competing query language, third Content Collection topology, source-specific target schema or mandatory source-schema validation.
