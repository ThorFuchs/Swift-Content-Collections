import ContentCollections
import PublicationControl

extension PublicationStore where Output == PublicBlog {
    /// A store for the public blog of the project that `capture` returns.
    public init(formats: ContentFormatRegistry, capture: @escaping Capture) {
        self.init(capture: capture, authorize: { try await .read($0, formats: formats) },
                  prepare: { try await .load($0, authorization: $1, formats: formats) })
    }
}
