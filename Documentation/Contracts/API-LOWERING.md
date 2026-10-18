# Public API lowering and group-name crosswalk

The 239 entries are semantic public API targets; their Swift signatures have not compiled. api-tasks-v1.json references normative chapters that govern each owner. Name occurrences are navigation aids, not a claim that a complete Swift declaration was quoted from every document. Codex lowers the specified semantics into actual Swift 6.4/access-control/Sendable declarations and records the resulting public interface and external consumer evidence. Constructor authority and observable behavior cannot be changed as a naming convenience.

Seven inherited names were present in the ownership register while their behavior was described under a broader operation/state family. S16 makes their links explicit:

| Name | Governing behavior and lowering constraint |
|---|---|
| ContentRecordPage | Core immutable bounded record-page payload; complete entries/original ordinals, explicit continuation and same-generation ownership from S01 reads and S09/S13 page rules |
| ContentCatalogPage | Core immutable bounded catalog-page payload; explicit continuation, no fabricated EOF/empty success, same-generation ownership |
| ContentCollectionDefinition | Compiler authored target definition in S06/S13 native/JSON authoring and canonical lowering; all mandatory root/schema/identity/stage/profile policy bound through admission |
| ContentBuildCoordinator | Compiler orchestration entry point owning candidate lifecycle/receipt acceptance, complete required pipeline and explicit cleanup; no alternate seal issuer |
| ContentBuildResult | Compiler bounded operation result reflecting actual candidate/seal/commit/output disposition; successful preparation remains inactive and unknown commit facts remain distinct |
| ContentSourceAttemptID | Acquisition coordinator-issued opaque opening/attempt identity; no caller-forgeable receipt authority or cross-attempt reuse |
| ContentSourceRecordLocator | Acquisition source-coordinate/provenance handle checked against its attempt and source facts; not a target stable ID or generation-local target ordinal |

This crosswalk adds no owner or public product. Exact property/initializer spelling may follow ordinary Swift lowering only while preserving these existing semantics and updating the current API/consumer review. An unresolved observable-policy or authority question must be recorded, not silently decided by an empty nominal type. S04's public program interface remains an actual upstream gate, not routine signature lowering.
