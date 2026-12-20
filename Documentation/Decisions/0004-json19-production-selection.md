# 0004 — Select SwiftJSON 1.9.0 in the root graph

**Current status (December 2026):** Superseded by [0005](0005-lean-v1-rescope.md). The v1 rescope removed the engine profiles, packets and targets this decision refers to; the dependency in use is recorded in `Package.swift` and SPEC §15. Kept as history.

Status: selected for implementation on 2026-11-12 by the owner; qualification remains in progress. This decision selects the previously implemented JSON 1.9 profile and supersedes only the unselected-root status in decision 0002. It does not change or rewrite the historical candidate inventory, old profiles, original specification packets or past evidence.

The root manifest and its independent local test harnesses select the published `Swift-JSON` version `1.9.0`, revision `f2a0d12da7028edfbcb0cb307f19a921a3a12d03`. The selected source and schema identities are the already defined v2 profiles and their actual JSON 1.9 admission schedule. Historical v1 bytes remain available for non-issuing verification; old-engine execution must not be inferred from them. A new dependency-audit profile records this explicit selection without overwriting the S15 candidate list or relabeling the earlier candidate review.

The requested selection does not itself prove resolution, linked binary identity, API compatibility, native/platform support or a release. Record actual SwiftPM resolver output, source mapping, selected lock, compiler and affected tests. Any unavailable or unqualified check remains visible. The separate JSONVapor combined graph retains its own transitive review, and S04 Content integration, rich host and native backends remain independent gates.
