# W00–W01 implementation tranche

The branch implements a bounded part of T01/T02. It does **not** complete W01,
any accepted-generation gateway, or the package family. The 31 remaining Core
ownership rows are listed in `core-api-status-v1.json`; their absence is unfinished
implementation, not an upstream excuse. T15 and T19 retain their separate real gates.
The original specification packets and fixture bytes are unchanged.

Core now contains exact JSONKey logical-name wrappers; opaque checked allocation and
digest carriers; distinct concrete/evidence paths; immutable schema/descriptor,
reference/view/facet/representation metadata; and complete resident JSON subtree
handles. Member and scalar access preserve missing/null/wrong-kind distinctions.
The resident constructor checks complete side-metadata coverage and address ownership.
It accepts already-qualified owner inputs: it does not evaluate schemas or certify a
store, manifest, media result or generation. Actual schema derivation, native media,
verified Storage decoding and persistent lifetime authorities remain their owner work.

The synchronous budget port has a package-private shared helper. Executing owners
construct operation roots; there is no public unrestricted ledger factory, global
budget or task-local authority. One mutex protects the full ancestor chain, terminal
cause, leases and escrow. Usage preflights before mutation; cumulative spending never
refunds; leases retain ancestry across close. Public allowances only close or consume.
A named package-only JSON parser invocation calls the actual public parser report API,
clamps finite work/numeric limits, settles aggregate work once, and retains the full
conservative live reservation with the result. Caller reports cannot enter settlement.
Other sibling operations and owner services are not yet integrated. No public schema
report, packageWorkMeter, OperationContext or fictional transform API is used here.

The builtin failure vocabulary follows the S14 stock catalogue. Primary cause,
secondary observations, resource detail and independent candidate/activation/output/
cleanup snapshots are separate. Exit projection preserves unknown-outcome precedence
8 and known output-failure precedence 7. No durable mutation implementation is claimed.
Diagnostic construction stores closed safe fields; the CLI writer and full native
privacy/truncation corpus remain unfinished. Policies contain the fixed S14 aggregate
and local caps; they do not constitute canonical plan/defaults admission or attestations.

## Test boundaries

`Tests/Portable` imports public Core and JSON only, without `@testable`. A separate
`Tests/CoreImplementation` package tests the actual root Core module with `@testable`
for private ledger, escrow and resident ownership behavior. Its test files mirror the
two root Core suites. It changes no ordinary root target, dependency edge or product.
It does not substitute for the staged external consumer. That consumer exercises public
configuration/identity/presence behavior and compiles accepted read-port signatures;
there is no public unchecked constructor to obtain accepted values. Ten separate
negative builds check constructor, mutation and report-settlement access. Private
harness results are never presented as external public API conformance.

The initially active Command Line Tools Swift 6.4 installation compiled Core, but its
SwiftBuild test rebuild could not load TestingMacros; XCTest is absent there. The
installed full Xcode beta has the same Swift compiler build. Its developer selection
is passed explicitly for the final tests, with an explicit matching SDK. The global
xcode-select setting and all deployment floors remain unchanged. Intermediate command
failures and dirty-tree runs stay unqualified and are retained in local evidence.

## Routine scaffold corrections

- Package targets explicitly exclude their existing implementation/readme documents,
  fixing SwiftPM unhandled-file warnings without changing the graph.
- The static audit ignores generated `.git`, `.build` and `.swiftpm` trees for its
  authored-file symlink check. SwiftPM creates symlinks during a normal resolve/build;
  the previous check rejected a real resolved checkout. Normative-file hashes and
  fixture-copy checks remain exact. The return validator still rejects every symlink
  in the evidence bundle.
- The manifest edge scanner handles explicit excludes without mistaking them for
  internal module edges. No historical verifier is edited.

## Remaining work

Complete the pending Core page/payload, artifact/manifest/seal/activation, exposure,
publication and export carriers against their full chapters, then expand their assertions.
Finish the operation-specific ledger adapters and admission services, restricted cleanup,
full diagnostics encoding/truncation, and the remaining S14 counterexamples. Review the
exact obligation-to-assertion mapping rather than promoting whole task families. Native
source/config/symbol preparation (T03), digest domains (T04), Storage codecs/readers,
Schema and acquisition remain guarded. No Native.lock or complete seal/atlas claim exists.
