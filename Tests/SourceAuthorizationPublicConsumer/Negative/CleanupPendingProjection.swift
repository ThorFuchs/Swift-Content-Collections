import ContentCollectionsAcquisition

func cannotProjectPrivateCleanup(_ report: ContentCleanupReport) {
    _ = report.pendingForOuterOperation()
}
