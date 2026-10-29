# RC1 foundations: current work

29 October 2026. The owner authorized continuing Content implementation while the
accepted upstream1.8 request is being built. Full RC1 and the earlier scoped Mac
preview remain the intended scope. Input-scale proposals are still pending; the
discussion roadmap is not yet committed as a complete schedule.

S04 is delivery/qualification pending. The upstream acceptance is reported by the
owner, not proof of a product, codec, membership channel or a new selected lock.
T15 remains gated. Native/rich-host/public semantic completion remains open.

## F01 / RCA-03: exact Git byte preservation

D02 is applied as a reproducibility correction to the existing immutable-byte
contract. No specification or fixture expectation is superseded. All working
originals,1025 historical inventory entries and153 convenience fixture entries
retain their exact existing bytes and hashes. The old Git blobs normalized20 CRLF
files to LF; a clean old checkout therefore failed the immutable audit despite a
clean status. The inventories are the original authority, not those bad blobs.

The final attribute rules disable text conversion for the immutable specification
and fixture trees, plus authored test fixture directories. Re-stage exactly the20
already retained originals. `git-byte-correction-v1.json` binds old normalized
blobs, original physical hashes and corrected blobs; its check requires the old
bytes to equal only CRLF-to-LF conversion of the original. No source reconstruction,
target alteration, expected-hash replacement or new fixture is involved.

`Scripts/audit_git_bytes.py` compares actual committed or staged blobs against both
unchanged inventories. Its old-revision refusal is a required negative witness;
the repaired index/commit and a real fresh clone must pass. This complements the
working-tree scaffold audit and does not claim Swift/runtime qualification.

Ordinary `git add` retained the cached normalized blobs; the index auditor
correctly rejected them. Explicit `git add --renormalize` under the new attributes
then admitted all1178 exact blobs. Both attempts remain in the evidence. The
unscoped Git whitespace check flags the intentionally preserved CRLF fixtures;
retain that refusal and use the immutable byte inventories for those files. The
separate whitespace check of authored code/control documents passes. No global
whitespace setting or fixture content is changed to silence the observation.

Original command logs, before/after source hashes, old failure and corrected-index/
commit/fresh-checkout results belong under `Evidence/runs/rc1-m0-2026-10-29`.
Only passing actual final checks can close RCA-03. The final commit/checkout
identities are recorded there after the source commit, avoiding a self-referential
commit claim here. F02/F03 ledger/quantum repairs remain pending in this tranche.

F01 is now verified at `92e52beae9e1c92b17ed90c11369787119f6572f`: a real
clean clone passes both byte and scaffold audits for all1178 inventory entries;
the nine-pin lock and both original inventories are byte-identical to the reviewed
CC08 baseline. [Current scoped status](rc1-foundations-status-v1.json) separates
that completed static correction from pending F02/F03 and runtime/release work.

The inherited shell SDKROOT pointed to CommandLineTools. The initial discovery
showed that setting DEVELOPER_DIR alone did not replace it. Final foundation checks
explicitly use full Xcode.app, its Swift6.4.2 toolchain and MacOSX27.2 SDK, with
SWIFTCI_USE_LOCAL_DEPS unset. No global developer selection or deployment floor is
changed. This static repair requires no Swift rebuild; earlier binary/runtime
evidence retains its own exact source and tuple scope.

F02/F03 implementation now uses the explicit scc-budget-ledger-v2 refinement. See
[Core control notes](RC1-CORE-CONTROL-NOTES.md) and [the current register](core-control-status-v2.json).
Their exact-source run/return records govern qualification; full M0/F04 and all
release gates remain open. No upstream1.8 delivery or lock migration is inferred.
