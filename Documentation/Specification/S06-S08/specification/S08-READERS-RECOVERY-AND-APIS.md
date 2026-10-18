# S08 Reader isolation, recovery boundary and public API targets

## Read isolation and retention

An active read captures one verified manifest, its authority and a generation lease in a backend-coordinated selection/pin operation. There is no interval in which GC may delete the selected generation before its pin is registered. Collection/descriptor/reference/view/resource preparation never re-reads the active pointer to choose a newer generation.

An explicit .generation(id) read may open any authorized retained verified seal, including a sealed candidate that never activated. Its scope metadata exposes that selection disposition; this is not an active/current claim. Missing, retired, discarded, corrupt or unsupported generations fail explicitly. Active selection must never fall back to newest-sealed or last-readable without an authored recovery transition.

Prepared handles retain immutable regions and the shared generation lease. Parent-scope close rejects new I/O, settles in-flight preparation and leaves already returned resident handles usable. The last retained handle releases its live lease; plain IDs, reference metadata and serialized continuations do not pin. S09 must make multi-process pin registration, crash reclamation and GC protection concrete. A process-local counter cannot justify cross-process safety, and guessed wall-clock expiry cannot delete possibly live readers.

GC must preserve closure reachable from active generations, live pins, retained history, protected sealed candidates, in-flight durable preparation/activation and idempotency records that require it. Shared raw blobs remain until every retaining semantic artifact is unreferenced. Removing a candidate's scratch cannot remove a shared sealed blob. Collection is a qualified storage operation, not an implication of dropping a Swift value.

## Required recovery outcomes

| Crash/failure window | Logical requirement |
|---|---|
| running/closing/prepared before seal | Old active token/pins unchanged; incomplete candidate scratch not current |
| during seal persistence | Either a fully verified retained seal or incomplete noneligible preparation; never fabricated seal |
| after seal before activation | Old active token; candidate remains explicitly inactive |
| activation not committed | Old token/pins; request disposition supported by backend journal |
| activation committed, ack lost | New token/pins and request receipt together; retry/status resolves original decision |
| after later generation activates | Earlier request receipt remains historical; retry cannot select it again |
| corrupt/missing active artifact detected | Explicit integrity failure and audit; no partial serving or silent fallback |
| after content activation during publisher deploy | Content generation stays valid; publisher recovery is independent |

A qualified persistent backend must recover to a complete old or new state under its stated fault model, never mixed data/schema/pointer. S09 specifies SQLite configuration, transaction boundaries, external-blob protocol, fsync/rename assumptions, fencing/leases and recovery scans. The old Python SQLite experiment is limited prior evidence, not certification of the future native backend or power-loss behavior. Unsupported targets get explicit capabilities rather than unsupported durability claims.

## API targets and dependencies

| Owner/type | Intended surface |
|---|---|
| Core: ContentStoreID, ContentBuildID, ContentGenerationScopeID, ContentActivationRequestID | Opaque allocated IDs or exact scope-name wrapper; no unchecked accepted-generation construction |
| Core: ContentBlobID, ContentArtifactKind, ContentArtifactRecord | Versioned raw-byte identity and typed immutable record descriptor with verified dependencies |
| Core: ContentGenerationManifest | Immutable catalog/evidence/authority/closure metadata; bounded getters |
| Core: ContentDurabilityProfile | processResident / qualifiedPersistent plus backend profile revision and limitations |
| Core: ContentSealVerification / SealedContentGeneration | Controlled manifest/closure/issuer witness; immutable sealed input, not current selection |
| Core: ContentActiveState | Store/scope/epoch/generation?/authority snapshot token |
| Core: ContentActivationReceipt | Bound request plus predecessor/result state and commit-profile evidence |
| Compiler: ContentGenerationAcceptancePolicy | Independent coverage/consistency/schema/semantic/product/durability predicates |
| Compiler: ContentGenerationEvidence | Typed current-build stage evidence plus validated adoption records |
| Compiler: ContentCandidateSession / ContentCandidatePhase | Coordinator-owned mutation and bounded status; no public set-phase/mark-success escape |
| Compiler: ContentGenerationSealer | seal(candidate) async throws -> SealedContentGeneration, only after controlled gate/Storage availability witness |
| Storage: ContentGenerationStore | captureActive(scope:) async throws -> ContentActiveState; activate(sealed,expected:requestID:policy:) async throws -> ContentActivationReceipt; activationStatus(requestID) async throws -> ContentActivationStatus |
| Storage: ContentActivationStatus | committed / definitelyNotCommitted / pending / unknown, with explicit expiry restrictions if supported |
| Storage: ContentReader / ContentReadScope | Existing generation capture/pin and bounded preparation APIs; no build/evaluator dependency |

The activation signature is shorthand for an immutable ContentActivationRequest; the request's fields are stored/bound before execution. A policy argument is a host-registered admitted activation-policy identity, not a Compiler implementation type. Storage and its backend depend only on Core immutable data and Storage contracts. Compiler uses both; Core imports no mutable store or Compiler code.

Third-party store backends implement public Storage byte/transaction capabilities and return unqualified data/reports. Package-controlled Storage gateways verify them and issue accepted handles. The exact backend protocol and preparation/writer ports are S09 work; no circular dependency or unchecked public seal constructor is an acceptable shortcut. Facade exports remain explicit aliases/forwards.

## New error codes

candidateClosed; concurrentCandidateOperation; evidenceMismatch; incompleteGeneration; artifactEncodingInvalid; artifactClosureIncomplete; artifactDependencyCycle; sealUnavailable; unsupportedDurabilityProfile; activationConflict; invalidActivationRequest; activationEpochExhausted; activationOutcomeUnknown; generationAlreadyActivated; generationUnavailable; authorityTransitionInvalid. Existing integrity, limits, cancellation and generationMismatch errors retain their meanings. S14 defines diagnostics and commit-disposition envelopes; required disposition cannot be lost in generic error wrapping.

S08 closes the logical lifecycle and identity decisions. It does not finish physical store schemas, page formats or crash qualification; INTEGRATION-GATES.md explicitly carries those into S09 and the implementation handoff.
