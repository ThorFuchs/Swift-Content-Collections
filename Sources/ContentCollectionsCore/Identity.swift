import JSON

// Wrapping an already constructed key is trusted and unmetered. Owners re-admit names.
public struct ContentCollectionID: Sendable, Hashable {
    public let exact: JSONKey
    public init(exact: JSONKey) { self.exact = exact }
}

public struct ContentEntryID: Sendable, Hashable {
    public let exact: JSONKey
    public init(exact: JSONKey) { self.exact = exact }
}

public struct ContentViewID: Sendable, Hashable {
    public let exact: JSONKey
    public init(exact: JSONKey) { self.exact = exact }
}

public struct ContentGenerationScopeID: Sendable, Hashable {
    public let exact: JSONKey
    public init(exact: JSONKey) { self.exact = exact }
}

public struct ContentResourceID: Sendable, Hashable {
    public let exact: JSONKey
    public init(exact: JSONKey) { self.exact = exact }
}

public struct ContentRepresentationName: Sendable, Hashable {
    public let exact: JSONKey
    public init(exact: JSONKey) { self.exact = exact }
}

package func _contentHex(_ bytes: [UInt8]) -> String {
    let digits = Array("0123456789abcdef".utf8)
    return String(decoding: bytes.flatMap { [digits[Int($0 >> 4)], digits[Int($0 & 15)]] }, as: UTF8.self)
}

public struct ContentGenerationID: Sendable, Hashable, CustomStringConvertible {
    package let bytes: [UInt8]
    public var description: String { "g1-" + _contentHex(bytes) }
    /// Only qualified allocation/codec owners supply bytes; this is not a public decoder.
    package init(verifiedBytes: [UInt8]) throws {
        guard verifiedBytes.count == 16 && verifiedBytes.contains(where: { $0 != 0 }) else {
            throw ContentFailure(code: .artifactEncodingInvalid, phase: .verification)
        }
        bytes = verifiedBytes
    }
}

public struct ContentStoreID: Sendable, Hashable, CustomStringConvertible {
    package let bytes: [UInt8]
    public var description: String { "s1-" + _contentHex(bytes) }
    /// Only qualified allocation/codec owners supply bytes; this is not a public decoder.
    package init(verifiedBytes: [UInt8]) throws {
        guard verifiedBytes.count == 16 && verifiedBytes.contains(where: { $0 != 0 }) else {
            throw ContentFailure(code: .artifactEncodingInvalid, phase: .verification)
        }
        bytes = verifiedBytes
    }
}

public struct ContentBuildID: Sendable, Hashable, CustomStringConvertible {
    package let bytes: [UInt8]
    public var description: String { "b1-" + _contentHex(bytes) }
    /// Only qualified allocation/codec owners supply bytes; this is not a public decoder.
    package init(verifiedBytes: [UInt8]) throws {
        guard verifiedBytes.count == 16 && verifiedBytes.contains(where: { $0 != 0 }) else {
            throw ContentFailure(code: .artifactEncodingInvalid, phase: .verification)
        }
        bytes = verifiedBytes
    }
}

public struct ContentActivationRequestID: Sendable, Hashable, CustomStringConvertible {
    package let bytes: [UInt8]
    public var description: String { "a1-" + _contentHex(bytes) }
    /// Only qualified allocation/codec owners supply bytes; this is not a public decoder.
    package init(verifiedBytes: [UInt8]) throws {
        guard verifiedBytes.count == 16 && verifiedBytes.contains(where: { $0 != 0 }) else {
            throw ContentFailure(code: .artifactEncodingInvalid, phase: .verification)
        }
        bytes = verifiedBytes
    }
}

public struct ContentRevisionID: Sendable, Hashable, CustomStringConvertible {
    package let bytes: [UInt8]
    public var description: String { "r1-" + _contentHex(bytes) }
    /// Only qualified allocation/codec owners supply bytes; this is not a public decoder.
    package init(verifiedBytes: [UInt8]) throws {
        guard verifiedBytes.count == 32 else {
            throw ContentFailure(code: .artifactEncodingInvalid, phase: .verification)
        }
        bytes = verifiedBytes
    }
}

public struct ContentBlobID: Sendable, Hashable, CustomStringConvertible {
    package let bytes: [UInt8]
    public var description: String { "sha256:" + _contentHex(bytes) }
    /// Only qualified allocation/codec owners supply bytes; this is not a public decoder.
    package init(verifiedBytes: [UInt8]) throws {
        guard verifiedBytes.count == 32 else {
            throw ContentFailure(code: .artifactEncodingInvalid, phase: .verification)
        }
        bytes = verifiedBytes
    }
}

public enum ContentRootMode: String, Sendable { case document, records }
public enum ContentPresence<Value: Sendable>: Sendable { case missing, present(Value) }
extension ContentPresence: Equatable where Value: Equatable {}

public enum ContentPathSegment: Sendable, Hashable { case property(JSONKey), index(UInt64) }
public struct ContentValuePath: Sendable, Hashable {
    public let segments: [ContentPathSegment]
    public init(segments: [ContentPathSegment] = []) { self.segments = segments }
    package func appending(_ segment: ContentPathSegment) -> Self { .init(segments: segments + [segment]) }
}
public struct ContentEvidencePath: Sendable, Hashable {
    public enum Segment: Sendable, Hashable { case property(JSONKey), index(UInt64), arrayItems }
    public let segments: [Segment]
    public init(segments: [Segment] = []) { self.segments = segments }
}
public struct ContentEntryLocator: Sendable, Hashable {
    public let generationID: ContentGenerationID
    public let collectionID: ContentCollectionID
    public let ordinal: UInt64
    public init(generationID: ContentGenerationID, collectionID: ContentCollectionID, ordinal: UInt64) {
        self.generationID = generationID; self.collectionID = collectionID; self.ordinal = ordinal
    }
}
public struct ContentValueAddress: Sendable, Hashable {
    public let generationID: ContentGenerationID
    public let collectionID: ContentCollectionID
    public let path: ContentValuePath
    public init(generationID: ContentGenerationID, collectionID: ContentCollectionID, path: ContentValuePath) {
        self.generationID = generationID; self.collectionID = collectionID; self.path = path
    }
}
public struct ContentDescriptorID: Sendable, Hashable {
    public let generationID: ContentGenerationID
    public let ordinal: UInt64
    package init(generationID: ContentGenerationID, ordinal: UInt64) { self.generationID = generationID; self.ordinal = ordinal }
}
public struct ContentResourceRevision: Sendable, Hashable {
    public let revision: ContentRevisionID
    package init(revision: ContentRevisionID) { self.revision = revision }
}
