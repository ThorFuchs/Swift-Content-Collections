# 0014 — Bounded input admission

**Status:** Accepted for CC05.1 review.

Regular-file reads share one bounded, cancellable reader. The manifest uses an independent
8 MiB bootstrap allowance because its authored limits are not yet available; manifest bytes
are excluded from the subsequent load's physical-file accounting. Inline content observes
the same per-input and aggregate byte limits as file content.

`ContentLimits` adds load-wide limits for visited directory entries, opened directories and
descent depth. They are also available through the version 1 manifest. Default discovery
limits retain the existing generation identity; nondefault limits affect it. Enumeration
counts entries independently of glob matches and preserves UTF-8 source order.

An aggregate matching-work limit bounds iterative path and character-level glob matching;
matching checks cancellation, and directory descent uses an explicit work list. The default
preserves prior generation identity. Logical bounds do not guarantee interruption of a blocked
filesystem call.

Containment continues to assume a trusted local filesystem without adversarial concurrent
mutation. Path checks and descriptor opening are not atomic. Descriptor-relative traversal
and a stronger confinement model would require a separate cross-platform design; this
decision does not claim to provide it. These logical bounds are not hard memory guarantees.
