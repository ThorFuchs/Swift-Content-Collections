# S09 Recovery, collection and migration

## Normal open and explicit recovery

SQLite's own transaction recovery completes before application state is read; the library never manually removes a hot journal. Application verification then checks schema/store/profile, seal-envelope checksums and requested catalog/data proofs. Corruption is a typed integrity failure with bounded audit. No partially readable generation, newest seal or predecessor is silently substituted as active.

Ordinary shared clients may coexist with conservative stale session/pin rows. They cannot decide another session died by PID/time and cannot classify its pending request as definitely uncommitted. Exclusive recovery fences all clients, reads the durable request/selection state and preserves every coupled committed receipt. Only remaining uncommitted pending owners can become terminal abandonedBeforeCommit. An identical committed retry still returns the original receipt even if G2 is now current or G1's payload was collected.

Incomplete preparations are never current. Recovery abandons their stage state, releases staging holds in bounded batches and retains valid immutable seals according to policy. A crash after freeze can leave a sealed inactive candidate, never an automatically activated generation. Stage/schema proposals cannot become authoritative independently.

## Retention roots

Every sealed generation is retained by default until an explicit host-authorized eligible retirement; V1 has no age-based automatic retirement. The collector preserves: active generations; explicit history/retention records; protected sealed candidates; pins/activities (which prevent exclusive collection); pending activation/preparation roots until fenced/classified; current scope authority ledgers and their schema dependencies; bounded final request/ID tombstones needed for idempotency. A historical receipt alone retains its own bounded record, not every old content byte. Removed collection pins/tombstones remain in the current authority ledger.

All retained logical artifacts and their declared dependencies are traversed from verified manifests/authority state. Every registered format enumerates physical SCCK roots, SCCT roots/pages and row byte roots. The sealer's root-set digest/count and derived SQLite indexes are cross-checked; a missing root/edge/index entry cannot justify deletion. Shared blobs/pages remain while any retained logical product needs them.

## Exclusive GC epoch

Collection holds the exclusive activity fence for its whole epoch; normal clients cannot run concurrently. Work is split into finite calls/short SQLite transactions:

1. Persist maintenance-in-progress and an epoch ID. Fence/classify stale sessions/pins/requests; settle stage/retention eligibility and any explicitly admitted retirement list before marking.
2. Rebuild the complete retained logical/physical root set from verified manifests, scope authority and retained records. Mark reachable artifacts/layouts/objects while checking hashes/domains/edges. No deletion happens before this complete mark succeeds.
3. Detach associations for generations already admitted as retiring before the mark. Release abandoned stage-artifact/object holds before their referenced rows can be removed. Delete unmarked artifact dependency/index rows and artifact records in ordered bounded batches; retain generation allocation/history tombstones.
4. Remove unmarked blob-layout registrations, then outgoing edges of unmarked physical objects, then the objects themselves. Every marked parent must point only to marked children. Foreign-key and semantic checks remain enabled.
5. Verify retained closure/index consistency, clear epoch marks/in-progress state and release exclusivity. Freed database pages may be reused; returning file space is a separate explicitly budgeted maintenance action, not guaranteed by deleting rows.

A failed mark/hash/closure check stops before deletion. It is not permission to retain a partial mark and sweep. Cancellation before sweep may discard the epoch safely. Once sweep/association removal begins, a paused/crashed epoch leaves maintenanceRequired until exclusive recovery completes or safely restarts from the remaining retained closure. Normal operations are blocked by that durable state. Each deletion batch is atomic and preserves all marked retained closure.

Recovery may discard stale marks and rebuild them under the exclusive fence; it never reuses a mark after ordinary clients changed roots. Partial sweep can be resumed idempotently because unretained rows/objects may already be absent. A finite call may return progress/incomplete and retain the explicit maintenance session; the host supplies further budget/calls. There is no unlimited background loop, forced lock break or silent data-loss fallback.

## Fault windows

| Window | Required state after qualified recovery |
|---|---|
| node/preparation write not committed | Previous active token; no fabricated blob/seal |
| nodes durable, freeze not committed | Incomplete owned/abandoned staging; not current |
| freeze committed, activation absent | Retained verified inactive seal |
| activation registration only | Pending/abandoned request; no pointer/pin transition |
| activation CAS/receipt transaction | Complete old state or complete new state with matching authority/receipt |
| committed, acknowledgement lost | Original request receipt resolves success; no repeated selection |
| final pin release failed/process died | Conservative stale pin until exclusive recovery |
| maintenance mark incomplete | No sweep based on incomplete roots |
| maintenance sweep interrupted | In-progress guard; retained closure intact; exclusive resume |
| later active artifact corruption | Explicit integrity failure; no implicit predecessor fallback |

Actual power-loss/filesystem behavior is qualified on the selected VFS/hardware assumptions; process-kill tests alone cannot establish it. The in-memory backend makes no cross-process/crash-persistence claim.

## Schema versions, backup and migration

Native V1 opens schema version 1 only. Unknown versions do not auto-upgrade, rewrite artifacts, widen schemas or reset pin/request history. Future migration is an explicit registered offline operation with source/target profiles, finite backup/space budget, complete validation and crash-safe cutover. No migration codec is invented for a format that never shipped.

Raw live copies of the database/lock/journal are unsupported backups. An offline copy/restore procedure must own the exclusive activity fence, use the qualified SQLite/host backup contract and preserve or explicitly re-admit store identity. Concurrent clones of one store ID are outside this local profile. An imported foreign seal requires normal trust/format/generation re-admission; a file copy cannot mint an accepted local handle.

The first release need not expose online backup or database compaction APIs. If provided, they require separate qualified operations and may not weaken activity fencing or commit disposition. These are capability boundaries, not hidden remaining steps in an ordinary read or activation.
