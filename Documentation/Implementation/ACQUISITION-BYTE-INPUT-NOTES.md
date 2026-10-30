# Restricted byte input carriers

Acquisition now exposes its existing owned types `ContentByteInput` and
`ContentByteChunk`. Neither has a public initializer. The input is a Sendable
single-iterator AsyncSequence; its iterator stays non-Sendable. Chunks retain
the real cursor lease and expose only a callback-scoped raw-buffer borrow,
not an escaping owned-array alias. The private memory input port checks the
actual shared ledger and operation state after each suspension, enforces
exclusive demand, and refuses completion before cursor EOF. Its local count
observation is not a source envelope.

The additive [profile](../Contracts/acquisition-byte-input-v1.json) specifies
the bounded scope. `ACQ_INPUT_001`–`006` exercise second-iterator refusal,
actual EOF, retained chunks, racing demand/finish, abort and first-cause
cancellation, quota failure, empty input and final lease release. The first
harness build failed because a test attempted to send the non-Sendable iterator
between tasks; the corrected test exercises the actual isolated port, and the
failure is retained in evidence.

The public source-session operation token and authorization/grant remain
unimplemented. This input cannot yet be obtained by a public client. No parser,
JSONStreaming adapter, extractor, source-completion receipt or accepted
source/generation is claimed. Compiler, schema semantics, typed closure, seal,
reader, S04 pin migration, rich-host, native and release gates remain open.
