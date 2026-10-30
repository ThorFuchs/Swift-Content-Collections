import ContentCollectionsAcquisition

/// Host-facing selection of implemented JSON source registrations. This initial
/// surface supplies only the actual memory-bytes / single-document pair.
public enum ContentJSONDecoder {
    public static var memoryDocumentRegistration: ContentSourceRegistry.Registration {
        .memoryBytesJSONDocument
    }
    /// A host-named configuration of the same actual implementation. The
    /// supplied revision is a host configuration claim, not binary evidence.
    public static func memoryDocumentRegistration(name: String, configurationRevision: [UInt8]) throws -> ContentSourceRegistry.Registration {
        try .memoryBytesJSONDocument(name:name,configurationRevision:configurationRevision)
    }
}
