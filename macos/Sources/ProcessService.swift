import Foundation
import Darwin

struct CommandResult { var status: Int32; var output: String; var timedOut = false }
final class ProcessService: @unchecked Sendable {
    private let lock = NSLock()
    private var process: Process?
    private var input: FileHandle?
    private var cancelled = false
    var isCancelled: Bool { lock.lock(); defer { lock.unlock() }; return cancelled }
    func resetCancellation() { lock.lock(); cancelled = false; lock.unlock() }
    @discardableResult func send(_ value: String) -> Bool {
        lock.lock(); let h = input; lock.unlock()
        guard let h else { return false }
        do { try h.write(contentsOf: Data((value + "\n").utf8)); return true } catch { return false }
    }
    private func stop(_ p: Process) {
        guard p.isRunning else { return }
        let pid = p.processIdentifier
        guard pid > 1 else { return }
        let group = getpgid(pid) == pid
        if group { kill(-pid, SIGTERM) } else if p.isRunning { p.terminate() }
        DispatchQueue.global().asyncAfter(deadline: .now() + 1) { [weak self] in
            guard let self else { return }
            self.lock.lock(); let current = self.process === p; self.lock.unlock()
            if current { if group { kill(-pid, SIGKILL) } else if p.isRunning { kill(pid, SIGKILL) } }
        }
    }
    func cancel() { lock.lock(); cancelled = true; let p = process; lock.unlock(); if let p { stop(p) } }
    func run(_ executable: URL, _ arguments: [String], cwd: URL, interactive: Bool = false, retainOutput: Bool = true, outputLimit: Int? = nil, timeout: TimeInterval? = nil, onEvent: @escaping @Sendable (String) -> Void = { _ in }, onOutput: @escaping @Sendable (String) -> Void = { _ in }) async throws -> CommandResult {
        try await withCheckedThrowingContinuation { continuation in
            DispatchQueue.global().async {
                let p = Process(); p.executableURL = executable; p.arguments = arguments; p.currentDirectoryURL = cwd
                var master: Int32 = -1; var slave: Int32 = -1
                let read: FileHandle; let write: FileHandle
                if interactive {
                    guard openpty(&master, &slave, nil, nil, nil) == 0 else { continuation.resume(throwing: NSError(domain: "PTY", code: 1)); return }
                    var mode = termios(); tcgetattr(slave, &mode); mode.c_lflag &= ~tcflag_t(ECHO); tcsetattr(slave, TCSANOW, &mode)
                    read = FileHandle(fileDescriptor: master, closeOnDealloc: true)
                    write = FileHandle(fileDescriptor: slave, closeOnDealloc: true)
                    p.standardInput = write; p.standardOutput = write; p.standardError = write
                } else {
                    let pipe = Pipe(); read = pipe.fileHandleForReading; write = pipe.fileHandleForWriting
                    p.standardOutput = pipe; p.standardError = pipe; p.standardInput = FileHandle.nullDevice
                }
                self.lock.lock(); self.process = p; self.input = interactive ? read : nil; self.lock.unlock()
                do {
                    try p.run()
                    onEvent("process.started")
                    if self.isCancelled { self.stop(p) }
                    let started = Date(); var timedOut = false
                    var stoppedAt: Date?
                    if interactive { try? write.close() } else { try? write.close() }
                    var data = Data()
                    while true {
                        if !timedOut, let timeout, Date().timeIntervalSince(started) >= timeout {
                            timedOut = true; stoppedAt = Date(); onEvent("process.timeout"); self.stop(p)
                        }
                        if self.isCancelled && stoppedAt == nil { stoppedAt = Date(); onEvent("process.cancelled") }
                        if let stoppedAt, Date().timeIntervalSince(stoppedAt) > 2 { break }
                        var descriptor = pollfd(fd: read.fileDescriptor, events: Int16(POLLIN | POLLHUP), revents: 0)
                        let ready = poll(&descriptor, 1, 100)
                        if ready < 0 && errno == EINTR { continue }
                        if ready < 0 { onEvent("read.failed"); self.stop(p); break }
                        if ready == 0 { if !p.isRunning { onEvent("process.eof"); break }; continue }
                        var bytes = [UInt8](repeating: 0, count: 4096)
                        let count = Darwin.read(read.fileDescriptor, &bytes, bytes.count)
                        if count < 0 && errno == EINTR { continue }
                        if count <= 0 { onEvent(count == 0 || errno == EIO ? "process.eof" : "read.failed"); if p.isRunning { self.stop(p) }; break }
                        onEvent("read.received")
                        let chunk = Data(bytes.prefix(count))
                        if retainOutput { data.append(chunk); if let outputLimit, data.count > outputLimit { data = Data(data.suffix(outputLimit)) } }; onOutput(String(decoding: chunk, as: UTF8.self))
                    }
                    p.waitUntilExit()
                    onEvent("process.exit.\(p.terminationStatus)")
                    self.lock.lock(); self.process = nil; self.input = nil; self.lock.unlock()
                    continuation.resume(returning: CommandResult(status: p.terminationStatus, output: String(decoding: data, as: UTF8.self), timedOut: timedOut))
                } catch {
                    onEvent("process.failed")
                    self.lock.lock(); self.process = nil; self.input = nil; self.lock.unlock()
                    continuation.resume(throwing: error)
                }
            }
        }
    }
}

