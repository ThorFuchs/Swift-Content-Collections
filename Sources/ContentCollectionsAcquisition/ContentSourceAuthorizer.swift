import ContentCollectionsCore

/// Trusted host decision for one concrete registered memory-source attempt.
/// An allow decision authorizes only the supplied finite specification and
/// attempt; deny causes a library-issued `sourcePermissionDenied` failure.
/// The coordinator alone creates a scoped permit after the callback returns
/// and cancellation is checked. This port does not issue grants or completion
/// evidence.
public protocol ContentSourceAuthorizer: Sendable {
    func authorize(specification: ContentSourceSpecification, attemptID: ContentSourceAttemptID) async throws -> ContentSourceSpecification.AuthorizationDecision
}
