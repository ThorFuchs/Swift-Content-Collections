# First authored-schema producer lane

Successor to4df69ee, implementing a genuine bounded native Schema producer through
the selected public engine. Five existing Schema owners now have partial real
declarations: definition, policy, compiler, compiled snapshot and evaluation.
The actual public path is compile(authored boolean/atomic-root definition), then
evaluate(exact JSON). It produces real immutable native compiled/evaluation data,
not an accepted Content descriptor, semantic generation or exposure.

The explicit profile schema-authored-root-v1.json accepts only root atomic
keywords and booleans. Public root nodeWithReport validates the closed keyword
set, avoiding an approximate schema walker. Subschema-bearing keywords remain
unsupported; nested x-content inside const/default/examples is ordinary data.
Type assertions still use the real exact JSONSchema engine, including integer.
No decision is made about Content's separate declared-type summary vocabulary.

Core's package-only pure report port has private nonce/escrow state and closed
Schema compilation/evaluation/inspection roles. Only the private Schema adapters
invoke it on public call paths, with actual compileWithReport/validateWithReport/
nodeWithReport calls. Public callers cannot supply reports, callbacks or backends,
and cannot construct compiled/evaluation handles. This is trusted internal code,
not a sandbox against malicious same-package source. Report provenance is the
owned invocation and audited adapter, not the report's publicly constructible type.

This profile deliberately keeps conservative64/32/8MiB native reservations rather
than reported peaks. Its work ceilings64M/8M/262144 and effective native options are
explicit; S14 history and old numeric policies are unchanged. Native failures keep
full debit. Actual false verdicts settle once before terminal data rejection. All
output aliases retain actual Core regions after close. No lock crosses a native
call or owner loop; every owned comparison checks/charges at each byte.

Root strings/nullable observations are candidates only. Complete schema identity,
registry/semantic revisions, origin/variant evidence and full descriptor issuance
still belong to future owning gateways and canonical codecs. No identity is
invented just to construct a Core descriptor. Child/reference/applicator/inference/
freeze/declaration/format/semantic profiles remain unsupported. Native result
validity alone does not certify a target, seal, publication or HTML placement.

The separate private harness imports actual root products; tests are mirrored
from the existing ContentSchemaTests target. Only test-target dependencies grow;
16 products/27 ordinary implementation targets/17 root tests/239 owners and all
nine selected pins stay fixed. Compiler/native/full root guards remain visible.
Exact final source, compiler options, reached IDs and binaries govern acceptance.

Qualified scope:11 private Schema and100 Core regression methods; independent
public Schema5 runtime markers/4 ordinary refusals, public Core8 markers/72
ordinary refusals, and2 separate actual same-package Schema constructor refusals.
Initial static and public-driver failures are preserved and corrected. The latter
reached runtime but never satisfied its negative controls. Current exact receipts,
source equivalence and original binaries/logs live under Evidence/runs/schema-
authored-producer-2026-10-29. Full P01/Schema/in-flight native fault and RC1 gates
remain explicitly open; these assertions do not qualify every inherited scenario.
