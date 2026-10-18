# Swift Content Collections: S06 and S08 specification

Version 0.1 • 18 October 2026 • specification milestone; implementation qualification pending

This packet specifies references/views (S06) and candidate/generation lifecycle, manifest and exact artifact identity (S08). It continues the scope programme toward a full SwiftPM repository scaffold and a Codex implementation handover. The repository is not yet implementation-ready.

The [previous S03/S05/S07 packet](evidence/Swift-Content-Collections-S03-S05-S07-Specification-v0.1-2026-10-18.zip) is included unchanged. That archive contains S00–S02 unchanged, the original scope programme and all original source artifacts. Extract the nested packets to review earlier normative chapters; their full inherited rules continue to apply. Current documents add contracts rather than silently rewriting the evidence.

## Reading order

1. [Decisions and reconciliation](DECISIONS.md).
2. [S06 identities and references](specification/S06-IDENTITY-AND-REFERENCES.md), [views](specification/S06-VIEWS.md), [dependencies and APIs](specification/S06-DEPENDENCIES-AND-APIS.md).
3. [S08 candidate and seal](specification/S08-CANDIDATE-AND-SEAL.md), [exact encoding and identity](specification/S08-ENCODING-AND-IDENTITY.md), [manifest contract](specification/S08-MANIFEST.md), [activation](specification/S08-ACTIVATION.md), [read/recovery boundary](specification/S08-READERS-RECOVERY-AND-APIS.md).
4. [API ownership](API-OWNERSHIP.md), [integration gates](INTEGRATION-GATES.md), [qualification plan](QUALIFICATION.md), [source evidence](SOURCE-REGISTER.md), [validation record](VALIDATION.md).

Public Content-prefixed names and signature tables are implementation targets, not compiled declarations. MUST is required, SHOULD permits a documented exception, MAY is optional. Semantic contracts are settled for this milestone; actual JSONTransform bindings, storage implementation, backend versions and external-consumer qualification are separate exit gates.

## Key outcomes

- Stable entry identity, generation-local location and view occurrence position are separate. Required references resolve before sealing; cyclic relationships do not imply recursive expansion.
- Views store references to existing qualified entries. Stable and explicitly generation-local views have distinct lifetime contracts; transformed JSON becomes a new owning target.
- Sealing freezes a complete candidate. Activation separately commits generation selection and schema authority against a store/scope/epoch/authority token, with idempotency and ambiguous-commit handling.
- Exact-value encoding preserves decoded scalar identity, exact decimal value, array order and object member order. It uses the sibling's public bounded number rendering rather than another decimal engine.
- Manifest and artifact closure have versioned fields, hash domains and a non-circular identity scheme. S09 still must specify physical paging, transactions, blob durability, leases and recovery mechanics.

The unchanged package graph still has 16 root products. The cumulative API register retains all prior owners. No new Swift or Python architecture proof is run; fixture encoding, hash and document checks are documentary QA only. See validation-result.json for actual checks and QUALIFICATION.md for planned runtime work.

Next: S09 persistence, bounded read preparation and recovery. S04 waits for the actual public JSONTransform contract; independent S10/S11 backend selection and S13/S14 authoring/limits can proceed in their assigned order. The final S15/S16 scaffold and Codex handoff remain later milestones.
