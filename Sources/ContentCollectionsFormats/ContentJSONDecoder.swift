import ContentCollectionsAcquisition

/// Host-facing selection of implemented JSON source registrations. This initial
/// surface supplies only the actual memory-bytes / single-document pair.
public enum ContentJSONDecoder {
    public static var memoryDocumentRegistration: ContentSourceRegistry.Registration {
        .memoryBytesJSONDocument
    }
}
