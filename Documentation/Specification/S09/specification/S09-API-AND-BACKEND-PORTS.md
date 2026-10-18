# S09 API targets and backend ports

Core retains immutable accepted content/manifest types. Storage owns coordination/preparation/physical codecs. SQLiteStore implements Storage with private CSQLite; Compiler calls Storage and uses no SQL handles. The 16 root products remain; the external Storage -> Crypto implementation dependency is recorded separately.

| Owner/type | Intended surface |
|---|---|
| Core: ContentPageContinuation | Opaque bounded SCCC-1 bytes; no pin, grant or mutable cursor |
| SQLiteStore: ContentSQLiteStoreBackend / ContentSQLiteStoreConfiguration | Native local backend factory/location profile; returns unqualified Storage replies, never accepted Core handles |
| Storage: ContentMemoryStoreBackend | Reference backend using the same codecs/atomic logical commands, with processResident capability |
| Storage: ContentStoreConfiguration | Registered backend/location authority, profile, finite operational/read/maintenance limits |
| Storage: ContentStoreCapabilities | Supported codecs, atomic commands, process/persistence/fault/lock profile, batch/key/row ceilings and honest limitations |
| Storage: ContentStoreBackend | execute(ContentBackendCommand, context:ContentBackendContext) async throws -> ContentBackendReply |
| Storage: ContentBackendCommand / ContentBackendReply | Closed typed unqualified input/result families listed below; bounded data, not accepted Core handles |
| Storage: ContentBackendContext | Activity/operation ownership, cancellation and shared finite budget; no source acquisition callbacks |
| Storage: ContentStorageObjectID | Domain-qualified 32-byte private page/node identity for backend transport |
| Storage: ContentStoreSessionID / ContentPinID / ContentPreparationID | Opaque 16-byte allocation IDs; issuer/owner checks required |
| Storage: ContentPreparationSession | Coordinator-owned bounded stage writer; append objects/blob/artifacts, close and freeze via verified gateway |
| Storage: ContentStoreMaintenanceSession | Exclusive recovery/GC owner with step(limits:) async -> ContentMaintenanceProgress; explicit close/settle |
| Storage: ContentMaintenanceProgress | Phase/counters/continuation/incomplete/finished disposition; no false completed collection |
| Storage: ContentGenerationStore | Existing capture/activate/status plus verified preparation, retirement and explicit maintenance entry points |
| Storage: ContentReader / ContentReadScope | Existing pinned reads plus prepareManifest; explicit close and bounded operation tokens |

The Swift enum cases are implementation targets corresponding to contracts/backend-commands.json. Names may be adjusted for actual Swift 6.4/access control only while preserving/updating this contract. The backend receives data/report requests; package-controlled gateways verify rows/frames/authority and mint accepted Core handles. A public backend reply cannot directly construct a qualified reference/seal/representation. Native backend code is trusted host code; there is no native-code sandbox claim.

## Required atomic command families

| Family | Input / unqualified reply | Atomic capability |
|---|---|---|
| beginActivity / endActivity | Owner identity/profile; activity status | Lock ownership and connection lifecycle; owner-bound release |
| ensureScope / captureActive | Admitted exact scope; initial or captured token/authority binding | No reset of existing authority; consistent token read |
| captureActiveAndPin / pinExplicit | Scope or generation plus pin/session ID; token/seal locator/pin data | Selection eligibility and pin registration together |
| readObjects / readCoordination | Bounded exact IDs/keys; complete bounded frames/rows | Consistent one-command read; all bytes unqualified until verified |
| beginPreparation / putObjects / finishBlob / associateArtifact | Immutable stage/frame/layout/descriptor data; admitted storage status | Bounded write plus holds/dependencies together |
| freezeGeneration | Closed prepared gate/manifest/catalog/root-set data; seal record data | Immutable registration and sealed state together, no selection |
| registerActivation / commitActivation / activationStatus | Immutable request/binding/owner/policy; disposition/receipt data | Full-token CAS and authority/receipt transaction; query never writes activation |
| releasePin / releasePreparation / retireGeneration | Owner-bound IDs; bounded disposition | No release of another owner or eligible live generation |
| beginMaintenance / maintenanceStep / endMaintenance | Exclusive epoch/phase/budget; progress | Fenced recovery and bounded atomic batches; incomplete guard persists |

A backend lacking one required atomic capability fails admission for that profile. It cannot implement CAS by read-then-unrelated-write, emulate pin capture with two calls, or map unknown outcome to generic failure. Arbitrary user SQL/native objects do not cross these ports. Backend-local transient failures obey bounded retry and primary/secondary diagnostic precedence.

## Errors added/refined

storeProfileUnsupported; storeIdentityMismatch; storeInitializationIncomplete; unknownGenerationScope; storeLockMissing; storeActivityBusy; maintenanceBusy; maintenanceRequired; storeCapacityExceeded; continuationInvalid; physicalObjectInvalid; physicalIndexMismatch; preparationClosed; requestJournalFull. Existing artifactIntegrityFailure, generationMismatch, readScopeClosed, readLimitExceeded, activationConflict and activationOutcomeUnknown retain their distinct meanings/dispositions. S14 defines the final diagnostic wire envelope and numerical defaults.

## Implementation order

Build pure codecs/verified in-memory reference store first; integrate typed artifact rows and bounded reads; implement native schema/worker/session lock; add durable preparation/freeze; implement coupled activation journal; then native pin/maintenance/recovery. Qualify actual external consumers and compare native/memory logical outputs. Do not stub a missing physical format as an empty table or skip a pending semantic payload codec to get a build green.
