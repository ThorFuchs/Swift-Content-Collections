# Private memory byte cursor

Acquisition now contains a real finite in-memory byte-demand primitive in place
of its previous compile guard. It is package-private: it cannot authorize a
source, create an acquisition session or issue an envelope. It reserves input and
chunk regions under the actual shared ledger, charges source bytes and bounded
copy work, retains emitted chunks after abort, and preserves cancellation or a
prior terminal cause. Its private limits and exact boundaries are recorded in
[the additive profile](../Contracts/acquisition-memory-byte-cursor-v1.json).

`ACQ_MEM_001`–`008` cover demand and EOF, early finish, empty/zero distinction,
shared cumulative caps, late cancellation, idempotent abort and retained leases,
exact and one-below live capacity, concurrent serialized demand, the chunk
boundary and cancellation after EOF. These exercise the actual built private
module; they do not certify an asynchronous source session or native provider.
Original resolve and execution logs, including the sandbox DNS failure, are
retained under `Evidence/runs/acquisition-memory-cursor-2026-10-30`.

The public provider/registry/grant/session/cleanup owners, decoder/extractor
completion, coverage and consistency remain unimplemented. Compiler still has
its own guard and its semantic/admission work remains open; removing the
Acquisition guard does not establish Compiler, seal, accepted generation,
reader or exposure. S04 and rich-host migration remain separate gates.

An actual root Compiler build at this source progressed past the Acquisition
module and stopped at the `CContentMedia` scaffold guard. That failed build is
retained as a distinct observation; it does not establish native preparation or
prove that Compiler would otherwise build.
