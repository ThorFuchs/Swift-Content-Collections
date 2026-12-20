import Foundation
import JSON

/// The Markdown body of an entry and its rendered HTML.
public struct ContentBody: Sendable, Hashable {
    /// Exact source text after the frontmatter.
    public let markdown: String
    /// HTML rendered by the collection's Markdown format.
    public let html: String

    /// Creates a body from Markdown source and its rendered HTML.
    public init(markdown: String, html: String) { self.markdown = markdown; self.html = html }
}

/// One validated item of a collection.
public struct ContentEntry: Sendable {
    /// The name of the collection the entry belongs to.
    public let collection: String
    /// The entry ID, or nil when the collection uses `ContentIDStrategy.none`.
    public let id: String?
    /// Exact, schema-validated data.
    public let data: JSON
    /// Markdown body, for Markdown collections only.
    public let body: ContentBody?
    /// The file, line and item index the entry was read from.
    public let location: ContentLocation

    init(collection: String, id: String?, data: JSON, body: ContentBody?, location: ContentLocation) {
        self.collection = collection; self.id = id; self.data = data; self.body = body; self.location = location
    }

    /// Looks up a value by JSON Pointer, distinguishing missing, `null` and present.
    ///
    /// - A key or index that does not exist yields `.absent`.
    /// - Traversing *through* a scalar or `null` throws `wrongKind`; it is never reported as missing.
    /// - A malformed pointer throws `invalidPointer`.
    public func value(at pointer: String) throws(ContentError) -> JSONPresence<JSON> {
        try ContentPointer.lookup(pointer, in: data, collection: collection, location: location)
    }

    /// Decodes the entry's data into a Swift model with Swift-JSON's value decoder.
    ///
    /// The data is decoded as validated: integers stay exact and nothing is defaulted. The ID and the Markdown
    /// body are not part of `data`; read them from ``id`` and ``body``.
    ///
    /// ```swift
    /// struct Post: Decodable { let title: String; let tags: [String] }
    /// let post = try snapshot.records("posts").entry(id: "hello").decode(Post.self)
    /// ```
    ///
    /// - Throws: ``ContentError`` with code `modelDecoding`, this entry's collection and location, and the JSON
    ///   Pointer of the failing value where the decoder reports one; `CancellationError` when cancelled.
    public func decode<T: Decodable>(_ type: T.Type = T.self, coding: JSONCodingOptions = .init()) throws -> T {
        do {
            return try data.decode(type, coding: coding)
        } catch is CancellationError {
            throw CancellationError()
        } catch let error as DecodingError {
            let (path, reason) = Self.describe(error)
            let pointer = path.isEmpty ? "" : "/" + path.map(ContentPointer.escape).joined(separator: "/")
            throw ContentError(.modelDecoding, "cannot decode \(type): \(reason)", collection: collection,
                               location: location, pointer: pointer)
        } catch {
            throw ContentError(.modelDecoding, "cannot decode \(type): \(Self.excerpt(String(describing: error)))",
                               collection: collection, location: location)
        }
    }

    private static func excerpt(_ text: String) -> String { text.count <= 80 ? text : String(text.prefix(77)) + "..." }

    private static func describe(_ error: DecodingError) -> (path: [String], reason: String) {
        func tokens(_ path: [any CodingKey]) -> [String] { path.map { $0.intValue.map(String.init) ?? $0.stringValue } }
        switch error {
        case .typeMismatch(let type, let context):
            return (tokens(context.codingPath), "expected \(type)")
        case .valueNotFound(let type, let context):
            return (tokens(context.codingPath), "expected \(type), found null")
        case .keyNotFound(let key, let context):
            return (tokens(context.codingPath), "missing key '\(Self.excerpt(key.stringValue))'")
        case .dataCorrupted(let context):
            return (tokens(context.codingPath), Self.excerpt(context.debugDescription))
        @unknown default:
            return ([], "decoding failed")
        }
    }
}

enum ContentPointer {
    static func parse(_ text: String) -> JSONPointer? { try? JSONPointer(parsing: text) }

    static func lookup(_ text: String, in root: JSON, collection: String?, location: ContentLocation?) throws(ContentError) -> JSONPresence<JSON> {
        guard let pointer = parse(text) else {
            throw ContentError(.invalidPointer, "malformed JSON Pointer", collection: collection, location: location, pointer: text)
        }
        var current = root
        var traversed: [String] = []
        for token in pointer.tokens {
            switch current {
            case .object(let object):
                switch object.presence(of: token) {
                case .absent: return .absent
                case .null: current = .null
                case .value(let next): current = next
                }
            case .array(let items):
                guard let index = arrayIndex(token.string) else {
                    throw ContentError(.invalidPointer, "array index must be a non-negative decimal integer",
                                       collection: collection, location: location, pointer: text)
                }
                guard index < items.count else { return .absent }
                current = items[index]
            default:
                let at = traversed.isEmpty ? "" : "/" + traversed.joined(separator: "/")
                throw ContentError(.wrongKind, "cannot look inside a \(kindName(current)) value at '\(at.isEmpty ? "/" : at)'",
                                   collection: collection, location: location, pointer: text)
            }
            traversed.append(escape(token.string))
        }
        if case .null = current { return .null }
        return .value(current)
    }

    /// Canonical array index: "0" or digits without a leading zero.
    static func arrayIndex(_ token: String) -> Int? {
        guard !token.isEmpty, token.utf8.allSatisfy({ (48...57).contains($0) }) else { return nil }
        guard token == "0" || !token.hasPrefix("0") else { return nil }
        return Int(token)
    }

    static func escape(_ token: String) -> String {
        token.replacingOccurrences(of: "~", with: "~0").replacingOccurrences(of: "/", with: "~1")
    }

    static func kindName(_ value: JSON) -> String {
        switch value {
        case .null: "null"
        case .boolean: "boolean"
        case .number: "number"
        case .string: "string"
        case .array: "array"
        case .object: "object"
        }
    }
}
