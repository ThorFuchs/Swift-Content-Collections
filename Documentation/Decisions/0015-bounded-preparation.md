# 0015 — Bounded preparation

**Status:** Proposed for CC05.2 review. Implemented on `main`; owner acceptance pending.

Ordinary reference validation and snapshot resolution use an iterative streaming traversal
with finite work and occurrence ceilings. Materialization bindings keep their separate native
binding limits. Default core policy retains existing generation identities; nondefault core
limits participate in identity. The counters bound logical work and retained occurrences,
not process RSS or elapsed time.

View selection, filtering, stable merge sorting and grouped membership construction have
separate aggregate work and retained-membership limits. Group wildcard traversal reuses
the bounded reference visitor with independent view-phase counts. The default policies
preserve generation identity.

The Liquid adapter applies separate ordinary and resident temporary-build ceilings before
retaining nodes, slots and accounted text. They are independent of Swift-Liquid's later native
environment admission and do not participate in core snapshot identity. Repeated entries and
ID-index slots are charged; no dependency or value model changes are needed.
Resident depth is measured uniformly in the final logical value tree: root `collections` and
`views` values are depth zero, and each array element or object member adds one level, including
scaffolding and nested `data`. Decorations and metadata do not add levels.

`ContentSnapshot.resolveAll` changes from `throws(ContentError)` to untyped `throws` so that
task cancellation can propagate as `CancellationError`. Ordinary `try` callers remain valid;
callers relying on the narrower typed-error signature must migrate. No value model or
transformation evaluator is introduced.
