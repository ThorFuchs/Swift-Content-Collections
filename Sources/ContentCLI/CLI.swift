// Compiled only with the `CLI` package trait (on by default); see ADR 0021.
#if CLI
import ArgumentParser
import ContentCollections
import ContentCollectionsCSV
import ContentCollectionsMarkdown
import ContentCollectionsTOML
import ContentCollectionsYAML
import Foundation
import JSON

/// Where the CLI writes, and how. Injected so tests run commands in-process.
package struct CLIStreams: Sendable {
    package var stdout: @Sendable (String) -> Void
    package var stderr: @Sendable (String) -> Void
    /// Use ANSI colors on stderr (a terminal, and `NO_COLOR` unset).
    package var colorStderr: Bool
    /// Use ANSI colors on stdout for the text summary.
    package var colorStdout: Bool

    package init(stdout: @escaping @Sendable (String) -> Void, stderr: @escaping @Sendable (String) -> Void,
                colorStdout: Bool = false, colorStderr: Bool = false) {
        self.stdout = stdout; self.stderr = stderr; self.colorStdout = colorStdout; self.colorStderr = colorStderr
    }
}

/// Exit codes, SPEC §14.
package enum CLIExit {
    package static let success: Int32 = 0
    /// The content has errors.
    package static let contentErrors: Int32 = 1
    /// Usage, manifest or configuration errors.
    package static let usage: Int32 = 2
    /// Interrupted (SIGINT convention).
    package static let cancelled: Int32 = 130
}

package enum ContentCLI {
    package static let version = "0.1.0"

    /// Runs one invocation. `arguments` excludes the executable name.
    package static func run(_ arguments: [String], streams: CLIStreams, currentDirectory: URL) async -> Int32 {
        let command: ParsableCommand
        do {
            command = try SwiftContent.parseAsRoot(arguments)
        } catch {
            let message = SwiftContent.fullMessage(for: error)
            if SwiftContent.exitCode(for: error) == .success {   // --version
                streams.stdout(message.hasSuffix("\n") ? message : message + "\n")
                return CLIExit.success
            }
            streams.stderr(message.hasSuffix("\n") ? message : message + "\n")
            return CLIExit.usage
        }
        switch command {
        case let check as Check: return await check.execute(streams: streams, currentDirectory: currentDirectory)
        case let export as Export: return await export.execute(streams: streams, currentDirectory: currentDirectory)
        default:
            // `--help`, `-h` and `help [subcommand]` parse to ArgumentParser's internal help command.
            // Show the named subcommand's help, or the overview.
            let text = switch arguments.first(where: { ["check", "export"].contains($0) }) {
            case "check": SwiftContent.helpMessage(for: Check.self)
            case "export": SwiftContent.helpMessage(for: Export.self)
            default: SwiftContent.helpMessage()
            }
            streams.stdout(text.hasSuffix("\n") ? text : text + "\n")
            return CLIExit.success
        }
    }
}

// MARK: - Commands

struct SwiftContent: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "swift-content",
        abstract: "Validate and export Swift Content Collections.",
        discussion: """
        Reads the content.json manifest in the content root, loads every collection \
        (JSON, YAML, TOML, CSV, Markdown with YAML frontmatter), validates it against its \
        JSON Schema and checks references and views. Nothing is written unless you ask for it.

        Exit codes: 0 success, 1 content errors, 2 usage or configuration errors, 130 interrupted.
        """,
        version: ContentCLI.version,
        subcommands: [Check.self, Export.self]
    )
}

struct ContentLocationOptions: ParsableArguments {
    @Option(name: .long, help: ArgumentHelp("The content root.", valueName: "directory"))
    var root: String = "."

    @Option(name: .long, help: ArgumentHelp("The manifest, relative to the content root.", valueName: "file"))
    var config: String = "content.json"
}

enum ReportFormat: String, ExpressibleByArgument, CaseIterable {
    case text, json
}

struct Check: ParsableCommand {
    static let configuration = CommandConfiguration(
        abstract: "Load and validate all content; report every problem.",
        discussion: """
        Text output: a summary on stdout when valid; errors on stderr as `file:line: error: …` lines \
        that editors and Xcode can jump to. JSON output: one report object on stdout in both cases.
        """
    )

    @OptionGroup var location: ContentLocationOptions

    @Option(name: .long, help: "Report format.")
    var format: ReportFormat = .text

    func execute(streams: CLIStreams, currentDirectory: URL) async -> Int32 {
        let session = Session(location: location, streams: streams, currentDirectory: currentDirectory)
        switch await session.load() {
        case .success(let snapshot):
            switch format {
            case .text: streams.stdout(Report.summary(snapshot, color: streams.colorStdout))
            case .json: streams.stdout(Report.json(Report.validReport(snapshot)))
            }
            return CLIExit.success
        case .failure(let outcome):
            switch (format, outcome) {
            case (.json, .invalid(let failure, let code)):
                streams.stdout(Report.json(Report.invalidReport(failure)))
                return code
            default:
                return session.report(outcome)
            }
        }
    }
}

struct Export: ParsableCommand {
    static let configuration = CommandConfiguration(
        abstract: "Write validated content as deterministic JSON.",
        discussion: """
        Exports the whole snapshot, one collection, or one view. Every entry is \
        {"id", "source", "data", "html"} with "id" and "html" only when present. Numbers keep their \
        exact spelling and keys their source order. With --output the file is replaced atomically; \
        without it the JSON goes to stdout. Nothing is written when the content has errors.
        """
    )

    @OptionGroup var location: ContentLocationOptions

    @Option(name: .long, help: ArgumentHelp("Export only this collection.", valueName: "name"))
    var collection: String?

    @Option(name: .long, help: ArgumentHelp("Export only this view.", valueName: "name"))
    var view: String?

    @Option(name: [.short, .long], help: ArgumentHelp("Write to this file instead of stdout.", valueName: "file"))
    var output: String?

    @Flag(name: .long, help: "Indent the JSON.")
    var pretty = false

    func validate() throws {
        if collection != nil && view != nil {
            throw ValidationError("Use either --collection or --view, not both.")
        }
    }

    func execute(streams: CLIStreams, currentDirectory: URL) async -> Int32 {
        let session = Session(location: location, streams: streams, currentDirectory: currentDirectory)
        let snapshot: ContentSnapshot
        switch await session.load() {
        case .success(let loaded): snapshot = loaded
        case .failure(let outcome): return session.report(outcome)
        }
        let value: JSON
        do {
            if let collection { value = try Report.collection(collection, in: snapshot) }
            else if let view { value = try Report.view(try snapshot.view(view)) }
            else { value = try Report.snapshot(snapshot) }
        } catch let error as ContentError {
            streams.stderr(Report.errorLine(error, root: nil, color: streams.colorStderr))
            return CLIExit.usage
        } catch {
            streams.stderr("error: export failed\n")
            return CLIExit.contentErrors
        }
        let text = Report.json(value, pretty: pretty)
        guard let output else {
            streams.stdout(text)
            return CLIExit.success
        }
        let target = Session.resolve(output, in: currentDirectory)
        do {
            try AtomicFile.write(Data(text.utf8), to: target)
            return CLIExit.success
        } catch {
            streams.stderr("\(output): error: could not write the output file (\(error.localizedDescription))\n")
            return CLIExit.contentErrors
        }
    }
}
#endif
