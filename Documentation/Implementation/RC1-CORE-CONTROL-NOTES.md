# RC1 F02/F03: Core control repair

29 October 2026. RC1-D03/D04 implement the existing ancestor/lifetime/cancellation
obligations with the explicit [scc-budget-ledger-v2 control schedule](../Contracts/core-ledger-control-v2.json).
Original packets, aggregate operational caps, selected pins and persistent bytes
are unchanged. This is Core/private-owner work; no public Storage service,
semantic artifact, transform binding, native containment or release gate is issued.

Each descendant now admits8192 live logical metadata bytes, one operation and one
work unit per existing ancestor atomically, including pending escrow. It begins
with its own8192-byte control region. Admission failure changes no usage. Node/cap
allocation follows admission outside the lock. A node owns its parent-issued lease,
so a descendant or retained handle keeps all controller regions after scope close.
Released handles can still own controllers until actual deinit. Cumulative work
and operations never refund. The private control-depth cap is128 including root;
it has null resource detail rather than pretending to be JSON valueDepth.

The fixed trusted root-admission bootstrap remains separate from data-region
usage. Closed35-metric bookkeeping and at most128 ancestors bound each atomic
transition. This is a logical cost profile, not allocator interception, instruction
preemption or RSS. Service/global root admission remains an executing-owner gate.

Root, child and cleanup contexts retain the inherited minimum cancellation quantum.
The actual parser adapter clamps the public JSON options. SCCV/SCCT/directory work,
byte-copy/compare loops and actual Crypto updates apply the effective minimum.
The raw byte-tree call cost counts tails at each canonical65536-byte leaf; quantum13
needs5043 actual updates for65537 bytes. Domain costs count separately split SCCD
headers. Defaults at1024 keep their previous opaque-call debit; smaller quanta have
explicitly revised call costs. Native JSON/numeric allowance values are unchanged.

Snapshot adds only public read-only accountingProfile and cancellationQuantum.
Root/lease/allowance factories and actual-report settlement remain restricted.
Private DEBUG observations record actual invocation options/chunks, not caller
statistics. The deterministic before-publication hook runs outside locks on the
real admitted/allocated node, then the actual handoff checkpoint revalidates health.

New root/mirrored private cases are M0_CORE_001–014 and M0_STORAGE_001–006. The
eight M0_OPT cases link a distinct privileged driver against actual optimized
Core/JSON objects and compiler/package/SDK identity. Neither harness is the public
portable suite or the independently staged ordinary public/negative consumers.
The two new ordinary public refusals protect mutation of the snapshot fields;
constructor controls remain separately enumerated. Public runners retain actual
executables/modules before their temporary build trees disappear.

Exploratory failures are preserved under Evidence/runs/rc1-m0-core-2026-10-29:
outer-sandbox cache denial, nested sandbox denial, a missing test-only Digest
import, a wrong compiler-log stream, and old payload-only assumptions about free
controllers. Old assertions now include control bytes separately while preserving
payload caps, real call allowances, typed errors and reached checkpoints. Exact
stored fixture bytes and historical evidence were not changed to fit the repair.

Final qualification is governed by exact-source run/return records, not the expected
test list or a successful build alone. Other platform/sanitizer/full native lanes,
public carrier retained contexts, S04 delivery, rich hosts and full RC1 remain open.