/// Process-thread mailbox. No per-chunk tasks or ObservableObject publications.
final class DownloadOutput: @unchecked Sendable {
    struct Snapshot { var fraction: Double?; var detail = ""; var speed = "" }
    private let lock = NSLock()
    private var pending = ""
    private var value = Snapshot()
    private let percent = try! NSRegularExpression(pattern: #"(?:PROGRESS:|\b)(\d{1,3})(?:%|(?=\s|$))"#)
    private let transfer = try! NSRegularExpression(pattern: #"\(([^()\r\n]+), ([0-9.]+ MB/s)\)"#)
    func consume(_ chunk: String) {
        lock.lock(); defer { lock.unlock() }
        pending += chunk
        while let end = pending.firstIndex(where: { $0 == "\r" || $0 == "\n" }) {
            let line = String(pending[..<end]); pending.removeSubrange(...end)
            parse(line)
        }
        if pending.utf8.count > 8192 { pending = String(pending.suffix(4096)) }
    }
    private func parse(_ line: String) {
        let ns = line as NSString
        // Only explicit CLI progress records; never interpret unrelated numbers.
        if line.contains("PROGRESS:") || line.contains("%") {
            if let m = percent.firstMatch(in: line, range: NSRange(location: 0, length: ns.length)), let n = Double(ns.substring(with: m.range(at: 1))), (0...100).contains(n) { value.fraction = n / 100 }
        }
        if let m = transfer.firstMatch(in: line, range: NSRange(location: 0, length: ns.length)) {
            value.detail = ns.substring(with: m.range(at: 1)); value.speed = ns.substring(with: m.range(at: 2))
        }
    }
    func snapshot(final: Bool = false) -> Snapshot {
        lock.lock(); defer { lock.unlock() }
        if final { parse(pending); pending = "" }
        return value
    }
}

/// Installer's CR/LF frames can be split across reads. Only explicit installer
/// status percentages count; logs/errors are retained by ProcessService.
final class InstallationOutput: @unchecked Sendable {
    struct Snapshot: Equatable {
        var installing = false
        var fraction: Double?
        var reportedError = false
    }
    private let lock = NSLock()
    private var pending = ""
    private var value = Snapshot()
    private let status = try! NSRegularExpression(pattern: #"^(?:Install|Upgrade):\s+[^\r\n]*?(?:\s+\((\d{1,3})%\))?$"#)
    func consume(_ chunk: String) {
        lock.lock(); defer { lock.unlock() }
        pending += chunk
        while let end = pending.firstIndex(where: { $0 == "\r" || $0 == "\n" }) {
            let line = String(pending[..<end]); pending.removeSubrange(...end); parse(line)
        }
        if pending.utf8.count > 8192 { pending = String(pending.suffix(4096)) }
    }
    private func parse(_ line: String) {
        if line.contains("ERROR:") || line.contains("Error:") { value.reportedError = true }
        if line.hasPrefix("Installing '") || line.hasPrefix("Upgrading '") { value.installing = true; value.fraction = nil }
        let ns = line as NSString
        guard let match = status.firstMatch(in: line, range: NSRange(location: 0, length: ns.length)) else { return }
        value.installing = true; value.fraction = nil
        if match.range(at: 1).location != NSNotFound, let percent = Double(ns.substring(with: match.range(at: 1))), (0...100).contains(percent) { value.fraction = percent / 100 }
    }
    func snapshot(final: Bool = false) -> Snapshot {
        lock.lock(); defer { lock.unlock() }
        if final && !pending.isEmpty { parse(pending); pending = "" }
        return value
    }
}
