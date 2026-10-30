# Root descriptor wire evidence handoff

The private Schema owner can now request the existing Storage root annotation
wire codec from its actual successful root evidence. The returned private wrapper
retains the Schema evidence and Storage byte owner together, checks request
identity and the actual receiving ledger, and preserves live ancestry after
close. This is a narrow invocation and ownership binding, not an accepted
ContentDescriptor or an artifact/semantic closure. Authority revision and
descriptor ID remain proposals; package adapters remain trusted implementation
code rather than an adversarial sandbox. Its additive contract is
[root-descriptor-wire-evidence-v1.json](../Contracts/root-descriptor-wire-evidence-v1.json).

`ROOT_WIRE_001`–`004` cover real native reports and retained owners, replay,
foreign ledger, unsupported annotation, closed ledger, cancellation and first
cause. The initial focused run failed because the test encoded a literal
backslash-u rather than the intended Unicode escape; that original failure and
the corrected run are kept separately under
`Evidence/runs/root-descriptor-evidence-2026-10-30`.

The Compiler target still has a deliberate scaffold guard and depends on the
unimplemented Acquisition/native targets. This bridge is not Compiler evidence
or complete provenance. Full semantic ownership, nonempty facets/associations,
typed table/artifact closure, admitted plan, seal, accepted generation and
pinned reader remain open. Actual S04 and rich-host migration remain gates.
