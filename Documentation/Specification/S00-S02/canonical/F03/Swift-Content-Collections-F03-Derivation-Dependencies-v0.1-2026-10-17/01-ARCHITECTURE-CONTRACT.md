# F-03 — Architecture Contract

**Proposed logical contract.** Input: F-02 branch-specific source JSON plus optional, host-authorized F-01 facts. Output: target JSON roots, qualified reference-only views, and a complete dependency/evidence record allowing safe generation refresh.

## 1. The decision

**Derived content is a compilation concern, not a new source adapter, another query evaluator, or another Content Collection topology.** There remain exactly two authored owning roots:

- `document`: one canonical exact JSON value, potentially an arbitrarily nested tree.
- `records`: one canonical exact JSON array of record objects, with optional declared durable identity index.

Graph relationships between records are represented by ID-valued data and optional validated semantic references. The compiler's own dependency DAG manages *when* operations may run and *what* a change invalidates; it is never exposed as a third Content Collection topology.

## 2. Three disjoint kinds of derivation

| Kind | Inputs | Processing authority | Result | Schema implication |
|---|---|---|---|---|
| **Input construction** (e.g. ancestor metadata) | Source JSON + optional admitted source facts | Plan resolution and named JSON input binding; **JSONTransform** performs content merging/mapping | Unqualified target JSON | Target schema still to compile/validate/synthesize |
| **Structural derivation** (e.g. articles × authors) | Named JSON streams and planned indexes | **JSONTransform** with explicit cardinality/failure policy | Unqualified target JSON, 0/1/N outputs | Derived target needs its own target schema |
| **Reference-only view** (e.g. recent posts) | Qualified, identified entries | Compiler evaluates declared view plan (using shared JSONTransform selection/sort semantics where applicable) | Ordered identity references to existing qualified entries, **not copies** | Does not construct new content or expand the owning root |

An operation that alters fields, combines records into new records or synthesizes a document is *not* a reference-only view. It constructs new target JSON and therefore must be qualified as new content.

## 3. Laws to preserve

1. Format adapters stop at qualified source-format-to-JSON projections and native pruning. Inheritance, join and title fallbacks do not live in adapters.
2. A materialization or derived-content plan is authored before source acquisition; it declares input and possible dependency scopes. Runtime-observed fine-grained dependencies may narrow these scopes only with a sound proof.
3. All general-purpose filtering, mapping, joins, grouping, sorting and merge of source JSON is executed by **the one** JSONTransform authority, subject to a qualified public API. The compiler contributes typed plans, binding/scheduling, receipts and content semantics, **not a competing interpreter**.
4. F-01 source facts are not automatically source data; paths/origin must be explicitly admitted as read-only JSON inputs when content fields need them. Provenance-based identity remains separate.
5. F-02 fanout's branch selectors and semantic decoder profiles remain independent. All derived target consumers must participate in the pre-open plan, whether they need direct source inputs or already-qualified collections.
6. Dependency edges describe source values, possible absences/keyspaces, origin facts, schema versions, transform versions, other qualified targets, representation producers and policy versions. Unknown dependencies cause conservative invalidation.
7. A content reference to a record may be cyclic; a **compiler evaluation dependency cycle** is rejected before opening sources unless its semantics are independently formalized (not in v0.1).
8. First-fault/failed-qualification aborts the new generation. Reusable old sealed objects are immutable and must remain published if candidate creation fails.
9. Schema authority remains **target-only mandatory**. An inferred schema records observed target structure, rather than independently validating correctness. An authored/frozen schema validates it. F-04 defines required inference strength; F-05 defines source-consistency/publication acceptance.
10. Any view using non-durable positions can be scoped only to a specific immutable generation. A stable cross-generation reference view requires declared stable record identities.

## 4. Staged boundaries

```
Plan / host grants / static dependency declarations
  -> F01/F02 acquired branch views + named inputs
  -> pre-target derived input construction [JSONTransform]
  -> target materialization and cross-source joins [JSONTransform]
  -> target schema establishment (authored/frozen or synthesized) and qualification
  -> stable identity and semantic reference checks
  -> derived views (ordered identity references) / derived content targets [requalified]
  -> required representation producers (versioned, context-qualified)
  -> final generation evidence barrier and activation [F05 policy]
```

The diagram is an obligation ordering, not a mandate for eager in-memory materialization. Per-record streaming can be pipelined; joins, schema inference, sorting, global membership and representation tasks may force explicit finite stage barriers.

## 5. What is *not* claimed

- No guarantee that existing Swift-JSON 1.7.0 `JSONTransform` already has the public multi-input, cardinality, join, merge or incremental observation API; it is being developed in another train.
- No default resolution to static-site URL routing, navigation HTML, template execution, dynamic data sources or publisher-side mutations.
- No proof of constant memory, exact dependency discovery for arbitrary programs, transactional source snapshots, cross-platform implementation or conflict-free parallel scheduling.

**Provisional outcome:** One logical JSON materialization engine plus a sound dependency coordinator can express UC-06/07/09 without requiring a graph-shaped Content Collection or a second transformation language. Specific operators and soundness gates remain implementation-open.
