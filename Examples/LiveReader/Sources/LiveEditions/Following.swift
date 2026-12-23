import EditionPublication
import LiveRefresh
import PublicationControl

extension LiveRefresh {
    /// Refreshes `publications` when `revisions` or the host gives a reason.
    ///
    /// The observed value is not passed on. Between the notification and the capture another commit can happen, so the
    /// capture compares the revision that it reads itself with the descriptor.
    public convenience init(
        _ publications: PublicationStore<PublishedEditions>, following revisions: Revisions, policy: RefreshPolicy = RefreshPolicy(),
        sleep: @escaping @Sendable (Duration) async throws -> Void = { try await Task.sleep(for: $0) },
        report: @escaping @Sendable (RefreshReport) async -> Void = { _ in }
    ) {
        self.init(following: revisions, policy: policy, sleep: sleep, refresh: {
            await publications.refresh()
            return await publications.failure == nil
        }, report: report)
    }
}
