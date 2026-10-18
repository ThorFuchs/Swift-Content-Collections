# Swift Content Collections: S09 storage specification

Version 0.1 • 18 October 2026 • specified implementation target; native qualification pending

S09 makes persistence, bounded reads, leases, garbage collection and recovery concrete. It continues the programme toward a complete repository scaffold and Codex implementation handover. This is a specification packet, not an implemented storage package. Full repository readiness remains false.

The [previous S06/S08 packet](evidence/Swift-Content-Collections-S06-S08-Specification-v0.1-2026-10-18.zip) is included unchanged. It recursively preserves all earlier specifications, original sources and evidence. [Decisions](DECISIONS.md) records every refinement; earlier source artifacts are not rewritten.

## Read in order

1. [Backend profile and opening](specification/S09-BACKENDS-AND-OPEN.md).
2. [Authenticated byte/table layouts](specification/S09-BYTE-TREES-AND-TABLES.md) and [artifact/row profiles](specification/S09-ARTIFACT-PROFILES.md).
3. [Write, seal and activation transactions](specification/S09-WRITE-SEAL-ACTIVATION.md).
4. [Bounded reads and continuations](specification/S09-READS-AND-CONTINUATIONS.md).
5. [Session locks, pins and handle lifetime](specification/S09-LOCKS-AND-PINS.md).
6. [Recovery, collection and migration](specification/S09-RECOVERY-AND-MAINTENANCE.md).
7. [Backend ports/API ownership](specification/S09-API-AND-BACKEND-PORTS.md), [integration gates](INTEGRATION-GATES.md), [qualification](QUALIFICATION.md), [validation](VALIDATION.md).

V1 chooses one native SQLite database for authoritative metadata and artifact bytes, short rollback-journal transactions, content-addressed byte/table pages and quiescent physical garbage collection. Live operations/scopes/retained handles hold shared activity locks; exclusive maintenance reclaims stale rows without time-based lease expiry. An idle store facade need not hold an activity lock.

The reference in-memory backend uses the same logical formats and admission checks with processResident capability. Native persistence targets qualified local macOS/Linux configurations; qualification must establish the claimed fault model. WAL, external authoritative blobs, distributed/network-filesystem stores and streaming resource reads are outside the initial native profile. Resources/bodies/representations use explicit complete bounded preparation.

The 16 root products are retained. Storage privately uses the Crypto product from apple/swift-crypto for SHA-256; the release/toolchain pin remains S15 work. Core gains no crypto/backend import. No new transform evaluator, number engine or schema engine is introduced.

Run `python3 verify_packet.py` for document/register/hash/literal checks and an empty in-memory SQLite DDL parse. That QA is not a native transaction, crash, lock, paging or Swift proof. The qualification matrix assigns those checks to implementation. Final packet integrity is recorded in validation-result.json and SHA256SUMS.txt.

Next: S10 format/backend selection, then S11 provider qualification. S04 still waits for the actual public JSONTransform contract. S12–S16 complete renderer integration, authoring, limits, platform/CI and the final scaffold/handoff.
