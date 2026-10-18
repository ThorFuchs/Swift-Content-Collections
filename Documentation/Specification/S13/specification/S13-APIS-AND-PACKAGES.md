# S13 Intended API and package contracts

The existing owners do not move: ContentCompilationPlan belongs to Compiler, ContentSemanticPlan/schema declarations to Schema, accepted generation/products to Core, read/pin/activation to Storage. These are specification signatures pending native qualification; sibling names in SOURCE-REGISTER.md are actual current public source declarations.

| Owner | New type | Intended contract |
|---|---|---|
| Compiler | ContentPlanDocument | Exact parsed authored JSON and format identity; no executable authority |
| Compiler | ContentPlanResource | Typed owned JSON/bytes resource with logical name and bounded source snapshot |
| Compiler | ContentPlanRegistry | Frozen known factories, qualified implementation/codec descriptors, exact-key indexes and complete revision preimages |
| Compiler | ContentPlanAdmission | check(document,limits:) and admit(document or native plan,registry,requirements,limits:) throwing operations; no source I/O |
| Compiler | ContentPlanAdmissionReport | Structural/admitted/gated outcomes, redacted diagnostics/counters and optional plan revision only on actual admission |
| Compiler | AdmittedContentPlan | Restricted verified canonical bytes/revision, resolved immutable definitions and required authority/capability closure; sealer/executor input |
| Core | ContentExportFormat | jsonValueV1, jsonRecordsV1, ndjsonRecordsV1, jsonPageV1, csvV1, tsvV1 |
| Core | ContentTabularColumn | Exact header, concrete relative path, expected kind, independent missing/null policy |
| Core | ContentTabularExportPolicy | Ordered columns, rejectRiskyText/preserveText, collision/control/quote/record rules |
| Core | ContentExportReport | Generation/selection/profile/policy/count/byte/work identity and limitations; no private raw cells |
| Core | PreparedContentExport | Complete immutable bounded bytes + report; no live driver pointer or lazy writer |
| Storage | ContentExportRequest | Explicit pinned-generation selection, format/presentation/tabular policy and limits |
| Storage | ContentExportSelection | Value/full records/full view/explicit record or view page; no query expression |
| Storage | ContentExportLimits | Finite cumulative output/retained/rows/work/calls/depth/scalar caps, min with read scope and host |
| Storage | ContentExporter | prepare(in: ContentReadScope,request:) async throws -> PreparedContentExport; no acquisition/Compiler dependency |

Native check and admit inputs are ordinary trusted declarations requiring bounded admission. AdmittedContentPlan constructors are package-controlled; arbitrary JSON or a report with `valid=true` cannot construct it. Storage export only reads accepted generation products and invokes actual public JSON writer/number conversion APIs. It does not need Compiler. The facade can add explicit aliases/forwards deliberately; these new types initially remain available through their owner modules with no @_exported import.

Root product and target counts stay 16/26. No new command-parser dependency is required: ContentCLI implements only its finite option grammar, not a JSON/path/query parser. Compiler directly imports the existing public JSON/JSONSchema products for strict authoring admission; Storage directly imports JSON for the public writer. These are explicit same-sibling external product dependencies, not additional third-party packages or Core dependencies. Core remains JSON-only. The separate Liquid distribution stays separate and root CLI does not import it/Vapor. An application needing rendering explicitly composes its host adapter after all relevant gates close.

Source-reading format/provider factories remain in their S10/S11 modules; native authoring references admitted descriptors and receives instances through the frozen registry. Profile configuration codec ownership follows the implementation owner, while Compiler owns complete plan assembly. A custom native profile cannot evade serialization/qualification by registering an opaque closure. Actual transform public imports/signatures/byte profiles remain S04 work and cannot appear in a claimed buildable scaffold until available.

New semantic error codes: invalidAuthoredPlan, unsupportedPlanVersion, unknownPlanField, duplicatePlanName, unresolvedPlanReference, planReferenceKindMismatch, planDependencyCycle, planNotSerializable, dependencyUnavailable, invalidProfileConfiguration, invalidCLIUsage, unsupportedNativeBinding, exportSelectionMissing, exportIncompletePopulation, exportTypeMismatch, tabularSentinelCollision, tabularFormulaRejected, tabularControlRejected, outputAlreadyExists, outputCapabilityUnavailable, outputDeliveryFailed. Existing integrity/generationMismatch/continuationInvalid/limit/cancel/activationOutcomeUnknown errors and S09 committed dispositions retain their meanings. S14 completes shared envelope/precedence without flattening them into false/missing/null.

Storage supplies package-scoped pure SCCV/SCCD encode/verify/digest gateways shared with Compiler, using the existing private digest target. These are bounded synchronous byte/typed-value operations with no I/O or Compiler-owned input types. Compiler assembles the typed canonical plan; Storage verifies/loads its bytes and Core-level metadata, and does not construct the Compiler-owned AdmittedContentPlan. No additional target edge or public unchecked codec constructor is needed. Actual Swift package-access and finite-allowance behavior are mandatory S15 consumer checks.
