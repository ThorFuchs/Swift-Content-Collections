# S09 decisions and reconciliation

The S00–S08 contracts and 218 inherited rules remain binding. Public signatures are implementation targets requiring Swift 6.4 consumer qualification. MUST is required; SHOULD allows a documented exception; MAY is optional.

| ID | Decision | Consequence |
|---|---|---|
| D-S09-01 | Native V1 uses one SQLite database for metadata, chunked artifact bytes and activation journal. | No external-blob rename/fsync handoff is required for the initial profile. Files managed by SQLite's journal remain part of its qualified transaction protocol. |
| D-S09-02 | Native V1 requests journal_mode=DELETE, synchronous=EXTRA, short transactions and macOS fullfsync where qualified. | Read scopes do not retain SQL snapshot transactions. Writer/read contention is finite and explicit. WAL requires a future separately qualified profile. |
| D-S09-03 | SCCK-1 byte trees and SCCP/SCCT-1 ordered tables authenticate bounded partial reads. | Full raw digest is established during finalization/seal; a requested range is checked against the seal-bound tree. Partial preparation does not claim a fresh scan of untouched bytes. |
| D-S09-04 | Target roots have a complete authenticated navigation index. | Preparing a small path need not scan the entire owning root. Missing is proven from complete indexed structure, not an unloaded hole. |
| D-S09-05 | Seal verification gains an external transport envelope and read catalog. | Manifest/product closure stays unchanged; auxiliary page roots are attested outside the manifest to avoid self-hash recursion. Full manifest preparation is explicit and bounded. |
| D-S09-06 | Durable pin rows plus shared activity locks protect generation lifetime. | Returned handles keep their generation pin and shared activity alive after scope close. No wall-clock/PID/heartbeat expiry can reclaim a possibly live pin. |
| D-S09-07 | Physical GC and stale-session reclamation require exclusive quiescent maintenance. | Clients must release live operations/scopes/handles for collection. Long-lived use can delay reclaim; capacity exhaustion is explicit. Online physical GC is a future profile. |
| D-S09-08 | Native request bindings, final receipts and generation-ID tombstones are not automatically expired in V1. | Identical retries stay safe after old payloads are collected. Finite journal/store quotas can reject new work; no expiry silently becomes a new request. |
| D-S09-09 | SQLite INTEGER is not the semantic UInt64 carrier. | Semantic counters/epochs/ordinals in coordination rows are fixed-width big-endian eight-byte BLOBs; exact names are UTF-8 BLOBs. |
| D-S09-10 | Structured rows use strict versioned SCCV metadata profiles; large row values have byte-tree references. | Page frames are bounded while rich descriptors/evidence remain separately bounded data. Unknown required profile versions fail. |
| D-S09-11 | Crypto.SHA256 is the private Storage hashing backend. | The inspected sibling SHA core is package-only. Do not import/copy it or hand-code SHA-256; select/lock compatible swift-crypto in S15. |
| D-S09-12 | Resources, bodies and representations prepare complete resident payloads in V1. | No stream that exposes bytes before final verification is labeled a prepared complete resource. A verified-copy/stream API is not part of this release contract. |

## Explicit limitations

Quiescent collection is a deliberate V1 availability/space tradeoff. A busy service can continue reading/writing within admitted capacity while stale pins retain space; a maintenance window requires active users to drain. The facade itself can remain allocated and idle. The library never forces collection through live leases or hides maintenance as a synchronous getter.

All authoritative bytes are local to the single database. This does not prove the operating system, filesystem or hardware honor persistence barriers; S15/native qualification must state and test the actual assumptions. Requested pragmas are read back and checked; a failed capability check is not a silently weaker guarantee.

S08's SCCV value bytes, exact keys/numbers, allocation IDs and full active-state CAS are retained. New physical tree/table hashes are domain-separated. A read catalog is a seal-verified projection, not another semantic authority. Logical artifact inventory and private physical pages have separately checked closures.

No new architecture feasibility proof is needed for these selected standard mechanisms. The packet's DDL/framing checks are documentary QA. If real Swift/OS qualification contradicts the design, reopen the named decision explicitly; do not weaken pin, integrity or commit-disposition guarantees.
