import Foundation

/// Only prompt events leave this transient buffer; no transcript is produced.
final class LoginPrompts: @unchecked Sendable {
    enum Event: Equatable { case email, password, code }
    private var buffer = ""
    private var sentEmail = false
    private var sentPassword = false
    private(set) var status204 = false
    func consume(_ chunk: String) -> [Event] {
        buffer += chunk
        buffer = buffer.replacingOccurrences(of: "\u{1b}\\[[0-?]*[ -/]*[@-~]", with: "", options: .regularExpression)
        if buffer.range(of: "status\\s*=\\s*204", options: .regularExpression) != nil { status204 = true }
        var events: [Event] = []
        if !sentEmail, buffer.contains("Enter email:") { sentEmail = true; events.append(.email) }
        if !sentPassword, buffer.contains("Enter password:") { sentPassword = true; events.append(.password) }
        if let range = buffer.range(of: "Enter 2FA code:") { events.append(.code); buffer.removeSubrange(buffer.startIndex..<range.upperBound) }
        if buffer.count > 2048 { buffer = String(buffer.suffix(1024)) }
        return events
    }
}
