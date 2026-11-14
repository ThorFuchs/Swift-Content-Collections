# Reproducible Lexbor preparation candidate

The private preparation tool now turns the exact selected Lexbor checkout and
the previously exercised symbol diagnostic into a finite reviewable candidate.
It verifies the selected Git blobs and the real unprefixed/prefixed diagnostic
binaries, rejects a changed prefix, preserves the upstream LICENSE and NOTICE,
and writes a fresh source tree with a generated prefix header and an explicit
modification notice/include at the beginning of each of its 163 C source units.
The other selected files are copied exactly. This is an offline explicit tool;
normal builds do not fetch or generate native code.

Two independent preparations produced the same 339-file manifest SHA-256
`e9dd35d19b98111a77abcc3bd469033c5d6164d50761c022fc7de843017601e6`.
The candidate and its manifest remain in the local evidence, not the shipped
target. They are **not** a `Native.lock`, qualified vendor closure or accepted
HTML implementation. The first preparation preceded the final binary-symbol
recheck hardening; its exact generator bytes were not independently retained.

The actual prepared 163 C units compiled on the Mac arm64 debug tuple without
a compiler-injected prefix include. The resulting complete archive passed the
prior strict-duplicate/parser diagnostic and linked alongside the complete
unprefixed 163-object archive; both parsers initialized and were destroyed.
The parser binary had all 900 expected prefixed Lexbor symbols and no original
or unexpected globals. The side-by-side binary had both exact 900-symbol sets
and no unexpected globals. This is a diagnostic link, not the final package or
an external-consumer namespace audit. The first attempt ran both parsers but
failed its all-symbol assertion because a normal archive link omitted unused
objects; its results are retained. The final probe explicitly links the entire
archive. The first probe script was edited after that failed attempt, so its
exact initial script bytes were not independently retained.

Negative controls refused a different source revision, an existing output,
an incomplete source probe, modified prepared source and an unexpected nested file. No source or parent
working tree was reset. The selected upstream checkout and prepared source
remain distinct; no root dependency, target graph, original packet or media
guard changed. Exact source/fixture/command identities, prepared bytes,
diagnostic archives, binaries and original logs live under
`Evidence/runs/lexbor-preparation-2026-11-14/`.

Before moving this candidate into `CContentHTML`, the actual source-unit/config
closure, namespace and notice process need final review and `Native.lock`;
allocator/thread bounds and the strict Content wrapper remain unimplemented.
The wrapper must explicitly disable Lexbor's default duplicate retention,
enforce token/tree/error and budget/cancellation policies, and complete URL,
serialization and second-parse equivalence. The HTML/media/URL/Compiler guards,
plan/source/seal/read/exposure chain and separately distributed Liquid/Vapor
gates remain open.
