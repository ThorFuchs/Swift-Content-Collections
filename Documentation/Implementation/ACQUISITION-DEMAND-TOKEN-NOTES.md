# Private byte-demand operation gate

The private memory-input owner can now issue an invocation-local demand token.
The restricted input iterator admits a pull only during the gate's active
operation, checks the same token again after the real port returns, and discards
late results after revocation. One operation may pull several chunks, as the
selected JSONStreaming decoder needs; end is refused while a pull is suspended.
Token identities cannot be forged or exchanged between gates, and their live
regions retain actual ledger ancestry after close. The separate
[bounded profile](../Contracts/acquisition-demand-token-v1.json) preserves the
previous unscoped private test lane without treating it as a completed source.

`ACQ_TOKEN_001`–`009` cover missing active demand, foreign token, overlapping
operation/end, deterministic revocation and cancellation races, the actual
selected JSONStreaming pull across multiple chunks, exact token retention and
late malformed JSON. The combined Acquisition/Formats harness has 36 passing
Swift Testing cases on Mac arm64 debug. The root Acquisition test target adds
explicit test-only Formats/JSON imports; ordinary target edges are unchanged.

The gate is only a private prerequisite. It does not identify a real source or
attempt, issue a scoped host grant, finalize a provider/extractor, close a source
session or create an envelope. The eventual source-session owner must bind the
gate to its actual attempt, exclusively own the decoder and recheck its own
operation before issuing records. Compiler, complete semantic/table/artifact
closure, seal, reader, selected-pin S04 migration, rich host, native and release
remain open.
