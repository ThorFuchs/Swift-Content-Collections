# CC02 cleanup and private digest tranche

Continues reviewed CC01 `97908c688b2225fff24a58d307ef921708a8a098` on
`codex/w00-w01-core`. The accepted 95-owner/31-gap declaration reconciliation
is preserved. No public declaration, constructor authority, product or target edge
is added. W01/CC01 notes, return archives and original specification packets remain
historical evidence. `cc02-coordination-corrections-v1.json` supersedes erroneous
current task labels: T03 native preparation, T04 digest, T05 Storage/codecs/readers,
T06 SQLiteStore, T07 Schema, T08 Acquisition, T14 independent Compiler, T20 full
qualification. `progress-v1.json` now names this tranche.

The actual root cleanup helper preserves explicit timedOut, checks its monotonic
deadline during completion, and uses one short gate for admission and finalization.
All work under that gate is private synchronous ledger work. No await, native call
or user callback runs under it. DEBUG rendezvous callbacks run immediately before
the real admission gate, outside locks, after an optimistic open-state read.
That read supplies no authority; the same actual gate must revalidate it. This
forces the former check/issue interleaving without a callback under the lock. Deterministic tests cover explicit timeout,
before/exact/after deadline without an earlier checkpoint, prior first cause,
repeated finish, both admission orderings and already-transferred lease release.
A post-finish refusal cannot append a contradictory main failure. Pending native
work is still an owner-supplied fact projected to quarantined; this is no native
worker pool, FD close or transaction implementation.

`_ContentDigestSupport` now calls actual public Crypto.SHA256.init/update(bufferPointer:)/
finalize. On this Apple tuple Crypto reexports CryptoKit; this does not qualify the
BoringSSL fallback or any of the thirteen selected native candidates. The private
non-Sendable reference invocation hashes raw declared bytes or SCCD-1 supplied parts,
with checked big-endian UInt16/UInt64 framing, counts, lengths and finite capacities.
It never collects a payload or complete preimage. Its label buffer is <=1024 bytes,
header buffers <=8, result 32; caller chunks are borrowed, <=1024 bytes. Failed,
cancelled, reentrant or finalized invocations are terminal with no reset/read cache.
The owner pre-admits buffer/context/opaque work and binds a synchronous hook before
each Crypto update and before/after finalization. No measured Crypto report or
escrow refund is invented. Production allowance/retention mappings remain T05/T08/T14.

The privileged private driver derives package name, compiler, SDK, target, module
search path and output file map from actual root build metadata. It links the actual
root `_ContentDigestSupport.o` and `Crypto.o` and imports the emitted module. No
implementation source is compiled into a substitute module; no public digest product
exists. Fixed vectors exercise 16 raw/domain cases and seven tiny known-domain
stand-ins across four requested chunk ceilings, tightened to the 1024 quantum.
The driver compares exact expected preimage hashes, actual streamed framing length,
32-byte digest, lifecycle hooks and stateful refusals. The stand-ins are not valid
plans, manifests, physical objects or continuation tokens. Its owner debit example
is explicitly an unqualified example, not executing Storage accounting.

Evidence distinguishes public Portable XCTest, private actual-root Core tests,
privileged private digest driver and staged external public/negative builds. Final
checks use explicit Xcode-beta/SDK27.2, Swift6.4 language6, Apple floors27. No global
xcode-select change is made. Initial failures (test member typo, negative frame-cap
expectation and an ENOSPC capture failure) remain unqualified original evidence.
Only generated build caches were removed to recover space; source/evidence persist.
The exact final commands, reached assertions and binary/module/source/fixture/lock
identities are in the CC02 return rather than implied by these notes.

T01/T02 remain partial at production owner integration. T04 has private byte primitive
build/runtime evidence only on the recorded Mac debug tuple. T05 remains unstarted:
no SCCV/SCCT/SCCC public codec, store/readback, accepted artifact or seal is supplied.
S09 continuationInvalid versus stock S14 catalogue remains an explicit pre-T05
public-codec decision; local checked carrier artifactEncodingInvalid is a separate
layer. T03/T06/T08/T17/T20 native inventory, namespace/allocator/service/race/durability
and supported tuples remain unqualified, with no Native.lock. T15 still requires
actual public JSONTransform codec/evaluation/ordinal-token APIs. T19 still requires
rich Liquid and coordinated separate Vapor migration. No whole-repository/release,
optimized/sanitizer/Linux/iOS/WASI/host/CLI qualification follows. Return for review
before another wave; no remote publication or messages.
