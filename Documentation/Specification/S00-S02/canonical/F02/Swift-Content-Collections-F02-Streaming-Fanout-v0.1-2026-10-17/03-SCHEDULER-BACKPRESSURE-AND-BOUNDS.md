# F-02 — Execution Scheduler, Backpressure and Finite Bounds

## 1. Why one source cannot supply independently paced consumers for free

Take one infinite producer and two consumers: A consumes every element, B pauses after the first. If A must continue, the system must retain unconsumed elements for B or reproduce them later. Without a bounded backlog/replay, retained memory grows without bound. Four possibilities exist: (1) **backpressure** the producer; (2) **bounded buffering/spill**; (3) **qualified replay**; (4) drop data. For our lossless compilation contract, dropping is prohibited. A default independent `AsyncStream` broadcast with unbounded buffers is likewise prohibited. This constraint applies even if the *logical* JSON representation is elegantly streaming.

## 2. Recommended default: compiler-driven, coordinated, demand-synchronous dispatch

One exclusive compilation coordinator drives the source cursor and one decoder. On each admitted structural unit:

1. Update parse/scan/decode quotas; determine which branches need the unit using the frozen routing table.
2. Provide immutable JSON and aligned typed origin references to each selected branch, with only authorized F-01 fact projections.
3. Ask each selected branch to **accept** or acknowledge the unit using bounded synchronous/cooperative demand. If a branch blocks, upstream stops pulling.
4. Once delivery obligations are satisfied or safely written to a bounded spool, drop/release source-unit retention according to lease/refcount ownership rules.
5. Continue to the required end-of-scope, including late syntax and extractor checks; route final per-branch completion events only after source completion.
6. Collect independent per-branch materialization finalizations and enforce the generation barrier.

This may be implemented as one task with cooperative branch `accept` operations or as actor/channel tasks with explicit credit tokens. An actor by itself does not prove the memory bound, nor does a `Sendable` sequence make a mutable iterator safe for concurrent `next()` calls. The coordinator is the *only* source cursor owner.

## 3. Buffer and lifetime accounting

A coherent resource model must charge:

| Resource | Why it can grow | Limit / owner |
|---|---|---|
| Input bytes scanned | Full-source completion may scan discarded content | One source attempt cumulative limit |
| Parser work/depth | Nested objects and unselected syntax | One decoder lifetime meter |
| Retained selected values | One unit may be consumed by several branches | Union of retained leases, no duplicate-free claim without proof |
| Branch pending units | Faster producer than branch | Per-branch finite high-water mark |
| Transformation output | 0/1/N amplification, sort/aggregate | Branch/plan output and work caps |
| Source fact bindings | Per-unit origin JSON where declared | Per-branch fact projection caps |
| Temporary spool | Slow consumers, whole-root, non-streamable transform | Scoped max disk bytes, file count and lifetimes |
| Schema inference summaries | Nested heterogeneity/state | Collection schema complexity cap |
| Identity/reference indexes | Number of qualified entries | Generation-wide entity/index limits |

Do not report that `logical bytes` imply a hard resident-memory bound; real allocated buffers and Swift allocator overhead need independent profiling. Cancellation and cleanup are terminal, and no new source/session can inherit spent quotas as a hidden way to reset them.

## 4. Completion for early-finished branches

A branch may use a `first`-style query and produce its final candidate after one record. That is **branch-local output completion**, not provider, decoder, extractor or source envelope completion. The coordinator remains obligated to validate the required remainder for other branches and/or the declared source coverage. If a late malformed record is detected, every branch of this candidate generation fails—even if a branch already produced its full intended target and passed an authored schema locally. Its output was only staged.

Where explicit selected-scope coverage policy permits early cutoff, receipts report exactly what was checked. A partial receipt cannot be relabeled a whole-source completion. The accepted publication policy for selected-scope completion remains F-05.

## 5. Handling non-streamable branch operations

Global sort, joins, arbitrary cross-record `JSONTransform` reducers, one giant singleton root and global uniqueness checks may need all elements or indexes. They are still downstream transformations/qualifications, not source-native selection. Options:

- Stream through branch-local bounded spill files and perform an external sort/replay;
- Materialize the bounded target root in memory if within configured quotas;
- Reread a qualified immutable source with matching revision evidence, if independently authorized;
- Fail with a typed unsupported-plan/resource error under strict limits.

No promise of universal O(1) memory or unbounded source capacity. No planner may substitute approximate sorting/grouping or lossy value eviction for exact behavior.

## 6. No deadlock by design

A routing plan requiring a later source unit to free the queue for an earlier blocked consumer can deadlock if the scheduler does not recognize its dependency. The simple v0.1 scheduler therefore does not expose independently pulling asynchronous branch iterators attached to one live source. It processes the current source unit through bounded accept/acknowledge or a paid spool before pulling further units. If a branch needs future input, it must stage its bounded current state without waiting for the upstream cursor to magically advance from another task. Cross-source dependency scheduling belongs in F-03.

## 7. Cancellation and terminal failure

- Any branch throws a semantic, transform, resource or cancellation failure: abort the whole candidate build by default; do not certify source acquisition merely by stopping the reader.
- Source fails late: all provisional branches fail; no partial generation activation.
- Spool cannot reserve capacity: abort; do not silently discard lagging branch data.
- Staging cleanup fails: preserve the original failure, report cleanup errors separately, quarantine corrupted/temp artifacts safely; do not convert the candidate to success.
- Host cancellation: terminate all branches and provider session as supported, with explicit incomplete evidence and no generation seal.

## 8. Performance scope

The architectural *opportunity* is to parse once rather than three times, and retain the union of selected values rather than the entire source. Actual CPU/allocations depend on parse representation, sharing, branch count, branch consumers, source selection and disk performance. The default does not guarantee faster results than independently reading an already cached small source. A future EngineBench study should compare single-pass, shared staging and qualified replay at equal logical output and correctness gates.
