import Foundation
@main struct LoginChecks {
    static func main() async throws {
        let parser = LoginPrompts()
        precondition(parser.consume("\u{1b}[3").isEmpty)
        precondition(parser.consume("1mEnter em").isEmpty)
        precondition(parser.consume("ail:\u{1b}[0m ") == [.email])
        precondition(parser.consume("Enter email: ").isEmpty)
        precondition(parser.consume("Enter pass").isEmpty)
        precondition(parser.consume("word: ") == [.password])
        precondition(parser.consume("Enter 2FA code: ") == [.code])
        precondition(parser.consume("Enter 2FA code: ") == [.code])
        _ = parser.consume("Login error: something went wrong (status=")
        _ = parser.consume("204)")
        precondition(parser.status204)
        let runner = ProcessService(); let liveParser = LoginPrompts()
        let result = try await runner.run(URL(fileURLWithPath: "/bin/sh"), ["Tests/login-fixture.sh"], cwd: URL(fileURLWithPath: FileManager.default.currentDirectoryPath), interactive: true, retainOutput: false, timeout: 5) { chunk in
            for event in liveParser.consume(chunk) {
                switch event { case .email: runner.send("fixture@example.invalid"); case .password: runner.send("fixture-password"); case .code: runner.send("123456") }
            }
        }
        precondition(result.status == 0 && result.output.isEmpty)
        let cr = LoginPrompts()
        precondition(cr.consume("\rEnter email: ") == [.email])
        let errorParser = LoginPrompts(); let errorRunner = ProcessService()
        let failed = try await errorRunner.run(URL(fileURLWithPath: "/bin/sh"), ["-c", "printf 'Login error: something went wrong (status=204)\r'; exit 7"], cwd: URL(fileURLWithPath: "/tmp"), interactive: true, retainOutput: false, timeout: 3) { _ = errorParser.consume($0) }
        precondition(failed.status == 7 && errorParser.status204 && failed.output.isEmpty)
        let stalled = ProcessService(); let start = Date()
        let expired = try await stalled.run(URL(fileURLWithPath: "/bin/sh"), ["-c", "trap '' TERM; exec /bin/sleep 30"], cwd: URL(fileURLWithPath: "/tmp"), interactive: true, retainOutput: false, timeout: 0.3)
        precondition(expired.timedOut && expired.status != 0 && Date().timeIntervalSince(start) < 4)
        let cancelled = ProcessService()
        let task = Task { try await cancelled.run(URL(fileURLWithPath: "/bin/sh"), ["-c", "trap '' TERM; exec /bin/sleep 30"], cwd: URL(fileURLWithPath: "/tmp"), interactive: true, retainOutput: false, timeout: 5) }
        try await Task.sleep(nanoseconds: 200_000_000); cancelled.cancel()
        let cancelledResult = try await task.value
        precondition(cancelled.isCancelled && !cancelledResult.timedOut && cancelledResult.status != 0)
        print("PASS: CR, EOF, exit 7 distinct from status204, bounded timeout, cancellation escalates past ignored SIGTERM")
        print("PASS: split/ANSI/no-newline prompts, duplicate suppression, repeat 2FA, status=204 detection, PTY automatic responses, empty transcript")
    }
}
