# API ownership delta

registers/api-ownership.json is cumulative. All 104 prior reservations retain their owner. Core keeps immutable values/IDs/accepted read metadata; Compiler keeps authoring/qualification; Storage keeps reads, activation and backend capabilities. The unchanged graph still has 16 root products and no Storage -> Compiler edge.

| Owner | Added/refined contract |
|---|---|
| Core | Logical reference targets/resolution, view lifetime/occurrences/pages, store/scope/build/request IDs, artifact/blob/manifest/seal metadata, active-state token and activation receipt |
| Compiler | Identity policy, reference/view definitions, dependency ledger, candidate phase/coordinator, generation acceptance/evidence/sealer |
| Storage | Immutable activation request, queryable commit status, store activation/capture methods and explicit bounded reference/view preparation |

ContentReference, ContentView, ContentGenerationID, ContentRevisionID, ContentGenerationStore, ContentReader and ContentReadScope keep their established names. SealedContentGeneration follows the inherited F05 sketch. No duplicate ContentGenerationHandle is added: ContentReadScope and its shared retained-handle lease remain the read lifetime contract.

The artifact codec is owned by Storage/Compiler internal implementation using the exact public JSON carrier; Core owns the versioned immutable IDs/metadata and has no crypto/backend dependency. Actual hash backend/pins belong to S09/S15. Public signatures never expose CSQLite or package-only Swift-JSON decimal components.

Accepted constructors remain internal/package-controlled. Native third-party adapters/store backends return proposals/data; verified package gateways mint accepted references/seals/prepared values. Public authoring types default to direct module imports until S13 confirms explicit facade forwards. This packet does not use @_exported import or add a new product.

Type ownership and behavior are fixed implementation targets. Swift 6.4 external-consumer compilation, exact spelling/overloads and backend ports are qualification work; adjustments must update the register and preserve the specified semantics.
