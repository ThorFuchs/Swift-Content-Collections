# S08 Candidate progression and sealing

Compiler owns build coordination and the generation acceptance gate. Core owns immutable manifest/seal read types. Storage owns artifact availability/durability and active selection. There is no dependency from Storage to Compiler.

## Admitted scope and candidate

Every build names one ContentGenerationScopeID in one ContentStoreID. Its plan captures the complete ContentActiveState token and selected schema authority before acquisition, then declares all owning targets, removals, sources/branches, views, semantic rules, required representations/resources, dependency scopes, consistency/coverage requirements and finite budgets. Multiple independent scopes are independent transactions; V1 references/views cannot silently span their active pointers.

The candidate receives unique ContentBuildID and ContentGenerationID before materialization. A generation ID is allocation identity, not manifest digest or activation sequence. Every generation-local address uses that allocated generation. No build can reuse a previous generation ID for different bytes, a failed retry or a rebased plan. A retry is a new build/attempt unless the exact original operation is being resumed under its explicit immutable staging contract.

ContentCandidateSession is a coordinator-owned actor. Its phase is planned -> running -> closing -> prepared -> sealing -> sealed, or failed/cancelled. Running can concurrently acquire, materialize and qualify independent stages under the admitted DAG. Progress labels such as schemaQualifying describe activity; they are not exclusive global states. Sealed is terminal for candidate mutation. Active/superseded are separate store selection history and never mutable fields inside the seal.

Closing stops new unplanned work and settles all required producers, queues and admitted staging. Prepared means complete artifact candidates and all pre-seal evidence are available, not that a seal has been issued. Sealing is exclusive across suspension; duplicate seal/write attempts fail concurrentCandidateOperation or candidateClosed. Failure/cancellation latches the primary cause, aborts producers and performs bounded cleanup. It cannot publish a partial collection or change active schema pins.

## Acceptance gate

The gate verifies all of these against the exact immutable plan/build:

1. Host authority and admitted profile identities; no pending source expansion or unexpected required node.
2. Completed source envelopes with provider/decoder-or-direct/extractor terminal evidence, honest selected/whole scope coverage and F02 branch delivery. Useful prefixes and transform EOF do not substitute for this evidence.
3. Actual source consistency facts satisfy the authored independent predicates. Digests/ETags or completed joins cannot invent a coordinated snapshot. Any freshness requirement is separately attested; historical source completion does not mean latest-at-activation.
4. Every required materialization settles with its authored root mode, complete extent/order and bounded accounting. Conditional absence is an explicit planned result, never a missing receipt.
5. One target schema authority per owning root, complete validation/descriptor evidence and bootstrap weakness acceptance where applicable. Newly inferred pins are proposals only.
6. Identity uniqueness/index coverage, required reference resolution, complete required view membership/order, facets, bodies/resources and representation/context qualification.
7. Sound positive/absence/membership dependencies and current-build reuse adoption evidence; no copied old-build receipt masquerading as current completion.
8. Every referenced artifact is immutable, length/digest/codec-checked and available under the required backend durability profile; no candidate-temporary path or mutable buffer remains authoritative.
9. The manifest inventory/catalog/evidence sets close exactly over the declared required products, with explicit dispositions for optional products and no hidden undeclared work.

The required receipt set is compared as a typed set, not merely counted. A missing, duplicate, wrong-issuer, wrong-stage, stale-plan or wrong-input-version receipt fails evidenceMismatch. Native registered stages/backends are trusted host code; controlled constructors and hashes do not establish an in-process sandbox or eliminate backend bugs.

## Evidence and artifact closure

ContentGenerationEvidence retains typed source, fan-out, materialization, schema, identity/reference/view, representation/resource, dependency and accounting receipts. Each records issuer/profile revision, build/plan/stage, input scope/revisions, terminal outcome, output identities and bounded limitations. Public boolean summaries are display only. Custom stages return reports to the controlled coordinator, which admits evidence; they cannot mint an accepted seal directly.

The sealer freezes all payload bytes and kind-specific metadata, verifies the artifact inventory as described in S08-MANIFEST, and obtains a Storage availability/durability witness. It then encodes/verifies the immutable manifest and issues SealedContentGeneration plus ContentSealVerification. A seal includes store/scope/generation/build identities, manifest revision/blob identity, acceptance/verifier revision, required backend profile and closure witness reference. Its constructor is package-controlled.

The manifest contains pre-seal evidence, not its own final seal receipt/digest. The seal attestation is an external verified record over the finished manifest and closure, preventing a hash fixed point. It is an issuer-controlled local attestation, not a digital signature or third-party proof. External import must re-admit bytes/evidence under a declared trust policy; a JSON true flag or matching digest cannot authenticate the issuer.

## Mutation and activation boundaries

After sealing, values, catalogs, descriptors, indexes, references, view order, schema proposals, evidence and representations cannot change. Deduplicated storage may move verified identical bytes under its qualified protocol without changing identity; readers never observe a mutable candidate path. Activation rechecks selection/authority and availability eligibility but cannot repair or edit the seal.

A sealed candidate may remain inactive, be explicitly read, be retained/discarded by policy or lose activation CAS. It does not become current merely because it is newest on disk or passed validation. A changed predecessor requires a new build/requalification; no silent amendment of expectedActive or schema pin state is permitted. Reuse within that new build follows the dependency rules and allocates new generation-local metadata where required.

Sealing work itself is bounded: artifact/edge/receipt counts, traversal depth, encoded bytes, digest work, diagnostics, staged live retention and cleanup. The closure verifier must not recurse forever on cyclic references or malformed artifact graphs. Exhaustion fails the candidate. Logical entry cycles remain finite relation data; artifact dependencies have a separately checked acyclic representation.

## Failure disposition

Before activation, every failure leaves previous active content and authority unchanged. Cleanup can release owned scratch only after confirming it is not shared by a seal/pin/retention record. Failure after an activation request is governed by commit disposition, not a blanket rollback claim: S08-ACTIVATION defines ambiguous acknowledgements and cancellation. Website/file/CDN publication is a separate host transaction and cannot be reported as completed by content activation.
