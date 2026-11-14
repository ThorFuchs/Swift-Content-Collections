/// Opaque authority for one host-authorized source attempt. This initial
/// profile can authorize only the finite registered memory/JSON route. A grant
/// is neither a source report nor a completion certificate, and copying it
/// cannot create another use. It does not expose input or general I/O access.
public struct ContentSourceGrant: Sendable {
    package let permit: _ContentMemoryHostPermit
    package init(permit: _ContentMemoryHostPermit) { self.permit = permit }
    /// The live identity of the exact attempt approved by the host.
    public var attemptID: ContentSourceAttemptID { permit.attemptID }
}
