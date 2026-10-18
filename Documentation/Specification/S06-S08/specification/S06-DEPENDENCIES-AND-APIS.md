# S06 Dependencies, qualification and API ownership

## Required stage ordering

Materialized target roots settle -> target schemas qualify -> complete identity indexes qualify -> declared references resolve -> views and representation stages execute when their explicit prerequisites are ready -> generation closure seals. Independent stages may run concurrently. A view using a prepared representation waits for that producer; a representation reading the same view cannot form an evaluation cycle. Content-reference cycles do not add recursive evaluation edges.

ContentDependencyLedger is Compiler-owned build metadata. It records versioned positive, absence and membership dependencies plus relevant plan, engine, schema, profile and authority facts. It is neither a recursive content value nor a query evaluator. Every reused artifact has a current-build adoption receipt connecting old immutable output to a sound equivalent current dependency closure; old receipts cannot be relabeled as newly executed work.

| Product | Minimal sound dependency |
|---|---|
| Stable identity index | Complete owning array/order, identity policy/binding revision, exact-key profile |
| Resolved reference | Source ID value/address/rule; complete target identity index or qualified exact-key witness |
| Optional unresolved reference | Source/rule plus absence of the exact target key in a complete keyspace; future insertion invalidates |
| Reference-only view | Full declared population membership/order-relevant data and all selector/order/profile revisions |
| Origin-derived ID | Admitted origin mapping, relevant source facts, authority/exposure policy and selected population |
| Rebound generation-local metadata | New generation/owner addresses and validated locator mapping; old positions cannot transfer blindly |

General selectors and arbitrary dynamic traversals get whole-producer/population dependencies unless the actual runtime can prove a narrower read set. A contribution list or cache digest cannot prove absence, uniqueness or future membership. Duplicate target-key insertions can invalidate a resolved reference's uniqueness evidence even if its old matched value did not change.

Initial refresh computes dirty scopes from source/plan/policy changes, including keyspace/absence watchers, propagates dirtiness over the reverse stage DAG, and recomputes in topological order. Reuse must match encoding/profile/engine/host-authority domains and current source completion/consistency requirements. If any equivalence is unproved, recompute the enclosing scope. No performance claim is made from a narrow API name.

## Intended public contracts

| Owner/type | Surface and meaning |
|---|---|
| Compiler: ContentIdentityPolicy | none / optional(binding) / required(binding); binding is an exact record path or admitted origin binding |
| Compiler: ContentReferenceRule | Named typed selector, fixed collection target and independent presence/null/resolution policies |
| Compiler: ContentViewDefinition | Population, selection/order program references, lifetime mode, duplicate policy and bounded dependency scope |
| Compiler: ContentDependencyLedger | Internal build service with read-only admitted summary/report; records conservative current-build dependencies |
| Core: ContentReferenceTarget | Exact collectionID + entryID; a durable logical name, not a live pin |
| Core: ContentReference | Source owner/address/relation, logical target, same-generation locator and qualification revision |
| Core: ContentReferenceResolution | resolved / nullValue / unresolved(target,targetMissing); input absence uses ContentPresence |
| Core: ContentViewLifetime | stableMembers / generationLocal |
| Core: ContentViewDuplicatePolicy | reject / preserveOccurrences |
| Core: ContentView | Read-only generation/definition/population/count/member-artifact metadata |
| Core: ContentViewEntryReference | Owner locator plus optional stable target; no I/O callback |
| Core: ContentViewItem / ContentViewPage | View occurrence + complete prepared entry; bounded ordered page with continuation |
| Storage: ContentReadScope | prepareReference(_:limits:) and prepareViewRecords(_:after:limit:limits:) async throwing operations |

ContentEntry/ContentValue expose declared relation results by exact relation name and concrete source path, with ContentPresence distinguishing absence. Unknown relation names fail unknownReferenceRule. Matching an array-item rule can expose its per-item facet on each prepared child; listing relation results is bounded and returns an explicitly complete requested subtree/page. It is not a hidden query or lazy scan. Exact overload spellings and continuation type remain S09/S13 consumer targets.

Accepted reference/view constructors are internal/package-controlled. Public native extension reports/data cannot directly mint them. Custom store readers return unqualified bytes/records to verified Storage gateways. The dedicated Liquid sibling consumes accepted prepared values only. No new root product/dependency is added.

## Failure contract

Added codes: identityMissing, invalidEntryIdentity, duplicateEntryIdentity, stableIdentityUnavailable, unknownReferenceRule, referenceInputMissing, referenceNullForbidden, referenceTargetMissing, referenceTargetIncompatible, referenceIntegrityFailure, viewMembershipInvalid, duplicateViewMember, unsupportedViewProfile, nondeterministicViewOrder. Existing wrongRootMode, generationMismatch, readLimitExceeded, cancelled and artifactIntegrityFailure remain distinct.

Semantic errors block the candidate; they never mutate the previous active generation. Optional unresolved references permit only ordinary target absence under authored policy. Missing indexes, quota failure, invalid tokens and unavailable backends remain operational/configuration errors. Diagnostic wire details and redaction limits remain S14.

## Qualification acceptance

Implementation must exercise exact Unicode/duplicate IDs, optional anonymous records, missing versus null relations, cycles, full target-keyspace completion, anonymous/stable view modes, duplicate occurrences, deterministic ties, cross-generation token rejection and insert/delete invalidation. Compare incremental and full rebuilds under identical source/plan evidence across canonical roots, IDs, relation status, view order and required representations. Correctness permits extra recomputation; missed invalidation is forbidden.
