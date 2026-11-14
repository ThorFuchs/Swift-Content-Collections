# Private plan-section digest observation

Storage can now hash borrowed payload bytes using the exact S13
`scc.plan-section.v1` SCCD domain and its three separately framed parts:
section name, matching payload profile and payload bytes. The private enum
closes the selection to the eleven S13 section/profile pairs. The operation
uses the existing `_ContentDigestSupport`/Crypto implementation and actual
ancestor budget, with finite input, bounded updates, pre-admitted scratch,
full unreported-call debit and a retained result lease.

This is a byte observation only. It does not validate SCCV, parse a typed
section, establish metadata/content classification, resolve any registry or
issue a section revision, `AdmittedContentPlan`, completion receipt or seal.
In particular, arbitrary bytes and the historical ordering illustration are
not admitted plans. No public API or product is added and the Compiler guard
is not removed.

The actual private Storage implementation harness exercised three independent
Python-generated SHA-256 framing vectors, all eleven section/profile names,
zero/exact/local/ancestor bounds, retained ownership and cancellation after
Crypto admission with full debit. Three `PLAN_SECTION` tests and the affected
30-test SCCV/byte-tree/continuation/plan regression set passed. An external
typecheck imported the built Storage module but could not access the private
section type; this is not a clean staged external consumer. The root Storage
target built on its actual selected lock. The actual root Compiler target build
still failed at the unimplemented `CContentMedia` guard; no native closure or
`Native.lock` was produced. Original logs, source/fixture/lock identities,
test binary and generated vector script are retained under
`Evidence/runs/plan-section-digest-2026-11-14/`.

Full typed plan lowering, all eleven admitted section codecs, frozen registry,
effective policies, native/URL/HTML closure and complete Compiler admission
remain open. Source envelope, semantic closure, sealed generation, pinned reader
and real exposure are not supplied by this primitive. S04 and the separately
distributed Liquid/Vapor integrations remain visible gates.
