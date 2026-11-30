# 0015 — Bounded preparation

**Status:** Proposed for CC05.2 review.

Ordinary reference validation and snapshot resolution use an iterative streaming traversal
with finite work and occurrence ceilings. Materialization bindings keep their separate native
binding limits. Default core policy retains existing generation identities; nondefault core
limits participate in identity. The counters bound logical work and retained occurrences,
not process RSS or elapsed time.

View selection, filtering, stable merge sorting and grouped membership construction have
separate aggregate work and retained-membership limits. Group wildcard traversal reuses
the bounded reference visitor with independent view-phase counts. The default policies
preserve generation identity.

`ContentSnapshot.resolveAll` changes from `throws(ContentError)` to untyped `throws` so that
task cancellation can propagate as `CancellationError`. Ordinary `try` callers remain valid;
callers relying on the narrower typed-error signature must migrate. No value model or
transformation evaluator is introduced.
