# Reader prerequisites: source review and next bounded slice

Source reviewed: `d96fda30861e10e4e431d252589e29b44a2f34dd`, tree
`d5d3d5846366d41a7fc68970c27cd25b765e13e1`; Mac arm64. This is a
source review and work plan, not new runtime qualification. The tracked tree
was clean when reviewed; `Documentation/Planning/` and
`Documentation/Specification/S15.zip` were already untracked and were not
changed. The lock digest remained
`be3f36fcff415a00ff71e6044abf26f7676dfaa5b0a39c0831154848aae10152`.

## Ready prerequisite: Core page ownership

`Sources/ContentCollectionsCore/Pages.swift` currently creates temporary
position arrays with `map` in the record and view constructors before calling
`retain`. Catalog construction similarly materializes UTF-8 key arrays and
compares them before the page region is reserved, and its byte comparison is
not charged per byte. This is a source-identified accounting concern; existing
CC01 checks exercise carrier invariants, not evidence that the complete real
read path has admitted these allocations. Fix by validating positions as an
iterator or directly in the existing pass, and comparing exact UTF-8 with
metered, cancellable fixed-state iteration. Reserve page-owned storage before
any new controllable allocation, using checked bounds and the actual read
ledger. Preserve ordering, generation, limit and empty-page semantics.

The same file's `ContentPageContinuation` retains bytes and name-bearing
binding data without storing an explicit resident region. Its package
initializer only checks a bounded header and position; it explicitly delegates
full parsing and verification to the not-yet-implemented Storage SCCC owner.
The Core fixture that invokes it with six header bytes is a carrier-invariant
fixture and is not an SCCC verification witness. Before real issuance, transfer
an independently admitted token region with actual ledger ancestry to the
carrier, including all retained owned binding data. Token copies must retain
that region after scope closure; that token region must not retain or fabricate
a generation pin. Preserve the public read-only shape and restricted issuer.

Qualify with actual Core-module tests for zero/exact/overflow admission,
large/common-prefix exact UTF-8 ordering and cooperative cancellation, foreign
ledger and generation refusal, token alias retained-byte release after close,
no token-created pin, and failure before publication. Update the existing
fixture/harness mirror explicitly. An ordinary public negative access check
and a separate same-package constructor control are required; neither is a
substitute for a staged external reader consumer.

## Next Storage codec and reader integration

S09 `S09-READS-AND-CONTINUATIONS.md` fixes the SCCC-1 frame, exact binding,
position and checksum. A private Storage codec can reuse existing bounded
byte/UTF-8, JSON key admission and `_ContentDigestSupport` SCCD/Crypto owners.
It must verify the complete frame, length, checksum and independently expected
store/scope/generation/selection/definition/order/read-profile and population;
a checksum is not a signature, read grant or pin. Keep parser scratch and
returned token regions pre-admitted under the actual ancestors. A complete
private codec is still not a reader, generation or accepted exposure.

Then actual memory-store selection/pin and read-scope lifetime must be wired to
real verified seal/read-catalog data. The atomic selection-and-pin boundary,
close-versus-result commit, retained handle pin and last-release behavior need
real owning tests. Complete subtree preparation still requires actual descriptor
and node-semantics closure for every exposed node. Compiler's complete admitted
plan/acceptance and Storage's complete manifest/seal/catalog are prerequisites
for a genuine accepted generation; private root/directory and identity-index
closures cannot substitute for them. No package test constructor or token
checksum may mint a seal or exposure.

## Current execution boundary

The shared volume had approximately 2.9 GiB available at the start of this
review and a separate native adapter build was reported in progress. No heavy
new build, cache deletion or evidence removal was started. The next code slice
and its executable checks remain not run; retain current evidence. The actual
S04 upstream delivery/qualification and rich Liquid/adapter/Vapor integration
remain separate gates. Full native, platform and RC1 qualification remain open.
