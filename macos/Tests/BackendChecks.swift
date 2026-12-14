import Foundation

/// Backend launcher must set a disposable HOME; only offline commands below.
@main struct BackendChecks {
    static func main() async throws {
        let executable = URL(fileURLWithPath: CommandLine.arguments[1])
        let cwd = URL(fileURLWithPath: CommandLine.arguments[2])
        for interactive in [false, true] {
            let runner = ProcessService()
            let help = try await runner.run(executable, ["help"], cwd: cwd, interactive: interactive, timeout: 10)
            precondition(help.status == 0 && !help.timedOut)
            for token in ["auth login", "--auth-code", "--external-version-id", "get-version-metadata", "--purchase"] {
                precondition(help.output.contains(token))
            }
            let error = try await runner.run(executable, ["--format", "invalid"], cwd: cwd, interactive: interactive, timeout: 10)
            precondition(error.status == 1 && error.output.contains("invalid format"))
        }
        print("PASS: actual candidate through existing ProcessService, pipe/PTY, bounded help/error and path with spaces")
    }
}
