import JSON
import ContentCollectionsCore

// Signature compilation only: accepted production issuers/readback remain at
// their owning gates. No fixture factory is linked into this public executable.
func preparedPayloads(_ representation: PreparedContentRepresentation, body: PreparedContentBody,
                      resource: PreparedContentResource, export: PreparedContentExport) {
    let _: String = representation.text
    let _: ContentQualificationReceipt = representation.representation.receipt
    let _: ContentRepresentationContext = representation.context
    let _: ContentBodyAssociation = body.body.association
    let _: ContentBody.Encoding = body.body.encoding
    let _: ContentRevisionID = body.body.provenanceRevision
    let _: [ContentResourceAssociation] = body.body.resources
    let _: String = body.text
    let _: ContentResourceReference = resource.resource.reference
    let _: ContentBlobID = resource.resource.blobID
    let _: [UInt8] = resource.bytes
    let _: ContentExportReport = export.report
    let _: [UInt8] = export.bytes
    let _: ContentExportFormat = export.format
}
func pages(_ records: ContentRecordPage, catalog: ContentCatalogPage, view: ContentViewPage, token: ContentPageContinuation) {
    let _: [ContentEntry] = records.entries
    let _: ContentCollectionID = records.collectionID
    let _: [ContentCollection] = catalog.collections
    let _: [UInt64] = catalog.positions
    let _: [ContentViewItem] = view.items
    let _: ContentViewID = view.viewID
    let _: Bool = view.complete
    let _: ContentPageContinuation.Selection = token.selection
    let _: ContentStoreID = token.storeID
    let _: ContentGenerationScopeID = token.scopeID
    let _: ContentGenerationID = token.generationID
    let _: ContentRevisionID = token.readProfileRevision
    let _: UInt64 = token.nextPosition
    let _: [UInt8] = token.bytes
}
func generation(_ manifest: ContentGenerationManifest, seal: SealedContentGeneration, receipt: ContentActivationReceipt) {
    let _: [ContentGenerationManifest.Target] = manifest.targets
    let _: [ContentGenerationManifest.View] = manifest.views
    let _: [ContentGenerationManifest.EngineProfile] = manifest.engineProfiles
    let _: [ContentArtifactRecord] = manifest.artifacts
    let _: ContentDurabilityProfile = manifest.durabilityProfile
    let _: ContentRevisionID = manifest.authorityTransition
    let _: ContentRevisionID = manifest.acceptancePolicy
    let _: ContentSealVerification = seal.verification
    let _: ContentSealVerification.Layout = seal.verification.catalogLayout
    let _: ContentActiveState = seal.expectedActive
    let _: ContentBuildID = seal.buildID
    let _: ContentActivationRequestID = receipt.requestID
    let _: ContentActiveState = receipt.predecessor
    let _: UInt64 = receipt.result.selectionEpoch
}
func exposure(_ value: PreparedContentExposure, binding: PreparedContentBinding, report: ContentExposureReport,
              publication: ContentPublicationMap, resource: ContentPublicationResource, info: ContentExposurePageInfo) {
    let _: [PreparedContentBinding] = value.bindings
    let _: PreparedContentBinding.Selection = binding.selection
    let _: [PreparedContentBinding.Descriptor] = binding.descriptors
    let _: ContentExposurePageInfo? = binding.pageInfo
    let _: [ContentExposureReport.Binding] = report.bindings
    let _: [[ContentExposureReport.Binding.Representation]] = report.bindings.map(\.representations)
    let _: [[ContentExposureReport.Binding.Descriptor]] = report.bindings.map(\.descriptors)
    let _: [ContentExposureLimits.Metric: UInt64] = report.counters
    let _: ContentPublicationPolicy = publication.policy
    let _: [ContentPublicationResource] = publication.resources
    let _: String = resource.routeSuffix
    let _: ContentPublicationResource.Media = resource.media
    let _: ContentRevisionID? = resource.mediaReceiptArtifact
    let _: ContentRevisionID = resource.publicationPolicyRevision
    let _: ContentRevisionID = resource.deliveryProfileRevision
    let _: Bool = info.hasMore
}
func descriptorOmission(_ report: ContentExposureReport.Binding.Descriptor) {
    let _: ContentValueAddress = report.owner
    let _: ContentExposureReport.Binding.Descriptor.Availability = report.availability
    let _: ContentRevisionID? = report.policyRevision
    let _: [ContentDescriptorVisibility.Field: ContentExposureReport.Binding.Descriptor.Status] = report.fields
    let _: UInt64 = report.textUTF8Bytes
}
