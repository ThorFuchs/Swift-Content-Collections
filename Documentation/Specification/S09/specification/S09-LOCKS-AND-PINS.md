# S09 Activity locks, durable pins and retained handles

The native profile uses a stable companion lock file plus SQLite coordination rows. These are cooperative host mechanisms, not a sandbox against arbitrary native code modifying files. Only qualified local macOS/Linux flock behavior is claimed by the eventual platform profile; other systems need a distinct backend capability.

## Activity session

Before any normal store access, acquire LOCK_SH on a private close-on-exec file descriptor for the store's stable lock file. A new activity session registers its unique session ID/nonce in SQLite. It owns all its connections and pending operations. One shared reference object retains the descriptor; it never exports it, upgrades it or issues LOCK_UN from an individual child handle. Release occurs only when the final activity owner closes its connections/descriptor after bounded cleanup.

A store facade with no active work/leases may be idle without a shared lock. A preparation, activation, read scope, in-flight preparation or retained prepared handle keeps the activity alive. New operations may reacquire activity after maintenance. Concurrent facades in one process use a qualified registry/independent descriptors without mistakenly treating a PID as exclusive ownership. Forked use is unsupported; close-on-exec and process-identity checks prevent accidental reuse of inherited library state. No per-child unlock operation may drop another owner's shared lock.

The lock inode/path is stable for the store lifetime. The library never replaces/unlinks it or converts SH to EX in place. A missing/mismatched file/nonce or changed admitted store identity fails. Host copying, relocation or backup must honor quiescence/identity policy; a second pathname to a copied database is not automatically the same coordinated store.

## Durable generation pin

A pin row binds unique pinID, sessionID and generationID. It is inserted in the same transaction that validates/captures the generation. The shared generation-lease object is retained by the read scope, every prepared handle and in-flight read. Last-lease release schedules owner-bound pin deletion on the activity's worker; close() can await its own releases, while already returned handles may retain the lease beyond that call.

If asynchronous final release fails or a process dies, a stale row may remain. That is safe overretention. There is no wall-clock TTL, heartbeat lapse, guessed PID death, boot-time arithmetic or scope-close shortcut that deletes a possibly live pin. Plain IDs/tokens and raw copied resident JSON bytes do not create pins; accepted metadata handles do. All pin/session counts and retained bytes are finite/admitted.

## Quiescent maintenance fence

Physical collection and stale-session reclamation require a new descriptor holding LOCK_EX|LOCK_NB while no shared activity exists. Never attempt an in-place lock upgrade. A failed acquisition yields maintenanceBusy within the finite deadline; it must not force clients to release or silently continue without exclusivity. The exclusive owner opens SQLite only after acquiring that lock and retains it across all maintenance phases/batches.

Because every live scope/handle/in-flight operation retains a shared activity, exclusive acquisition proves quiescence under the cooperative profile. The owner may then classify all leftover session/pin/preparation/request owners as nonlive and reclaim them under the recovery rules. A kernel-released lock after process exit is the fence; a timestamp is not.

Normal opens acquire shared ownership, inspect maintenance state, and refuse service while an incomplete maintenance epoch needs recovery. They release activity before requesting explicit exclusive recovery; no SH-to-EX conversion/deadlock is allowed. The host may keep an idle facade while draining actual activities for a maintenance window.

## Availability and space

Online commands may mark an eligible inactive generation retiring after atomically proving it is not active, pinned, retained or pending activation. New pins then fail generationUnavailable. They do not physically delete bytes. Exclusive GC later reclaims unreachable data after complete root verification. Stale pin rows can delay retirement until that maintenance fence is obtained.

Long-lived services/handles can therefore retain space. At a finite store/request/staging limit, new writes fail storeCapacityExceeded; reads remain valid where possible. The library does not break a pin to meet a quota. A host can schedule quiescent maintenance or adopt a future independently qualified online-GC profile. No automatic foreground collection or hidden global pause is implied by a getter.
