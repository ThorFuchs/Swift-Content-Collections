# Private source final cleanup with an outer operation

The authorized memory/JSON session can now request its existing private,
build-stopping final cleanup while a session read or unpublished finish is
in flight. The session invalidates that operation first. A separately
ledger-owned tracker lets the actual memory coordinator include the outer
operation in its existing bounded waiter set, cleanup deadline and cached
report. The monotonic deadline starts at session entry; passing through the
bridge does not start a new deadline. A driver without this handoff refuses
the concurrent route rather than inventing a final result.

The coordinator publishes `completed` only after both its driver work and
the outer operation return. On timeout it retains the relevant owners and
marks owned work quarantined until actual return; no native worker is claimed
for this in-memory route. The original primary failure and signal survive,
and the first timed-out report remains cached after late return. The
outer-operation tracker owns a distinct real retained lease because the
coordinator can outlive the session. Notifications run outside its lock.

The [v2 private profile](../Contracts/session-private-final-cleanup-v2.json)
explicitly supersedes the earlier idle-only precondition; the v1 profile,
notes and evidence remain historical. This is still package-only. It is not
the public nonthrowing `abort(reason)` contract, a general provider cleanup
implementation, a completed source envelope or permission to seal.

On the explicitly selected Xcode 27.2 / Swift 6.4.2 / macOS SDK 27.2 Mac
arm64 debug host, the actual Acquisition implementation harness passed 215
tests in 29 suites. The affected checks include `PUBLIC_SESSION_020`, `021`,
`024`–`029` and the existing `SOURCE_FINAL` deadline, cached-result and
waiter cases. They cover suspended reads and unpublished finishes, provisional
pending snapshots, cancellation first cause, timeout and late return,
concurrent final callers, the 16-waiter cap and the tracker's separate retained
lease. No maximum native-worker claim follows from these memory tests.

The root Acquisition and Formats targets built using the root lock. An
external typecheck of existing public source signatures succeeded, and
separate external typechecks could not access final cleanup or the tracker.
These are module typechecks, not staged clean public-consumer builds. The
implementation harness has its separately recorded transitive lock selection.
Original logs include the initial failed compile before test-driver witness
conformance was added; they are retained under
`Evidence/runs/rc1-source-final-outer-2026-11-14/` together with source,
lock, binary and host identities.

Public source opening, the general abort lifecycle, complete bound source
evidence and envelope issuance remain open. Complete plan admission, semantic
closure, in-memory seal, pinned reader and real prepared exposure are also
open. Native HTML/media guards, S04 and the separate Liquid/Vapor gates remain
in force.
