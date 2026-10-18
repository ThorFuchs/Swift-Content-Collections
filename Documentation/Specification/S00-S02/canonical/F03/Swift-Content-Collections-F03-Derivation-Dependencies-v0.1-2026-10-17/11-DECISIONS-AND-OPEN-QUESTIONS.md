# F-03 — Proposed Decisions and Open Questions

**Status:** 18 decisions proposed for logical adoption; implementation questions remain open. Nothing in this packet claims user ratification or Swift implementation.

## 1. Proposed constitutional rules

1. **SCC-F03-001 — One derivation language.** General structural transforms, joins, merges, selection, grouping and sorting are delegated to the qualified Swift-JSON `JSONTransform` API. Content Collections does not create a competing evaluator.
2. **SCC-F03-002 — Declared stage DAG.** All potential source, target, view and representation producers are statically declared and planned before opening sources. Compiler evaluation dependency cycles are rejected.
3. **SCC-F03-003 — No new collection topology.** Owning content roots remain `document` or `records`. The dependency DAG and content references do not introduce a general-purpose graph collection.
4. **SCC-F03-004 — Scope resolution is not mapping.** The compiler may resolve an ordered set of source JSON metadata layers using explicitly authorized F-01 origin facts; content merging is executed by JSONTransform.
5. **SCC-F03-005 — Explicit inheritance policy.** Scope matching, precedence, object/array behavior, equal-priority conflict and missing/null/deletion semantics must be declared or fixed by a versioned, documented profile.
6. **SCC-F03-006 — Exact join contract.** Cross-source joins use exact JSON key semantics by default, declared cardinality, unmatched policy, deterministic order and finite budgets. No implicit type coercion or last-write-wins.
7. **SCC-F03-007 — Output conformance after derivation.** Every new owning JSON target must receive its own compiled target schema. A derived record does not inherit validity by virtue of valid inputs.
8. **SCC-F03-008 — Strict views.** A sealed derived reference-only view contains ordered references to already-qualified identified entries, not copies or newly materialized records.
9. **SCC-F03-009 — Anonymous record limitation.** Durable cross-generation reference views require stable identities; positional references, if offered, are strictly generation-scoped.
10. **SCC-F03-010 — Negative dependencies.** Ledger records potential keyspace membership and absent input dependencies, not just values that contributed positively.
11. **SCC-F03-011 — Sound incremental fallback.** Unknown or dynamic read-sets require conservative whole-producer/collection invalidation; fine-grained reuse is allowed only with proof.
12. **SCC-F03-012 — Reproducible stage identity.** Transform/schema/profile/policy version and necessary source-coverage evidence participate in a stage's effective fingerprint; authorization boundaries cannot be bypassed through cache reuse.
13. **SCC-F03-013 — Barrier honesty.** Local operations may stream; global sort, join, index, inferred-schema and complete membership barriers require explicit finite staging/coordination where necessary.
14. **SCC-F03-014 — Determinism.** Materialization and derived views have declared output order/tie policy; ambiguous equal-priority metadata and duplicate join keys fail under the default strict profile.
15. **SCC-F03-015 — Evidence fidelity.** Output provenance identifies contributing sources/records and planned dependencies at supported granularity; field-level lineage is not claimed without runtime evidence.
16. **SCC-F03-016 — One generation barrier.** Failure of any required derivation/qualification leaves the previous active generation unchanged. Independent publication scopes must be separately authored.
17. **SCC-F03-017 — Source consistency is not inferred.** Successful join, cached outputs and completed derivation never upgrade F-05 upstream snapshot/verification claims.
18. **SCC-F03-018 — Representation policy ownership.** Prepared titles/bodies/HTML are explicit versioned inputs or outputs with correct stage order. Publisher-specific routing/template execution remains outside Content Collections.

## 2. Open implementation questions (14)

- **F03-O01:** Exact public `JSONTransform` join/overlay semantics and named, pull-driven multi-input API (Swift-JSON 1.7 train pending).
- **F03-O02:** How to express per-record ordered ancestor metadata layers as bounded JSON bindings without introducing a second merge evaluator.
- **F03-O03:** Content precedence when multiple metadata sources apply at same specificity; compatibility profiles vs one strict default.
- **F03-O04:** Authoritative JSON equality/hash/collation for join keys, numeric exactness, Unicode and null/missing semantics.
- **F03-O05:** Join indexing, hash-vs-sort strategies, fanout quota accounting and deterministic output order under parallel execution.
- **F03-O06:** Minimal static possible-read-set extraction from JSONTransform; evidence requirements for optional observed read-sets.
- **F03-O07:** Versioned negative watchers for scoped filesystem metadata, remote keyspaces and collection membership.
- **F03-O08:** Semantic cache fingerprint equality using Swift-JSON exact numbers and source object ordering; keying without exposing secrets.
- **F03-O09:** Cross-platform persistent, append-only, immutable reuse of stage artifacts; finite disk permissions and cleanup.
- **F03-O10:** Derived view public representation and extension points without establishing a third owning topology.
- **F03-O11:** How to stage prepared Markdown heading facts and navigation title precedence relative to schema/representations.
- **F03-O12:** Propagation of source-provenance contribution sets across joins/grouping without claiming unverifiable field lineage.
- **F03-O13:** How F-04 frozen/inferred-schema revisions invalidate derived targets and descriptors.
- **F03-O14:** How F-05 selected-source coverage, multi-source consistent snapshots and actual activation integrate with reused stages.

## 3. Suggested next gate

Run F-03 real integration later with 3 JSON input streams (docs + nested `.meta.yml` + authors): build posts target with exact JSONTransform and one `recentPosts` view; change a closer metadata file, add an author and insert a new post; compare clean rebuild vs incremental under source completion faults. Do not begin that implementation until F-04 and F-05 architecture chapters are coherent if breadth-first review remains the strategy.
