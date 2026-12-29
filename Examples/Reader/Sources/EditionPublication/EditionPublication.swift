import ContentCollections
import DirectoryCapture
import EditionReader
import Foundation
import PublicationControl

/// Which editions may be served now. This changes on its own, without a new publication.
public struct EditionPermission: PublicationAuthorization, Codable, Equatable {
    public let editions: Set<String>
    public init(_ editions: Set<String>) { self.editions = editions }
    public func covers(_ other: Self) -> Bool { other.editions.isSubset(of: editions) }
}

/// The captured files of one publication. They are plain memory and have been checked against the descriptor.
public struct CapturedPublication: Sendable {
    public let descriptor: PublicationDescriptor
    public let files: ContentMemoryFileTree
}

/// Where a publication comes from.
public struct PublicationSource: Sendable {
    /// Returns the descriptor that is announced now, or nil if there is none.
    public var descriptor: @Sendable () async throws -> PublicationDescriptor?
    /// Copies the export of this name.
    public var export: @Sendable (String) async throws -> [String: [UInt8]]
    /// Reads the current permission. It throws if nobody can say what is allowed.
    public var permission: @Sendable () async throws -> EditionPermission

    public init(descriptor: @escaping @Sendable () async throws -> PublicationDescriptor?,
                export: @escaping @Sendable (String) async throws -> [String: [UInt8]],
                permission: @escaping @Sendable () async throws -> EditionPermission) {
        self.descriptor = descriptor; self.export = export; self.permission = permission
    }

    /// The layout of the example: `publication.json`, `permission.json` and `exports/<name>/` in one directory. The
    /// publisher replaces the two JSON files by an atomic rename and never changes an export.
    public static func directory(_ root: URL) -> PublicationSource {
        PublicationSource(
            descriptor: {
                let url = root.appendingPathComponent("publication.json")
                guard FileManager.default.fileExists(atPath: url.path) else { return nil }
                guard let data = try? Data(contentsOf: url) else { throw BindingError.unreadableDescriptor }
                return try PublicationDescriptor(json: data)
            },
            export: { name in
                // The name comes from a file, so it must stay one directory below `exports`.
                guard !name.isEmpty, !name.hasPrefix("."), !name.contains("/") else { throw BindingError.unreadableDescriptor }
                return try ContentMemoryFileTree.captureFiles(root.appendingPathComponent("exports").appendingPathComponent(name))
            },
            permission: { try JSONDecoder().decode(EditionPermission.self, from: Data(contentsOf: root.appendingPathComponent("permission.json"))) })
    }

    /// Captures one publication, or throws if it is not the announced one.
    ///
    /// Every file is compared with its digest. The descriptor is read again at the end: content that was complete but has
    /// been replaced meanwhile is not activated.
    public func capture() async throws -> CapturedPublication {
        guard let announced = try await descriptor() else { throw BindingError.missingDescriptor }
        let files = try await export(announced.export)
        try announced.check(files: files)
        guard let latest = try await descriptor() else { throw BindingError.missingDescriptor }
        guard latest == announced else {
            throw BindingError.publicationChanged(from: announced.publication, to: latest.publication)
        }
        return CapturedPublication(descriptor: announced, files: try ContentMemoryFileTree(files))
    }
}

/// A publication whose content is valid. Nothing says yet whether it may be served.
struct LoadedPublication: Sendable {
    let descriptor: PublicationDescriptor
    let reader: EditionReader

    init(_ captured: CapturedPublication) async throws {
        descriptor = captured.descriptor
        reader = try EditionReader(try await ContentLoader(files: captured.files, configuration: .manifest(files: captured.files)).load())
    }
}

/// One activated publication. It hands out only the editions that were permitted when it was prepared.
public struct PublishedEditions: PublishedOutput {
    /// The loaded content and the permission of one refresh. Each can fail without the other.
    public struct Source: Sendable {
        let content: Result<LoadedPublication, any Error>
        let permission: Result<EditionPermission, any Error>
    }

    public let descriptor: PublicationDescriptor
    public let generation: ContentGeneration
    public let served: EditionPermission
    /// The complete snapshot, for the host's own use. It can contain editions that are not permitted.
    public let internalReader: EditionReader

    init(_ loaded: LoadedPublication, permission: EditionPermission) {
        internalReader = loaded.reader; descriptor = loaded.descriptor; generation = loaded.reader.snapshot.generation
        served = EditionPermission(permission.editions.intersection(internalReader.editions))
    }

    public func passage(_ id: String, in edition: String) throws -> Passage? {
        guard served.editions.contains(edition) else { return nil }
        return try internalReader.passage(id, in: edition)
    }
}

extension PublicationStore where Output == PublishedEditions {
    /// A store that activates only complete publications from `source`.
    ///
    /// The permission is read last, when the content is loaded, so a withdrawal during a slow load still counts. If it
    /// cannot be read, nothing is served; if only the content fails, the output stays as long as the permission covers it.
    public init(_ source: PublicationSource) {
        self.init(
            capture: {
                let content: Result<LoadedPublication, any Error>
                do { content = .success(try await LoadedPublication(source.capture())) }
                catch {
                    if error is CancellationError || Task.isCancelled { throw CancellationError() }
                    content = .failure(error)
                }
                do { return PublishedEditions.Source(content: content, permission: .success(try await source.permission())) }
                catch {
                    if error is CancellationError || Task.isCancelled { throw CancellationError() }
                    return PublishedEditions.Source(content: content, permission: .failure(error))
                }
            },
            authorize: { try $0.permission.get() },
            prepare: { PublishedEditions(try $0.content.get(), permission: $1) })
    }
}

/// Pages rendered from publications, kept by generation, edition and passage.
///
/// The cache never decides what is served. Each request starts from the store's current output, so a page of a
/// withdrawn or replaced publication is not found any more, even while its bytes are still in memory.
public actor PageCache {
    private struct Key: Hashable { let generation: ContentGeneration, edition: String, id: String }
    private var pages: [Key: String] = [:]
    public private(set) var rendered = 0
    public var count: Int { pages.count }

    public init() {}

    public func page(_ id: String, in edition: String, from store: PublicationStore<PublishedEditions>) async throws -> String? {
        guard let output = await store.current, let passage = try output.passage(id, in: edition) else { return nil }
        let key = Key(generation: output.generation, edition: edition, id: id)
        if let page = pages[key] { return page }
        rendered += 1
        let page = "\(passage.text)\n\(passage.source)\n"
        pages[key] = page
        return page
    }

    /// Drops the pages of every other generation, or all of them if nothing is served.
    public func purge(keeping generation: ContentGeneration?) { pages = pages.filter { $0.key.generation == generation } }
}
