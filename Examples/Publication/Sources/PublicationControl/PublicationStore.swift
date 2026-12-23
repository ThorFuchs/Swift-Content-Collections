/// What may be served at one moment. It is read anew by each refresh, apart from the content.
public protocol PublicationAuthorization: Sendable {
    /// Whether everything `other` contains is also allowed here.
    func covers(_ other: Self) -> Bool
}

/// Something ready to be served, together with the records it contains.
public protocol PublishedOutput: Sendable {
    /// What one refresh captured: a file tree, or a file tree with what the host knows about it.
    associatedtype Source: Sendable
    associatedtype Authorization: PublicationAuthorization
    var served: Authorization { get }
}

/// Holds the current public output and decides what a failed refresh may keep.
///
/// Each refresh works on one captured source: it reads the authorization, then prepares the output.
///
/// - A refresh that succeeds replaces the output, unless one that started later already did.
/// - A refresh that fails keeps the output only if the authorization could be read and still allows every record
///   the output contains. Otherwise the output is dropped and `current` is nil until a refresh succeeds.
/// - A cancelled refresh that had not read the authorization changes nothing.
///
/// The order of refreshes is fixed before their first suspension, so an older capture that arrives late cannot
/// replace a newer output or bring back a record that a newer refresh found withdrawn.
public actor PublicationStore<Output: PublishedOutput> {
    public typealias Capture = @Sendable () async throws -> Output.Source
    public typealias Authorize = @Sendable (Output.Source) async throws -> Output.Authorization
    public typealias Prepare = @Sendable (Output.Source, Output.Authorization) async throws -> Output

    public private(set) var current: Output?
    /// The newest output that was prepared completely, whether it may be served or not. Never serve it: use it to compare
    /// or to inspect. It stays when `current` is dropped.
    public private(set) var lastPrepared: Output?
    /// What went wrong in the newest refresh. For operators: it can name private files, IDs and values.
    public private(set) var failure: String?

    private let capture: Capture, authorize: Authorize, prepare: Prepare
    private var started: UInt64 = 0
    private var committed: UInt64 = 0
    private var prepared: UInt64 = 0
    /// The newest refresh that settled the authorization, and its answer (nil: it could not be established).
    private var settled: (ticket: UInt64, authorization: Output.Authorization?) = (0, nil)

    public init(capture: @escaping Capture, authorize: @escaping Authorize, prepare: @escaping Prepare) {
        self.capture = capture; self.authorize = authorize; self.prepare = prepare
    }

    public func refresh() async {
        started += 1
        let ticket = started
        var isAuthorized = false
        do {
            let source = try await capture()
            let authorization = try await authorize(source)
            settle(ticket, authorization)
            isAuthorized = true
            let candidate = try await prepare(source, authorization)
            try Task.checkCancellation()
            if ticket > prepared { prepared = ticket; lastPrepared = candidate }
            guard ticket > committed, allows(candidate, from: ticket) else { return }
            committed = ticket
            current = candidate
            if ticket == started { failure = nil }
        } catch {
            if ticket == started { failure = String(describing: error) }
            let isCancelled = error is CancellationError || Task.isCancelled
            if !isAuthorized, !isCancelled { settle(ticket, nil) }
            if let output = current, !allows(output, from: committed) { current = nil }
        }
    }

    /// The output and the failure as one consistent pair.
    public func state() -> (output: Output?, failure: String?) { (current, failure) }

    private func settle(_ ticket: UInt64, _ authorization: Output.Authorization?) {
        if ticket > settled.ticket { settled = (ticket, authorization) }
    }

    /// Whether output prepared by refresh `ticket` may be served, given what later refreshes learned.
    private func allows(_ output: Output, from ticket: UInt64) -> Bool {
        ticket >= settled.ticket || settled.authorization?.covers(output.served) == true
    }
}
