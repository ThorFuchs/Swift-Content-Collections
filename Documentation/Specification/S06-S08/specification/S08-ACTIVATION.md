# S08 Activation, schema authority and commit disposition

Activation is a separate Storage transaction over one store/scope. It consumes an eligible immutable seal as input, not mutable candidate buffers. It does not rerun a transform, acquire remote content, edit a manifest or deploy publisher output.

## Captured active state

ContentActiveState is an immutable snapshot: storeID, scopeID, selectionEpoch:UInt64, generationID:ContentGenerationID? and authorityRevision:ContentRevisionID. It captures active selection and the complete schema pin/tombstone ledger consistently. Initial state is epoch 0, generation nil and the deterministic empty-authority revision. Epoch increases on every committed selection/authority transition; overflow is activationEpochExhausted, never wraparound.

The candidate seals against this full token. Comparing only generationID is insufficient if selection/authority changes and an old ID is selected again. IDs/tokens are not permissions or leases. The host still authorizes activation in the same scope. Authority updates cannot bypass this token; independent pin writes and per-collection activation are prohibited.

V1 creates a new generation for every new activation transition. A generation can activate at most once, except that retrying the identical request returns its prior receipt. Rolling back to an old generation, clearing active state or deleting pins is not an implicit ordinary operation. A future administrative recovery protocol must advance the epoch and preserve audit; automatic fallback is forbidden here.

## Request and transaction

ContentActivationRequest binds requestID, sealed generation/manifest revision, expectedActive token and activation-policy revision. The key is unique in the store; same key with different bound arguments fails invalidActivationRequest. Concurrent duplicate requests share one serialized journal/transaction decision or return a bounded pending disposition; they cannot each commit independently. The expected token must equal the sealed manifest's precondition; a caller cannot attach a newer token to an old seal.

Within one backend-qualified atomicity boundary:

1. Check the idempotency record. An identical previously committed request returns its original receipt before applying a fresh CAS check. It does not claim that generation is still current.
2. Verify the seal/manifest/closure eligibility and admitted authority transition, including durability profile and current activation authorization/policy. No dangling staged blob may become reachable.
3. Compare current full active token with expectedActive. Mismatch returns a known noncommit activationConflict with the current token; it does not invalidate the historical seal.
4. Commit the manifest/seal registration, generation catalog state, schema pin/evolution/tombstones, new active pointer, incremented epoch and durable idempotency receipt together. The resulting authority revision must match exactly the accepted pin state.
5. Return ContentActivationReceipt containing request/store/scope/generation/manifest identities, predecessor/result tokens and commit evidence under the backend profile.

Artifact durability can be established before the atomic metadata commit; an external blob strategy is permitted only when S09 proves persistence and exclusion from GC throughout this handoff. Atomic pointer update alone cannot make external bytes durable. A process-local actor is not a multi-process crash-atomic store. S09 will choose the concrete native transaction/blob protocol; the in-memory reference backend reports processResident only.

## Schema pin transitions

An initial bootstrap can seal while the current pin is absent, but its proposed pin becomes authority only with activation. Two competing bootstraps from the same token may both seal; exactly one may commit. The loser must create a new build against the winning frozen pin or explicit authorized evolution. No rescue re-inference is performed.

A refresh carries the exact selected frozen schema identity. Evolution includes old-pin precondition, new schema/profile, compatibility/strength delta and complete target requalification. Removing a collection from the active catalog requires an explicit scope removal; its pin/name remains tombstoned. Reintroducing that same logical collection cannot silently bootstrap from empty state: it uses the retained authority or an explicit authorized evolution. This prevents accidental authority reset by remove/re-add.

Changing scope identity is a separately authored namespace transition, not a way to pretend old same-scope references stayed valid. V1 has no atomic activation across independent scopes. Publisher hosts needing a multi-scope release must bind explicit generation IDs and own a separate release protocol.

## Failure and cancellation

Before transaction entry, cancellation is a known noncommit. Once commit may have happened, an I/O error, process death, cancellation or lost acknowledgement must not be reported as definitely rolled back without backend evidence. Use activationOutcomeUnknown(requestID) when disposition is indeterminate. The coordinator's bounded commit section must preserve the backend's actual commit decision; a task cancellation cannot overwrite a returned committed receipt with a false noncommit.

ContentGenerationStore.activationStatus(requestID) returns committed(receipt), definitelyNotCommitted(reason), pending, or unknown. Definitely-not-committed is allowed only after the backend excludes an in-flight/durable commit under that request. An absent/pruned record or failed lookup is unknown unless the backend's qualified journal proves otherwise. A status lookup never writes a new activation.

Retry uses the same immutable request ID/arguments when its record remains eligible. If it committed, return the original receipt; if another generation later activated, do not reactivate the old one. If arguments change, use a new build/request under current preconditions. Stores may retain compact request tombstones instead of full receipts, but cannot silently expire idempotency into a fresh operation. If a profile bounds request retention, it must return an explicit expired/unknown disposition and prohibit unsafe replay; S09 specifies that lifecycle.

Reading current active generation is useful but does not alone prove which request committed. The authoritative idempotency/journal record resolves acknowledgement. Automatic rollback, last-writer-wins retry, forced activation or assumed noncommit after timeout is forbidden.

## Eligibility after sealing

An activation policy may reject a stale, revoked, discarded, foreign-store, unsupported-version or no-longer-retained seal. These are eligibility errors, not schema invalidity. Freshness/current authority checks are explicit finite supplied attestations or host policy, not hidden source acquisition during commit. The historical seal stays immutable even when current policy refuses activation.

Content activation does not activate HTML files, routes, resource URLs, deployment trees or CDN caches. A publisher prepares a release from an explicitly pinned generation and has its own checks/commit/disposition. Publisher failure cannot mutate the immutable content generation or be disguised as content activation failure.
