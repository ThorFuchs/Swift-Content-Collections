# 0017 — Structured generation identity

**Status:** Proposed for CC05.4D review. Implemented on `main`; owner acceptance pending.

Unescaped configuration descriptions can give identical generations to snapshots with
different views or reference behavior. A JSON-writer failure could also replace distinct
authored values with one fallback. Configuration identity now uses the `configuration.v2`
domain and typed, length-framed fields with explicit cases, counts and optionals. Filter
traversal is iterative; JSON values use the finite native writer and failures reject the load.
The materialization and admitted-input hashing paths remain separate.

All complete generation digests migrate, including configurations without views or
materializations. The public 64-character hexadecimal shape and resolved-default equivalence
remain. Consumers retaining previous generations as cache keys must invalidate or recompute
them; old hashes are not relabeled. Historical expected hashes remain legacy witnesses.
`maxErrors`, absolute roots, load time and adapter-local projection policies remain outside
core identity. See SPEC §10 for framing and resource limits.
