import ContentCollectionsCore

/// A frozen host selection of source registrations supplied by implementation
/// owners. The initial public surface contains the memory-bytes / JSON-document
/// pair only; constructing a registry grants no I/O or source completion authority.
public struct ContentSourceRegistry: Sendable {
    /// Opaque registration supplied by an implementation owner. A registration
    /// is configuration, not a host permit or proof of a source observation.
    public struct Registration: Sendable, Hashable {
        fileprivate enum Kind: Sendable, Hashable { case memoryBytesJSONDocument }
        fileprivate let kind: Kind
        fileprivate init(kind: Kind) { self.kind = kind }
        package static var memoryBytesJSONDocument: Self { .init(kind:.memoryBytesJSONDocument) }
        public var providerProfile: String { "memory-bytes-v1" }
        public var formatProfile: String { "json-document-v1" }
        /// Local definition fingerprints, not source or executable attestations.
        public var providerDefinitionFingerprint: [UInt8] {
            [0xa1,0x1e,0xc8,0x37,0xda,0x66,0x0c,0x43,0xeb,0xbe,0x4e,0xbe,0x4f,0xef,0x8f,0x9c,0x30,0xef,0x6e,0xc2,0x0d,0x28,0x4e,0xca,0xbd,0x8b,0x77,0x98,0x0a,0x97,0x6d,0xd2]
        }
        public var formatDefinitionFingerprint: [UInt8] {
            [0xd8,0xfb,0xaf,0x39,0xa5,0x3b,0x3f,0x97,0x14,0xf2,0xaf,0x3e,0xfe,0x71,0xae,0x88,0x21,0x07,0xc3,0x39,0x46,0xac,0x50,0xd0,0x71,0x1a,0x69,0xc8,0x1a,0xaa,0x0f,0x01]
        }
    }
    private let memoryBytesJSONDocument: Bool
    /// The registry accepts zero or one currently supported registration.
    /// Duplicate registrations fail before any source is opened.
    public init(registrations: [Registration]) throws {
        guard registrations.count <= 1 else {
            throw ContentFailure(code:.invalidProfileConfiguration,phase:.admission)
        }
        memoryBytesJSONDocument = registrations.first?.kind == .memoryBytesJSONDocument
    }
    public func contains(_ registration: Registration) -> Bool {
        switch registration.kind { case .memoryBytesJSONDocument: memoryBytesJSONDocument }
    }
}
