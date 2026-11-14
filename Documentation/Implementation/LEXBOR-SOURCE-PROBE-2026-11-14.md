# Pinned Lexbor HTML and namespace diagnostic

The exact source candidate `f4cbbcd91359a0ec9499e3ce7e263de629482d61`
(tree `59f954ce5be055cb5043b2420a98e6830173dc5d`) was retrieved from the
declared Lexbor repository into an isolated temporary checkout. The diagnostic
verifies the commit and the actual bytes against every selected Git blob; it
does not compile ignored or untracked files. Its candidate contains the HTML,
DOM, core, namespace and tag modules plus the POSIX core port: 163 C source
units and 338 source/header/configuration/notice files. The checkout remained
clean and the selected inventory matched before and after both probes.

The actual Mac arm64 debug diagnostic compiles those sources and exercises a
DIV-context, non-scripting fragment parser with tokenizer input validation.
Its direct clang command records the upstream POSIX/static and
`LEXBOR_WITHOUT_THREADS` definitions; it is not an upstream CMake-generated
configuration or a thread-lifetime qualification.
It saves the tree callback installed by fragment begin, wraps it, observes
tokens and forwards each once. It observes both tokenizer and tree error
arrays. The literal probe cases cover a valid fragment, duplicate attributes
with single-byte and whole-input feeds, a comment and a doctype.

**Important configuration finding:** the selected Lexbor parser initializer
enables `keep_duplicate` by default. Under that default, the duplicate-attribute
case in this diagnostic produced no tokenizer error. The strict probe explicitly
calls `lxb_html_tokenizer_keep_duplicate_set(tokenizer, false)`; both feed
schedules then produce a tokenizer error. The first two diagnostic attempts,
which expected an error with the default, failed and are retained. The final
probe includes the default as an explicitly unsafe control, not a Content
acceptance. The initial diagnostic driver bytes were not independently
snapshotted before the later edits; the retained final driver contains the
explicit default control, so the initial failures are not attributed to its
exact source identity. The eventual bridge must configure and test this
behavior rather than rely on the upstream initializer.

The unprefixed diagnostic binary exposed 900 `lexbor_`/`lxb_` globals. A
generated header, derived from that actual inventory, renamed the same set to
`scc_` names. A second diagnostic compiled and ran with all 900 renamed and no
remaining unprefixed Lexbor globals in that binary. A separate test compiled
two 163-object archives, linked **both entire archives** into one process and
initialized a parser from each. The link and execution passed; the combined
symbol inventory contained both expected 900-name sets. These observations
are a namespace feasibility witness on this tuple, not a complete final target,
platform or external-consumer audit.

`Scripts/Native/probe_lexbor.py` and `probe_lexbor_collision.py` are explicit
offline diagnostics; normal package builds do not fetch or generate sources.
They refuse a different revision, dirty source, output inside the source or an
existing output; the collision probe also refuses an altered prefix map. They
do not vendor the engine or generate `Native.lock`. Source, fixtures, selected
dependency, logs, diagnostics and binaries are retained under
`Evidence/runs/lexbor-source-probe-2026-11-14/`.

The actual `CContentHTML` guard remains. The Lexbor source subset and generated
namespace must still be prepared as an owned reproducible target with its full
notice/configuration, allocator and thread closure, exact source/unit hashes
and actual `Native.lock`. The real wrapper must implement finite allocation,
token/DOM allowlists, error checks after every feed/EOF, cancellation, URL and
resource policy, bounded serialization, strict second parse and equivalence.
This diagnostic does not qualify trusted HTML, media, plan admission, a source
envelope, generation, pin or exposure. The Compiler, S04 and separately
distributed Liquid/Vapor integration gates remain open.
