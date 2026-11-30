# 0016 — Cancellation and atomic publication

**Status:** Proposed for CC05.3 review.

`ContentStore` assigns a checked ticket when its actor admits a reload. Preparation happens
before publication. The store checks cancellation after preparation and immediately before the
non-suspending publication decision; assigning `current` is the publication point. Cancellation
observed before that point remains `CancellationError` and does not publish. Cancellation after
publication does not roll back a committed snapshot.

A later successful publication prevents an older completion from replacing it. Later failure or
cancellation does not suppress an older success. A successful call returns its own candidate even
when a newer snapshot is current. Ticket exhaustion returns a `ContentLoadFailure` with a
`limitExceeded` diagnostic instead of wrapping or trapping.

These are core snapshot semantics. The reference host separately admits its complete resident
generation; neither contract adds a transaction framework or changes snapshot identity.
