import ContentCollections
import Foundation
import JSON

/// Says which file export and which database release belong together.
///
/// The host owns it. The core manifest does not mention it, and neither side can stand in for it: a transaction covers
/// only the database, and valid references do not show which edition of a passage was meant.
public struct PublicationDescriptor: Codable, Sendable, Equatable {
    /// The name of this publication, for people and diagnostics.
    public let publication: String
    /// The name of the immutable export, such as a commit or a release directory.
    public let export: String
    /// The revision that the database must have when it is read.
    public let databaseRevision: String
    /// The SHA-256 of every file in the export, as `sha256:<hexadecimal>`.
    public let files: [String: String]

    public init(publication: String, export: String, databaseRevision: String, files: [String: String]) {
        self.publication = publication; self.export = export; self.databaseRevision = databaseRevision; self.files = files
    }

    /// Describes an export from its bytes.
    public init(publication: String, export: String, databaseRevision: String, contents: [String: [UInt8]]) throws {
        self.init(publication: publication, export: export, databaseRevision: databaseRevision,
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

    /// Checks the revision that was read in the same transaction as the rows.
    public func check(databaseRevision captured: String) throws(BindingError) {
        guard captured == databaseRevision else { throw .databaseRevision(expected: databaseRevision, found: captured) }
    }
}

/// Why captured inputs do not form one publication.
public enum BindingError: Error, Equatable, CustomStringConvertible {
    case missingDescriptor
    case unreadableDescriptor
    /// A file of the export is missing, is not listed or has other bytes than the descriptor says.
    case staleFile(path: String, export: String)
    case databaseRevision(expected: String, found: String)
    /// Another publication was announced while this one was being captured.
    case publicationChanged(from: String, to: String)

    public var description: String {
        switch self {
        case .missingDescriptor: "there is no publication descriptor"
        case .unreadableDescriptor: "the publication descriptor cannot be read"
        case .staleFile(let path, let export): "'\(path)' of export '\(export)' is not the file that the descriptor names"
        case .databaseRevision(let expected, let found): "the publication needs database revision '\(expected)', but '\(found)' was read"
        case .publicationChanged(let from, let to): "publication '\(from)' was replaced by '\(to)' during the capture"
        }
    }
}
