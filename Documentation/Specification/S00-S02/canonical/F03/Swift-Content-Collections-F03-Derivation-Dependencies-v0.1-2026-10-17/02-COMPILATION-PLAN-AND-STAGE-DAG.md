# F-03 — Declarative Compilation Plan and Stage DAG

## 1. Static plan admission

Before opening any source, the compiler shall resolve every named source/projection branch (F-02), target collection, declared join/inheritance/view, use of F-01 origin facts, qualified representation producer, target-schema strategy and possible dependency scope. The result is an **immutable compilation plan** with static producer/consumer stage edges and resource budgets.

The plan must reject: duplicate target names; unknown references; implicit dynamic source discovery; unsupported input-capability profiles; unjustified source fact exposure; ambiguous same-priority overlay conflicts; circular derived-target stage dependencies; and bounded-resource plans known to be impossible.

Conditional materialization is allowed when the potential source/target set and invalidation scopes are declared up front. A branch's runtime absence is not permission to fetch a new undeclared source or quietly expand a host grant.

## 2. Logical unit types (not Swift classes yet)

| Unit | Scope | Example | Readiness requirement |
|---|---|---|---|
| Source scope | Source attempt/projection profile | `docs/**/*.md` | Qualified selection + source receipt |
| Input fact | Aligned source record | `origin.logicalRelativePath` | F-01 allowlist/grant + stable locator |
| Prepared input | Collection or record | Effective metadata layer stack | All matching metadata inputs admitted |
| Target record/document | Record-local or target-global | Article after join | Required inputs finished (or qualified stable indexes available) |
| Target schema | Target-wide | Inferred articles schema | Materialized target corpus complete for inference |
| Entry index | Target-wide | `posts` by stable ID | Candidate target schema and ID checks |
| Semantic reference | Record/target-wide | `post.authorId -> authors` | Target index complete and referential policy checked |
| Derived view | Qualified inputs and membership universe | Category `research` entries | Predicate scope, ordering and referenced IDs qualified |
| Derived *new* content | New materialization | Author profile summary | Own materialized target root and schema qualification |
| Representation | Value/entry target | Qualified Markdown-to-HTML | Declared producer context + upstream content ready |
| Seal | Generation-wide | Generation G42 | Every required stage/source/policy receipt successful |

## 3. Dependency graph example

```
source: docs root ─┬─> document source JSON ──┐
                   └─> .meta.yml source JSON ──┼─> metadata overlay -> posts target JSON
source: authors.json ------------------------->│                  │
                              join plan ------>│                  ├─> posts schema / IDs
                                               │                  ├─> references to authors
                                               │                  ├─> recent-posts view
                                               │                  └─> required body representations
schema: authored/frozen or inferred -------------------------------> final qualification
all required receipts --------------------------------------------> generation seal
```

This dependency DAG is a **build graph**, not persistent domain content. A cyclic domain reference (A cites B, B cites A) is representable with IDs and can be validated without recursively expanding it. A cycle `target A materialization reads qualified B; target B materialization reads qualified A` is an unresolvable build dependency unless the developer explicitly introduces a separately specified fixed-point mechanism (not included in v0.1).

## 4. Barrier classification

- **Local**: Parse one Markdown front matter; compute one record's effective metadata with already known ancestors; map one CSV row. Candidate values can stream downstream.
- **Keyspace/index barrier**: Validate unique IDs; create complete author lookup; prove an optional join key is absent; determine category-view membership.
- **Whole-target barrier**: global sort, dedup, grouping, inferred schema, all-target verification and published target order.
- **Generation barrier**: complete all source receipts, target/semantic/representation receipts, and F-05 publication policy.

Producer tasks may execute concurrently when their dependencies are ready; outputs are not eligible for final activation until the generation barrier. A task's readiness does not imply its source-coverage or consistency receipts are adequate.

## 5. Termination and finite execution

A schedule must guarantee: no automatic unbounded queues; cancellation propagation from the first terminal fault; no awaited dependency cycle; budgets for sort/join/index/closure fan-out; deterministic tie-breaking; staged outputs not confused with sealed outputs; reference validation after required identities are settled.

Implementation profiles may choose bounded spill or verified source replay from F-02. If a source cannot be replayed at a verified revision, the compiler must stage its required data or refuse a plan exceeding available memory/storage budgets.

## 6. Output receipts

A stage receipt (proposed) includes: stage identity/version, input dependency fingerprint(s) and observation coverage, output artifact identity and shape, exact budget/statistics envelope, completion/abort state, and any conservative-invalidation claims. It does **not** invent field-level lineage absent evidence.
