import ContentCollections

/// Something ready to be served, together with the records it contains.
public protocol PublishedOutput: Sendable {
    var served: PublicAuthorization { get }
}

/// Holds the current public output and decides what a failed refresh may keep.
///
/// Each refresh works on one captured tree: it reads the authorization, then prepares the output.
///
/// - A refresh that succeeds replaces the output, unless one that started later already did.
/// - A refresh that fails keeps the output only if the authorization could be read and still allows every record
///   the output contains. Otherwise the output is dropped and `current` is nil until a refresh succeeds.
/// - A cancelled refresh that had not read the authorization changes nothing.
///
/// The order of refreshes is fixed before their first suspension, so an older capture that arrives late cannot
/// replace a newer output or bring back a record that a newer refresh found withdrawn.
public actor PublicationStore<Output: PublishedOutput> {
    public typealias Capture = @Sendable () async throws -> any ContentFileTree
    public typealias Authorize = @Sendable (any ContentFileTree) async throws -> PublicAuthorization
    public typealias Prepare = @Sendable (any ContentFileTree, PublicAuthorization) async throws -> Output

    public private(set) var current: Output?
    /// What went wrong in the newest refresh. For operators: it can name private files, IDs and values.
    public private(set) var failure: String?

    private let capture: Capture, authorize: Authorize, prepare: Prepare
    private var started: UInt64 = 0
    private var committed: UInt64 = 0
    /// The newest refresh that settled the authorization, and its answer (nil: it could not be established).
    private var settled: (ticket: UInt64, authorization: PublicAuthorization?) = (0, nil)

    public init(capture: @escaping Capture, authorize: @escaping Authorize, prepare: @escaping Prepare) {
        self.capture = capture; self.authorize = authorize; self.prepare = prepare
    }

    public func refresh() async {
        started += 1
        let ticket = started
        var isAuthorized = false
        do {
            let files = try await capture()
            let authorization = try await authorize(files)
            settle(ticket, authorization)
            isAuthorized = true
            let candidate = try await prepare(files, authorization)
            try Task.checkCancellation()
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

    private func settle(_ ticket: UInt64, _ authorization: PublicAuthorization?) {
        if ticket > settled.ticket { settled = (ticket, authorization) }
    }

    /// Whether output prepared by refresh `ticket` may be served, given what later refreshes learned.
    private func allows(_ output: Output, from ticket: UInt64) -> Bool {
        ticket >= settled.ticket || settled.authorization?.covers(output.served) == true
    }
}

extension PublicationStore where Output == PublicBlog {
    /// A store for the public blog of the project that `capture` returns.
    public init(formats: ContentFormatRegistry, capture: @escaping Capture) {
        self.init(capture: capture, authorize: { try await .read($0, formats: formats) },
                  prepare: { try await .load($0, authorization: $1, formats: formats) })
    }
}
