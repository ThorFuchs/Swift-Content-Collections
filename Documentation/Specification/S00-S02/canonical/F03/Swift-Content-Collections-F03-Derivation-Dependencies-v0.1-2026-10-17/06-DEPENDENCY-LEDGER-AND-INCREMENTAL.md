# F-03 — Dependency Ledger, Incremental Invalidation, and Cache Proofs

## 1. Dependency graph != content graph

The compiler owns a versioned **directed acyclic graph of build operations** (producers, inputs and derived artifacts). This describes recomputation, not domain objects. Its nodes include source scope revisions, admitted projection profiles/selectors, origin fact bindings, JSONTransform programs, materialized targets, target schema versions, indexes, views, representations, and generation barriers. Content references may be cyclic; evaluation cycles are rejected.

## 2. Conservative correctness rule

**If a planned or observed dependency cannot be proven more narrowly, the compiler MUST register a conservative enclosing dependency.** A cache hit is justified only if every input/evidence dimension relevant to the reused artifact is demonstrably equivalent, not merely because a source filename or observed bytes appear unchanged.

Reuse never bypasses an unfulfilled current generation source-consistency or completion obligation (F-05). Reusing a prior output with a matching digest does not upgrade new source evidence or imply that earlier remote data was a transactionally coherent snapshot.

## 3. Dependency categories

| Dependency | Example | Required invalidation trigger |
|---|---|---|
| Exact source record | `posts/a.md` | Changed/deleted/renamed content or relevant source facts |
| Source-origin fact | `origin.fileStem` | Rename/path-policy/authorization change, even when content bytes don't change |
| Present ancestor metadata | `docs/.meta.yml` | Changed/deleted metadata affecting a descendant |
| **Potential ancestor metadata** | Directory scope containing possible `.meta.yml` | New applicable file appears; negative dependency |
| Exact key lookup | `authors[id="ada"]` | Any insert/update/delete affecting that key; uniqueness policy change |
| **Absent key lookup** | `authors[id="nobody"]` absent | Future insertion of that key; negative dependency |
| Collection membership census | All posts eligible for `recent` | Insert/delete/changes to membership predicate or ordering keys |
| Schema/descriptor revision | `articles` schema policy v3 | Explicit schema change, inference acceptance/evolution, applicable descriptor change |
| Transform/selection version | AST/plan bytecode and semantics | New transform, selection or engine version altering observable results |
| Representation policy | Markdown HTML producer version, sanitization context | Producer/format/config/policy changes |
| Host auth/coverage | Host-approved origins and source/consistency scope | Scope changes, fact authorization revocation, current-generation receipt changes |

An observed result's **positive lineage** is not sufficient to infer a complete read-set. In particular, negative dependencies and predicates over an open universe require closure/census evidence.

## 4. Minimal sound invalidation procedure

1. Collect source/projection/plan/schema/policy changes and changed/removed/added keyspace facts.
2. Mark every directly dependent artifact dirty, including keyspace and absence watchers.
3. Propagate dirtiness through reverse DAG edges to a fixed point.
4. Recompute dirty artifacts in a qualified acyclic topological order under the F-02 budgets/scheduler.
5. Reuse non-dirty artifacts only when their dependency fingerprints, authorization context, artifact version, needed source receipts, and representation policies satisfy the declared equivalence check.
6. Establish a complete new generation; do not publish reused and recomputed artifacts as a partly settled result.

A simple whole-collection dependency is a sound fallback when exact key/member reads cannot be justified; it may be slower, but does not undermine correctness.

## 5. Content addressing and cache identity

Prefer a **typed semantic fingerprint** rather than naive `hash(JSON.stringify(...))`. At minimum, qualified comparison includes an algorithm/version tag, source scope/version or fully verified bytes, projection profile/selector, named F-01 fact binding profile, transform plan and engine semantic version, target schema and inference policy, qualification and representation policy, dependency evidence, and host-authority domain. Never include raw secrets in cache keys; use scoped authorization tokens/fingerprints with isolation. A cache key match does not itself confer extra authority to read a source or leak prior data.

For exact numerical values, JSON canonicalization must preserve Swift-JSON's exact-number semantics. Source object insertion ordering, array ordering, duplicate-key strictness and selection coordinates must not be conflated. Equality/identity choices for cache keys require a dedicated implementation qualification.

## 6. Three demonstrations

**Ancestor insertion**: `docs/guide/start.md` previously inherited only `docs/.meta.yml`. Creating `docs/guide/.meta.yml` must invalidate it even though the new file had no positive dependency before. This needs a scope/census watcher.

**Absent author inserted**: An optional `authorId="ada"` may have produced `authorName:null` when `ada` was absent. Adding `authors[ada]` must invalidate the existing article and potentially its schema/representation; an absence-key watcher enables it.

**New post enters `recent`**: A view containing only old IDs is insufficient: an entirely new dated post can outrank every old item. A population/predicate dependency must trigger reevaluation.

## 7. First-release policy

Support conservative whole-producer and exact record/key dependencies first. Treat automatic fine-grained dependency discovery inside arbitrary JSONTransform expressions as a later qualified optimization. If an optimization cannot prove equivalence to an unoptimized complete rebuild, it is ineligible for production.

Suggested property test: build G0; apply one change; compute incremental G1 and from-scratch G1′ with identical source/plan evidence; compare all owning canonical JSON roots, schema revisions, identity indexes, view membership/order, qualified representations and generation receipts. A source change that produces no observable content change may safely cause extra work; missing necessary work is forbidden.
