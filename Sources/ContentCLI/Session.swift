// Compiled only with the `CLI` package trait (on by default); see ADR 0021.
#if CLI
import ContentCollections
import ContentCollectionsCSV
import ContentCollectionsMarkdown
import ContentCollectionsTOML
import ContentCollectionsYAML
import Foundation
#if canImport(Android)
import Android
#endif

/// Why a load produced no snapshot.
enum LoadOutcome: Error {
    /// The manifest or content has errors; `code` is the exit code (1 content, 2 configuration).
    case invalid(ContentLoadFailure, code: Int32)
    case cancelled
}

/// One command's view of the content root: resolves paths, loads, and reports failures.
struct Session {
    let location: ContentLocationOptions
    let streams: CLIStreams
    let currentDirectory: URL

    /// Every format the CLI knows: json, yaml, toml, csv, and markdown with yaml frontmatter.
    static let formats = ContentFormatRegistry.standard
        .registeringYAML()
        .registeringTOML()
        .registeringCSV()
        .registeringMarkdown(frontmatter: ["yaml": .yaml])

    var root: URL { Self.resolve(location.root, in: currentDirectory) }

    /// Resolves a user-supplied path against the working directory, whether or not that URL ends in `/`.
    static func resolve(_ path: String, in directory: URL) -> URL {
        let url = path.hasPrefix("/") ? URL(fileURLWithPath: path) : directory.appendingPathComponent(path)
        return url.standardizedFileURL
    }

    func load() async -> Result<ContentSnapshot, LoadOutcome> {
        do {
            let configuration = try ContentConfiguration.manifest(location.config, root: root, formats: Self.formats)
            return .success(try await ContentLoader(root: root, configuration: configuration).load())
        } catch let failure as ContentLoadFailure where !Task.isCancelled {
            // Setup problems (manifest, configuration, missing root) exit 2; anything about the content exits 1.
            let configurationOnly = failure.errors.allSatisfy { error in
                error.code == .configuration || (error.collection == nil && (error.location == nil || error.location?.file == location.config))
            }
            return .failure(.invalid(failure, code: configurationOnly ? CLIExit.usage : CLIExit.contentErrors))
        } catch {
            return .failure(.cancelled)
        }
    }

    /// Prints a failure to stderr as editor-friendly lines plus a summary, and returns the exit code.
    func report(_ outcome: LoadOutcome) -> Int32 {
        switch outcome {
        case .cancelled:
            streams.stderr("error: interrupted\n")
            return CLIExit.cancelled
        case .invalid(let failure, let code):
            var text = ""
            for error in failure.errors { text += Report.errorLine(error, root: location.root, color: streams.colorStderr) }
            text += Report.failureSummary(failure, color: streams.colorStderr)
            streams.stderr(text)
            return code
        }
    }
}

/// Replaces a file atomically: write a temporary sibling, then rename over the target.
enum AtomicFile {
    static func write(_ data: Data, to target: URL) throws {
        let directory = target.deletingLastPathComponent()
        let temporary = directory.appendingPathComponent(".\(target.lastPathComponent).\(UUID().uuidString).tmp")
        try data.write(to: temporary, options: .withoutOverwriting)
        guard rename(temporary.path, target.path) == 0 else {
            let code = errno
            try? FileManager.default.removeItem(at: temporary)
            throw CocoaError(.fileWriteUnknown, userInfo: [NSLocalizedDescriptionKey: String(cString: strerror(code))])
        }
    }
}
#endif
