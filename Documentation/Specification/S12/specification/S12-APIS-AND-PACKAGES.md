# S12 API targets, imports and distribution

Everything in this chapter prefixed Content is an intended Content Collections declaration, not code already compiled. Actual sibling names and visibility are recorded separately in contracts/sibling-api-map.json. Accepted prepared products have restricted construction through verified Storage gateways; trusted request/policy values have ordinary bounded admission. Immutable values are Sendable; mutable control remains in Storage actors/per-operation builders.

| Owner | New target | Contract |
|---|---|---|
| Core | ContentExposureLimits | Finite inclusive caps from exposure-limits-v1; validated/checked arithmetic |
| Core | ContentDescriptorVisibility | none or exact allowed public descriptor field set + policy revision |
| Core | PreparedContentExposure | generation/store identity, ordered accepted bindings, report, shared retained region/lease |
| Core | PreparedContentBinding | name, original owner addresses, exact resident selected values, optional page info, admitted descriptor/representation side associations |
| Core | ContentExposurePageInfo | isPage, hasMore, original target/view member positions, optional bound ContentPageContinuation; not automatic loader |
| Core | ContentExposureReport | policy/plan identity, per-binding outcomes, counters, explicit limitations; no source secrets |
| Core | ContentPublicationMap | accepted immutable generation/resource/route descriptor entries, access partition/base/scope/policy revisions; restricted construction |
| Core | ContentPublicationResource | exact resource reference, generation, blob revision/digest, media/length/route/disposition/partition |
| Storage | ContentExposurePlan | ordered binding requests + revision-qualified visibility/representation/limits policy |
| Storage | ContentExposureBindingRequest | exact root name, ContentExposureSelection, missing policy, explicit requested representation names/contexts/dispositions |
| Storage | ContentExposureSelection | value path, stable entry, complete records/view or explicit page; only concrete selectors |
| Storage | ContentExposurePreparer | prepare(in: ContentReadScope,plan:) async throws -> PreparedContentExposure; public actor or actor-isolated service with per-operation ledger and no shared cursor |
| Compiler | ContentPublicationPlanner | plan(candidateGenerationID:admittedResources:policy:budget:) async throws -> ContentPublicationMap; declared stage before dependent fragment qualification/seal, no I/O or media conversion |
| Storage | ContentPublicationPreparer | prepare(in: ContentReadScope,mapRevision:limits:) async throws -> ContentPublicationMap; verifies sealed mapping/dependencies, no new publication policy or media qualification |
| Core | ContentPublicationPolicy | explicit immutable base/scope/partition/media delivery profiles/retention policy identity; no source grant |
| Separate ContentCollectionsLiquid | ContentLiquidProjectionPolicy | ordinary-values-v1 or closed-system-v1; numeric policy, Liquid pin, finite projection limits, host policy/bundle identity |
| Separate ContentCollectionsLiquid | ContentLiquidNumericPolicy | exact-native-v1 / decimal-text-v1 / finite-rounded-v1 |
| Separate ContentCollectionsLiquid | PreparedLiquidContent | public ordinary context accessor for ordinary mode, projection report and retained exposure lease; rich accessor waits for real upstream type |
| Separate ContentCollectionsLiquid | ContentLiquidProjectionReport | source generation/exposure+policy identities, numeric observations, counters, limitations; immutable |
| Separate ContentCollectionsLiquid | ContentLiquidProjector | project(PreparedContentExposure,policy:) throws -> PreparedLiquidContent, finite pure conversion; rich profile explicitly gated |

The publication policy is admitted host configuration; qualified media receipts remain Compiler-owned S07 acceptance, not a new public unchecked `isImage` flag. The Compiler planner validates those accepted candidate facts and constructs the map before dependent representation qualification. The Storage preparer later verifies/loads its sealed artifact. Neither reader nor adapter changes a mapping after seal. S13 must define canonical authored/lowered policy bytes. That lowering does not change resource lookup or grant authority.

Existing Core ContentValue/Descriptor/Representation/Resource and Storage Reader/Scope/PageContinuation owners do not move. Core PreparedContentExposure uses existing JSON values and path-addressed side metadata internally, not an alternative recursive value tree. Each association is bounded and bound to an actual selected owner/path; duplicated/missing/cross-generation associations fail integrity. The native exposure report is not a Compiler qualification receipt and cannot be used to seal an unchecked generation.

No new root product/target is required. Root 16 products/26 targets and forbidden Liquid/Vapor dependencies stay unchanged. Swift-JSON latest core interfaces can support native number conversion; JSONInspection is optional in external native inspection consumers and does not become a Core dependency. Source-inspection commits are review baselines rather than final production lockfiles; S15 reconciles one qualified Swift-JSON pin for all root imports and reruns affected prior external consumers. The prior S10/S11 source pins/evidence remain truthful historical evidence.

The separate planned distribution is `Swift-Content-Collections-Liquid`, product/module `ContentCollectionsLiquid`, directly depending on ContentCollectionsCore and Liquid (and public JSON as required by direct imports). It does not depend on Storage, Compiler or Vapor. Root dependency resolution never downloads Liquid solely because an unused root product is optional. Host examples separately add Storage/store backend and Vapor sibling as needed. Facade exports remain explicit aliases/forwards; adapter types are not reexported by the root facade.

The standalone adapter must not claim a buildable rich manifest until a public system pin exists. An ordinary-only scoped implementation may compile against the inspected current APIs but its README and capability manifest must say ordinary-only, and rich requests fail. An adapter scaffold may isolate blocked rich files/tasks; no fake placeholder SystemValue module or pass-only stub may satisfy the gate. S16 resolves repository URL/owner, licensing/notices, exact pins and executable external consumer commands.

New stable semantic error targets: invalidExposurePlan; exposureSelectionMissing; exposureLimitExceeded; exposureIncompleteMembership; unsupportedLiquidSystemContract; unsupportedLiquidProjection; numericProjectionUnavailable; invalidTemplateBundle; untrustedTemplateBundle; unsupportedOutputPlacement; publicationCollision; unsupportedPublicationMedia; publicationUnavailable. Existing cancelled/integrity/generationMismatch/readScopeClosed/representationUnavailable remain distinct. S14 assigns the common diagnostic envelope/precedence; no error is translated to missing/null/empty string. Public source-library errors retain typed causes and redacted phase context; never branch on error-description substring.
