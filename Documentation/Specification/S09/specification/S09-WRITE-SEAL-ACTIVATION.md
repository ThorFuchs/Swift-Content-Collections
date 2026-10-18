# S09 Write, seal and activation transactions

One activity session owns each preparation and request execution. Named backend commands are atomic under the required capability; a custom store cannot approximate them with unrelated key/value calls. SQLite connections execute through serialized blocking workers with finite busy/deadline/cancellation policy. No transaction is held over user callbacks or actor awaits.

## Preparation

An explicit host-authorized ensureScope command creates a previously unknown scope with epoch zero, no active generation and the canonical empty authority ledger artifact. It never resets an existing scope. captureActive reads the full token and authority-artifact binding consistently; unknown scope is an error until ensured. The build activity/stage keeps its selected immutable authority dependencies protected.

beginPreparation allocates/checks generation/build/preparation IDs and immutable expected-active/authority context. It persists a stage row owned by the activity session; generation IDs are never recycled, including after failure. putObjects admits bounded immutable frame batches, verifies hash/domain/child bindings, inserts checked child edges and stage-object holds in the same transaction. Duplicate IDs require identical frames/metadata; never INSERT OR REPLACE.

finishBlob verifies complete byte count, raw SHA-256 and canonical byte-tree layout, then registers the immutable blob layout. associateArtifact verifies its descriptor/revision, context/format, payload layout and dependency IDs. Required child artifacts exist before parent admission. Stage holds protect in-progress/reused objects from later reclamation. Failed attempts remain unsealed; cleanup is bounded and cannot touch shared retained data.

The Compiler completes semantic/stage evidence under the earlier chapters. Storage validates every required format, full manifest/physical closure, catalog projection and authority transition while the preparation session holds its shared activity lock. This work occurs in bounded read/write batches, with no live physical GC. All incoming stages are closed before final freeze. Immutability lets the coordinator carry a verified closure token into the short freeze transaction.

freezeGeneration checks the stage identity/state, complete generation-artifact/root associations, root-set digest/count and package-controlled gate token; inserts the immutable seal/envelope and marks the generation sealed. This is one metadata transaction. All referenced bytes are already in the same database. The transition does not change scopes or schema authority. Stage holds may be released in later bounded batches once generation-root holds protect the complete seal; a crash retaining extra holds is safe and reclaimed during maintenance.

## Register and execute activation

The immutable S08 request is first registered under BEGIN IMMEDIATE. Its binding digest covers store/scope/request ID, sealed generation/manifest, expected full active token and admitted activation-policy revision. A pending row claims one session owner and keeps the seal protected. Same key/different binding is invalidActivationRequest. After current host authorization to inspect the scope/journal, the same committed key returns its original receipt immediately, including after the generation payload has been collected. Same pending key owned elsewhere returns pending; no second executor is created.

The owner executes a separate short BEGIN IMMEDIATE transaction: confirm its request ownership/pending state and seal eligibility; compare the complete scope token; validate the preverified authority transition/profile/authorization; replace active generation/epoch/authority root/revision; set generation everActivated; write the request receipt and committed disposition; COMMIT. Authority is one immutable ledger root, so there is no independently visible series of pin writes. All of these metadata changes commit together.

Every expected field is compared, including BLOB8 epoch and authority revision; U64 increment is checked before binding. Generation-already-activated, conflict, invalid request or eligibility failure is a known noncommit and is recorded as a bounded terminal rejection under the same request binding when possible. No automatic rebase, forced retry, pointer rollback or pin deletion occurs.

## Commit disposition

Before transaction entry, cancellation can produce a known noncommit. During COMMIT/connection failure, the owner must settle the C operation and determine its actual state; task cancellation cannot pretend committed data rolled back. The connection's autocommit state is useful local evidence, not the complete cross-process request decision. The request binding uses H(D("scc.activation-request.v1", [canonical SCCV-1 complete request bytes])). A fresh verified lookup after the owner has stopped executing resolves committed receipt versus still-pending/noncommitted journal state when the backend can exclude in-flight work.

If that exclusion/lookup fails, return activationOutcomeUnknown(requestID). Other live sessions return pending/unknown for a still-owned request rather than guessing the owner died. Exclusive maintenance can fence every client and classify leftover pending requests as abandonedBeforeCommit only after verifying there is no coupled committed receipt/selection transition. Recorded committed receipt always wins. A COMMIT acknowledgement loss is therefore recoverable without selecting the old generation again.

V1 never automatically expires request bindings, final receipts or generation-ID tombstones. New requests can hit a finite request-journal/storage quota. A new store identity is not a way to replay an old-store request as if it were local. Full receipt data is bounded; historical receipts retain their own metadata but do not by themselves pin the entire old generation forever. Pending requests and retained seals do protect their needed payloads.

## Transaction recipes

| Command | Atomic state boundary |
|---|---|
| ensureScope / captureActive | Initialize only an absent namespace; capture full existing authority token consistently |
| captureActiveAndPin | Read one scope token/eligible seal and insert its pin before commit |
| pinExplicitGeneration | Check retained sealed state and insert pin before any eligible retirement |
| putObjects / finishBlob | Verify and insert bounded immutable nodes/layout with preparation holds |
| freezeGeneration | Register immutable seal/root set and seal state, without active selection |
| registerActivation | Immutable binding plus one pending owner/protection |
| commitActivation | Full-token CAS, authority root, active selection and receipt together |
| releasePin / closePreparation | Owner-bound release/disposition; no physical GC |
| retireEligibleGeneration | Check not active/pinned/retained/pending; mark unavailable for new opens |

DDL foreign keys/checks are defenses, not the semantic gate. Unknown outcome cannot be lost inside generic cleanup errors. First causal failure remains primary; cleanup failures are bounded secondary diagnostics. Storage errors cannot become empty pages, missing collections, null values or optional representation rejection.
