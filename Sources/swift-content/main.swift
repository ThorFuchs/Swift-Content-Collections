// Compiled only with the `CLI` package trait (on by default); see ADR 0021.
#if CLI
import ContentCLI
import Foundation
#if canImport(Android)
import Android
#endif

// Thin entry point: streams, colors, and Ctrl-C handling. All behavior lives in ContentCLI.

let environment = ProcessInfo.processInfo.environment
let colorAllowed = environment["NO_COLOR"] == nil && environment["TERM"] != "dumb"
let streams = CLIStreams(
    stdout: { FileHandle.standardOutput.write(Data($0.utf8)) },
    stderr: { FileHandle.standardError.write(Data($0.utf8)) },
    colorStdout: colorAllowed && isatty(STDOUT_FILENO) == 1,
    colorStderr: colorAllowed && isatty(STDERR_FILENO) == 1
)

let work = Task {
    await ContentCLI.run(Array(CommandLine.arguments.dropFirst()), streams: streams,
                         currentDirectory: URL(fileURLWithPath: FileManager.default.currentDirectoryPath, isDirectory: true))
}

#if !os(WASI)  // WASI has no signals; the host ends the process.
// The first Ctrl-C cancels the load cooperatively (exit 130); the default handler is restored for a second one.
signal(SIGINT, SIG_IGN)
let interrupt = DispatchSource.makeSignalSource(signal: SIGINT, queue: .main)
interrupt.setEventHandler {
    work.cancel()
    signal(SIGINT, SIG_DFL)
}
interrupt.resume()
#endif

exit(await work.value)
#else
import Foundation
FileHandle.standardError.write(Data("swift-content was built without the CLI trait.\n".utf8))
exit(1)
#endif
