# 0025 — Reload from captured files

**Status:** Accepted for 1.1 (issues #41 and #54). New public API.

A `ContentStore` keeps the file tree it was created with, but one load is only consistent if its tree does not
change (SPEC §4.1). Hosts that capture a source per reload had to wrap their tree in a mutable switch and were not
allowed to overlap a switch with a reload. The native catalog example did exactly that.

`ContentStore.reload(files:)` takes the tree for one reload. It supplies every file of that attempt, including the
manifest. The store's own files, its configuration mode and `reload()` are unchanged, and both methods share the same
tickets, publication point, failure and cancellation rules. The addition is source compatible.

The store orders reloads by admission, not by the age of what was captured. We considered a variant that takes a
capture closure and assigns the ticket before capturing. It would put host work with its own errors, timeouts and
retries under the store's control, and hosts that prepare more than a snapshot (a public selection, a rendered page)
need their own ordering anyway. So the order of captures stays with the host. SPEC §4.1 names two correct patterns, and
`Examples/CoreOnly` and `Examples/Publication` test one each.

Not included: change notifications, incremental loading and asynchronous file trees.
