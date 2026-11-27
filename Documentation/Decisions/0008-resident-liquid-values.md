# 0008 — Resident Liquid values

Status: accepted, 27 November 2026. Supersedes the plain-only Liquid decision in [0005](0005-lean-v1-rescope.md).

**Context.** Swift-Liquid 2.0 publishes a closed-system profile and resident value environment. A consumer needs explicit `.$value` access to an already validated snapshot without changing the core or preprocessing templates.

**Decision.** The separate adapter may admit its existing ordinary projection as decorated resident values, using Swift-Liquid's public environment admission and limits. Callers explicitly select the closed-system template and rendering APIs. The ordinary context and filters remain supported. No descriptors or representations are asserted by this increment.

**Consequences.** The adapter preserves existing projection and number rules, while admission may reject a projection that exceeds Liquid's resident limits. `.$value` extracts an ordinary subtree, and custom filter results are ordinary values. Markdown HTML qualification and authored descriptors require later decisions about preparation, provenance, collisions and trust. Core remains independent of Liquid and rendering performs no filesystem I/O.
