import ContentCollectionsAcquisition
import ContentCollectionsFormats

enum ConsumerFailure: Error { case assertion }

// Public clients may name and inspect an issued header, but cannot construct it.
func inspect(_ header: ContentSourceHeader) -> (ContentSourceID, ContentSourceAttemptID, ContentSourceRegistry.Registration) {
    (header.sourceID, header.attemptID, header.registration)
}

let source = ContentSourceID(exact:"é")
let other = ContentSourceID(exact:"e\u{301}")
guard source != other else { throw ConsumerFailure.assertion }
let registration = ContentJSONDecoder.memoryDocumentRegistration
let registry = try ContentSourceRegistry(registrations:[registration])
guard registry.contains(registration) else { throw ConsumerFailure.assertion }
print("EXT_SOURCE_HEADER_001 public header signatures and exact source identity")
print("EXT_SOURCE_HEADER_002 host registration remains configuration only")
