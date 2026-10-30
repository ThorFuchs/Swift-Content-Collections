# Final memory-source cleanup

The private build-stopping memory coordinator now has a final cleanup route. It starts the existing restricted Core cleanup budget once, uses its two-second monotonic deadline, invokes the actual driver abort once and caches a terminal report for up to sixteen admitted concurrent waiters. A report is completed only after both teardown and any in-flight read or finish return; a timeout remains timedOut even if the late work subsequently returns.

The report preserves the first causal error and exposes a typed cleanup failure and bounded secondary-drop count. If timeout leaves owned asynchronous work outstanding, the operation remains quarantined until that work really returns. This is not a native-worker or preemption claim. The old provisional snapshot API remains private and separately scoped.

This route transitions the shared operation ledger to cleanup, so it is valid only when the build owner is stopping the operation, not as a branch-only cancellation facility. Non-memory providers, native quarantine, complete diagnostic reporting, public source sessions and the source envelope still require their own qualification. S04, rich-host, semantic closure, generation, seal and pinned-reader gates remain open. See [the profile](../Contracts/memory-source-final-cleanup-v1.json).
