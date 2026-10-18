# S03 Host authority, cumulative budgets and failures

## Grant boundary

ContentSourceAuthorizer is a host-supplied Sendable service. Given an admitted specification and build/attempt context, it returns deny(reason) or a scoped host permit. The Acquisition coordinator binds a permit into an opaque ContentSourceGrant for the selected provider, scope and attempt. Providers must recheck confinement at actual open/redirect/child-open boundaries; string prefix comparison is insufficient for filesystem roots and an initial HTTP hostname does not authorize redirects.

The grant carries provider-specific capabilities through registered native access, not JSON. Credential references resolve only inside that authorized provider scope. Diagnostics and persisted provenance use redacted logical locators. S11 owns concrete HTTP/DNS/redirect/filesystem race guarantees; an unqualified provider cannot claim those capabilities. Source factories may be host-native trusted code, but the library does not claim to sandbox them in process.

No parser, schema document, body text, Markdown link or template can enlarge a grant. A required child resource acquisition must already be in the admitted plan or pass an explicit host-authorized expansion phase before graph execution. That phase has its own finite cardinality and is closed before materialization. No converter performs discovery I/O.

## One ledger

Core owns only these pure interfaces/values. Acquisition and Compiler construct the active ContentBudgetContext implementation and its synchronized ledger; Core has no global mutable counter, task-local authority or default unlimited context.

| Target API | Contract |
|---|---|
| ContentBudgetContext: Sendable | Synchronous atomic charge(metric, amount) throws; reserve(metric, amount) throws -> ContentBudgetLease; checkCancellation() throws; scoped(caps) throws -> context sharing the same parent ledger |
| ContentBudgetMetric | Closed versioned dimensions: cumulative work/input/output/counts and live-retention/storage capacity; S14 fixes finite numeric defaults |
| ContentBudgetLease | Opaque ledger-issued retention reservation; idempotent release; cannot transfer to another ledger or be recreated from an integer |
| ContentBudgetFailure | Finite limit/cancel/invalid accounting failures; terminal within its owning operation scope |

Charge checks overflow and parent/job plus source/stage caps atomically. Cumulative charges are never refunded. Reserve happens before retaining/allocation where controllable; it counts simultaneously against all applicable live-capacity bounds. A lease releases live capacity only after the last owner of that retained region lets it go. Copies of a handle share one reservation; separate retained copies need separate reservations. A failed reservation leaves counters unchanged, but latches failure for that operation. No catch-and-retry-with-fresh-budget escape is permitted.

At minimum account for fetched bytes, decoded text/native cells, JSON candidates, object keys, source hints, pending fields, output records, lineage, annotations/descriptors, converted bytes, resources, staging, diagnostics and work. Bounded per-record parsing does not bound the total build. There are finite job totals, per-source totals, maximum resident chunk/event/record sizes and maximum concurrent retained branches. Ledger snapshots in reports are diagnostic, not grants or proofs of remote CPU accounting.

When invoking a sibling operation with only per-call JSONLimits, the coordinator allocates a nonrefundable child work allowance from the remaining job quota. If a qualified public usage report exists, reconciliation may charge actual usage under a reserved maximum; otherwise it conservatively charges the full granted cumulative allowance. It separately retains the returned JSON under a live-capacity lease. Do not reset an uncharged balanced quota for every record, or claim exact cumulative work when the sibling exposes no accounting bridge. Actual allowance sizing is S14, with liveness and throughput qualification during implementation.

Opaque backend allocations require a documented conservative bound or a backend qualification failure. Kernel buffers, remote computation and arbitrary malicious native extension code are outside the library's exact accounting claim. Such limits are reported honestly, without weakening bounds over library-owned retention/work.

## Failure precedence and cleanup

The coordinator assigns an ordered observation sequence to stage outcomes. The first latched causal operational failure is primary; cancellation is primary when observed before another cause. Later cleanup/cancellation/staging failures are bounded secondary diagnostics. A lower-priority cleanup error cannot replace a useful syntax or transport error, and no error is converted to EOF, null, an empty collection or an optional representation omission.

Failing one required pipeline stops new demand and downstream sealing. The owner invokes cancellation/abort of outstanding providers, pumps and staging; cleanup continues only within its finite deadline and budget. Reports distinguish completed cleanup, timed-out cleanup and failed cleanup. A cleanup failure before source completion can prevent an envelope; after an immutable observation is certified it cannot erase it, but it can still fail the owning build's policy.

Every backend qualification must demonstrate cancellation of a suspended read, callback races after cancellation, idempotent close, no hidden producer retention, adapter reentrancy rejection and preservation of the primary error. No reliance on async deinitialization or an unbounded wait is permitted.
