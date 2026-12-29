import ContentCollections
import Foundation
import JSON

/// Says which export is published and which bytes it has.
///
/// The host owns it. The core manifest does not mention it, and valid content cannot stand in for it: an export with one
/// file of another state can satisfy every schema and reference.
public struct PublicationDescriptor: Codable, Sendable, Equatable {
    /// The name of this publication, for people and diagnostics.
    public let publication: String
    /// The name of the immutable export, such as a commit or a release directory.
    public let export: String
    /// The SHA-256 of every file in the export, as `sha256:<hexadecimal>`.
    public let files: [String: String]

    public init(publication: String, export: String, files: [String: String]) {
        self.publication = publication; self.export = export; self.files = files
    }

    /// Describes an export from its bytes.
    public init(publication: String, export: String, contents: [String: [UInt8]]) throws {
        self.init(publication: publication, export: export,
                  files: try contents.mapValues { try JSONSHA256.digest($0).description })
    }

    public init(json: Data) throws(BindingError) {
        do { self = try JSONDecoder().decode(Self.self, from: json) } catch { throw .unreadableDescriptor }
    }

    /// Checks the captured files against the digests. Every file has to be listed, and every listed file present.
    public func check(files captured: [String: [UInt8]]) throws {
        for path in Set(files.keys).union(captured.keys).sorted() {
            try Task.checkCancellation()
            guard let bytes = captured[path], let digest = files[path],
                  try JSONSHA256.digest(bytes).description == digest else {
                throw BindingError.staleFile(path: path, export: export)
            }
        }
    }
}

/// Why a captured export is not the announced publication.
public enum BindingError: Error, Equatable, CustomStringConvertible {
    case missingDescriptor
    case unreadableDescriptor
    /// A file of the export is missing, is not listed or has other bytes than the descriptor says.
    case staleFile(path: String, export: String)
    /// Another publication was announced while this one was being captured.
    case publicationChanged(from: String, to: String)

    public var description: String {
        switch self {
        case .missingDescriptor: "there is no publication descriptor"
        case .unreadableDescriptor: "the publication descriptor cannot be read"
        case .staleFile(let path, let export): "'\(path)' of export '\(export)' is not the file that the descriptor names"
        case .publicationChanged(let from, let to): "publication '\(from)' was replaced by '\(to)' during the capture"
        }
    }
}
