# Bounded HTML serializer output prerequisite

`CContentHTML` now contains a private, allocation-free output sink for the
future serializer wrapper. Its caller supplies and retains a pre-admitted
buffer. The sink enforces the S10 inclusive 8 MiB representation ceiling and
the caller's tighter limit, checks a synchronous nonescaping checkpoint before
work, at most every 1024 copied bytes and before publishing a length, and
refuses overlapping input and callback reentry. Limit, cancellation and invalid
checkpoint outcomes remain distinct; the executing owner retains the detailed
ledger cause. A failed write or late cancellation cannot publish a successful
length. Partially written bytes remain in the trusted caller-owned buffer and
must be discarded on failure.

This sink does not reserve a Core ledger lease itself, meter native allocations,
parse or qualify HTML, verify a two-pass tree, issue a representation receipt
or expose a public product. The future owner must reserve and retain the actual
buffer, bind its checkpoint to the real ledger, and map failures without
discarding their original cause. The `CContentHTML` scaffold remains in place.

The actual source was compiled directly with the prepared pinned Lexbor archive
on Mac arm64. `HTML_OUTPUT_001`–`006` passed in debug and optimized builds,
covering exact/zero limits, latched limit and callback failures, cancellation
inside a multi-quantum copy and before finish, reentry, overlap and actual
Lexbor fragment serialization with exact and insufficient output bounds. A
sanitizer-linked driver also passed. **Only the sink and test driver were
instrumented in that sanitizer build; the prebuilt Lexbor archive was not.**
The sink object's three externally defined globals use the `scc_html_` prefix;
this is not a full native or external-link namespace audit.

Fresh root builds still stop at the native scaffolds: the Compiler build
reached `CContentMedia`, and the direct HTML-target build reached
`CContentHTML`. No source/target/lock gate was removed. Exact source,
archive/fixture/lock identities, commands, binaries and logs are retained in
`Evidence/runs/html-bounded-output-2026-11-14/`. The native allocator and thread
closure, strict Lexbor wrapper and duplicate-attribute policy, URL/resource
checks, second parse and equivalence, full native inventory/`Native.lock`,
plan/source/seal/read/exposure and separate Liquid/Vapor gates remain open.
