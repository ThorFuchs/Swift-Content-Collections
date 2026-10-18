# F-05 — Reader Isolation, Recovery, Retention and Observability

## One logical reader transaction

A consumer acquires a `GenerationHandle` bound to one activated immutable manifest. Every collection read, index lookup, materialized target, schema descriptor, derived view and content representation through that handle refers to the same generation. **There must not be a per-collection ad hoc current pointer lookup.**

In service mode, each request or business operation can pin the current handle. In offline build mode, one publisher run can pin a generation for its entire output preparation. Different requests may legitimately observe different generations before/after activation. No request may mix internally incompatible versions from the same declared atomic scope without explicitly initiating a new read.

## Reader races and garbage collection

- G0 active; reader R pins G0.
- Writer finishes G1, obtains a seal and commits active pointer G1.
- New reader R2 pins G1; reader R continues to see all of G0 until it releases its handle.
- Collector cannot delete G0's blobs, schema or indexes while R remains pinned, nor while another declared history/retention policy requires them.

This is a logical MVCC-like model. Its physical realization depends on the backend and platform: SQLite read transactions, explicit blob reference counting, durable lease registration, or another qualified mechanism. A process-local pin counter alone cannot protect readers in another process or across crashes. Expired leases require carefully specified recovery to avoid premature deletion.

## Crash-recovery taxonomy

| Crash window | Reader-visible result expected | Repair obligation |
|---|---|---|
| Before any candidate preparation | G0 | Clean orphan scratch |
| During acquire/transform | G0 | Abort incomplete stages and budgets |
| After all checks but before sealed manifest written | G0 | Rebuild/clean candidate; do not fabricate seal |
| After seal, before activation | G0 | Leave sealed candidate non-active or GC safely |
| Activation transaction uncommitted | G0 | Storage rollback/no partial pointer/schema |
| Activation transaction committed | G1 | Verify closure and replay acknowledgement/idempotency |
| After activation during website deployment | G1 content, publisher release may still be old | Publisher-owned recovery, no partial content update |

## Status and audit

Proposed operation statuses: `planned`, `acquiring`, `projecting`, `materializing`, `schemaQualifying`, `semanticQualifying`, `preparing`, `sealed`, `active`, `superseded`, `failed`, `cancelled`, `activationConflict`, `publicationFailed`. Failures include typed category, stage, source/branch logical ID, selection/scope summary, budget usage, last successful evidence receipt and bounded secondary cleanup errors.

**Do not log** credentials, Authorization headers, raw signed URLs, private absolute paths, secrets embedded in revision tokens or unredacted full source content unless an explicit debug disclosure policy permits it. An ordinary manifest can carry logical source names and scoped evidence fingerprints; an access-controlled audit store can hold sensitive forensic detail.

## Atomic scope and content identity

If the developer declares three collections as one generation, they activate together. If truly independent activation is desired, define distinct named generation scopes with explicit publisher semantics. The compiler must not opportunistically activate a successfully compiled `authors` target while `articles` failed in the same scope.

Generation identity can combine a stable artifact manifest digest with an allocation/version identifier; the exact digest algorithm, serialization and treatment of numeric equivalence require qualification. Rebuilding semantically equivalent JSON with different object-key ordering or numeric spelling must not claim identical byte fingerprints without a defined canonicalization policy.

## Source freshness after sealing

Immutable content can be internally correct while becoming stale relative to live upstream sources. Age thresholds and "latest" policies belong to a separate attested freshness layer; polling/rebuild scheduling must not be conflated with source coverage or sealing. No future source changes retroactively invalidate the historical result of a properly recorded completed build.
