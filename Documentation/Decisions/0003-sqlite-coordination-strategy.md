# 0003 — Coordinate a compatible Swift-SQLite profile

**Current status (December 2026):** Superseded by [0005](0005-lean-v1-rescope.md), which removed the SQLite store from v1. SQLite inputs are a post-v1 topic (SPEC §17, issue #35). Kept as history.

Status: working direction for joint engineering, 12 November 2026. This does not adopt a dependency, change the 16-product/27-implementation-target graph, authorize a pin, supersede S09/S11/S14/S15 or claim native qualification.

For the RC1 durable store and SQLite source, retain Content's specified single private prefixed CSQLite engine and its S09 DELETE/EXTRA local rollback and S11 source contracts. In parallel, pursue an opt-in compatible capability with Swift-SQLite so both projects can share proven engineering where their ownership boundaries permit. Swift-SQLite may keep its existing WAL/system-engine defaults; Content must not present them as the selected profile.

The first joint result should be a source-identified engine/coexistence and durability-capability probe plus a concrete integration design. Prefer a way to use a reproducible shared source/build closure in Content's existing private target; a separate externally owned engine target, dependency or changed source/format profile requires an explicit Content architecture/compatibility decision and supersession crosswalk before adoption. The existing source candidate is not itself a generated engine or `Native.lock`. If a compatible shared integration cannot be established, continue with the Content-owned profile under the existing contracts rather than silently substituting a system/WAL implementation.

The division of responsibilities matters: the sibling can provide verified engine, worker, transaction and bounded source primitives; Content remains responsible for its full-token activation journal, semantic seal, source authorization/completion, generation pins, retention, recovery and GC. An upstream test pass alone does not qualify those Content-owned behaviors. Memory preview work may proceed independently.

The concrete requirements, observed sibling baseline, phased acceptance and open packaging question are in the [joint briefing](../Planning/RC1/SWIFT-SQLITE-COMPATIBILITY-BRIEF-2026-11-12.md). An actual selection requires the exact engine/source/config/notices and runtime identity, source-bound tests and supported platform/VFS evidence. No remote publication or message is implied by this decision.
