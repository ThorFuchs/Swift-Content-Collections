# HTML ownership investigation and public projection boundary

This is a scoped working-tree observation, not a native or release qualification.
The committed base is `d13d46d039ca38cd5432c0b9c3473b04f317edd6` on
`codex/schema-identity-evidence`; substantial authorized changes are uncommitted.
The root lock SHA-256 is
`1aca968ee3c94395459afe259f261779ec84c17d155481f9a92cd3c110c89593`.
The HTML and media target guards remain in place.

## Output ownership

The package-only HTML output owner reserves its finite buffer against the
actual Core ledger before allocation. The result retains that allocation and
its ancestor lease even after the original scope closes. Output is charged
before each attempted append; checkpoints conservatively charge work and obey
the ledger's effective cancellation quantum, including values below 1024.
The bytes are an internal observation, not a qualified representation, report,
or receipt. No arbitrary caller report settles an allowance.

The source-compiled diagnostic linked the real existing Core and JSON objects
with the current C sink; it did not build the guarded HTML target. On the
explicit Xcode 27.2 / Swift 6.4.2 / macOS SDK 27.2 Mac arm64 host it reached
`HTML_OWNER_001`–`005`: output debit and lifetime after close, zero/exact
retention, atomic limit and first cause, cancellation signal and full attempted
debit, and sibling ancestor contention. `HTML_OUTPUT_001`–`006` also passed
against the prepared Lexbor serializer in debug, optimized, and sink/driver
ASan+UBSan builds. The existing Lexbor archive was not sanitizer-instrumented.
Compiler emitted a sandbox macro-loading warning on the Swift diagnostic build;
the linked program ran. Logs, binaries, hashes and failed attempts are retained
under `Evidence/runs/html-ledger-2026-11-14/`.

## Native allocation is not qualified

The prepared candidate is pinned Lexbor `f4cbbcd91359a0ec9499e3ce7e263de629482d61`;
the diagnostic archive SHA-256 is
`36f54a53f5d58d707d58100bab27ce71eda346bfe413347b3e46b626d022bfad`.
In isolated processes a diagnostic-only private allocation hook tracked a
simple HTML fragment. Its successful run made 138 allocation calls, peaked at
1,054,720 tracked bytes including diagnostic headers, and reached zero live
bytes after normal cleanup. A zero cap refused parser creation with zero live
bytes. This one fixture is neither a workload limit nor an RSS guarantee.

One-at-a-time failures were then injected at each of the 138 successful-run
allocation ordinals, with each case in a fresh process. Five cases including
baseline and zero exited zero; 37 exited one; 98 terminated with SIGSEGV.
Among the exit-one cases, several initialization failures left tracked bytes
after the normal `lxb_html_parser_destroy`; case 40 returned a parse failure
and cleaned to zero but the diagnostic intentionally exited one because no
successful document was produced. The fault results describe this specific
diagnostic hook, call schedule, fixture, archive and cleanup path; they are not
an assertion about every parser use. They show that plugging a hard-denying
allocator into the current selected implementation is not safe to ship.

The hook is test-only, installed once inside each isolated process, and is not
connected to Content's ledger. It does not provide production concurrency,
cancellation, ownership, arena reclamation or OOM safety. A successful next
design must either qualify complete upstream failure handling and cleanup or
use a separately reviewed bounded strategy with actual failure and concurrency
evidence; per-task mutation of process-global hooks is prohibited. No strict
wrapper or HTML qualification is claimed from this experiment.

## Public projection and ownership contract

[The public-only example](../../Examples/ExposureProjection/Projection.swift)
constructs a concrete request and consumes an **already issued**
`PreparedContentExposure`. It distinguishes missing, null and string values,
retains the selected `ContentValue` in the string case, and fails on the wrong
kind. It was typechecked as an external module against existing compiled Core,
Storage and JSON modules; it was not run against an issued exposure because no
such issuer exists yet. The cached modules are an observation, not proof of a
clean-source public package build. A separate external negative typecheck
rejected the `PreparedContentExposure` initializer on package protection.
The request itself is not plan admission,
read authorization or proof of any stored value.

The required ownership chain is:

1. **Compiler** admits the real complete plan and binds implementation,
   registration and policy identities. **Acquisition** issues a source
   completion only after every required provider, decoder and extractor tail
   succeeds under the actual attempt and budget.
2. **Schema and Compiler** own semantic evidence and closure; the qualified
   sealer alone issues the accepted generation. **Storage** validates the
   closure and owns the read pin and lifetime. A digest, private artifact pair,
   test root, or caller-supplied report cannot stand in for these issuers.
3. The **Storage exposure preparer** uses that pinned scope and the exact
   requested selections, limits, descriptor and representation policies. It
   verifies full selected membership, builds the corresponding report, and
   issues the immutable exposure only after all required work succeeds. The
   exposure retains the generation and all resident backing/leases; partial
   results and cancellation cannot escape as accepted exposure. Missing,
   present null, and wrong kind stay distinct.
4. The separate **Liquid adapter** may project only the issued exposure. It
   owns bounded synchronous projection and its retained output, with no store
   access or lazy callbacks. Exact keys and numeric policy are explicit; the
   rich system-value contract is not ordinary object projection. The separate
   **Vapor host** chooses trusted registered templates, request policy and a
   fixed reference time and owns its invocation lifetime. Neither dependency
   becomes a root dependency.

The shortest remaining route is genuine minimal-plan admission and public
source opening/completion, followed by real semantic closure, owner-issued
in-memory seal and pinned read scope, then the complete exposure preparer and
an independent public consumer. This sequence cannot skip fixed-graph native
build closure, S04 capabilities required by the selected plan, or required
evidence. Liquid and Vapor remain separately qualified downstream gates.
