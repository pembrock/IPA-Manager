import Foundation

enum IPAInspector {
    static func inspect(_ url: URL) async throws -> IPA {
        let data = try Data(contentsOf: url, options: .mappedIfSafe)
        func number(_ at: Int, _ count: Int) -> UInt64 {
            guard at >= 0, at + count <= data.count else { return 0 }
            return (0..<count).reduce(0) { $0 | UInt64(data[at + $1]) << ($1 * 8) }
        }
        var end: Int?
        if data.count >= 22 {
            for at in stride(from: data.count - 22, through: max(0, data.count - 65557), by: -1) {
                if number(at, 4) == 0x06054b50 && at + 22 + Int(number(at + 20, 2)) == data.count { end = at; break }
            }
        }
        guard let end else { throw failure("Invalid ZIP") }
        let count = Int(number(end + 10, 2)); var offset = Int(number(end + 16, 4))
        guard count < 65535, offset < data.count else { throw failure("ZIP64 is not supported") }
        var info: String?
        for _ in 0..<count {
            guard offset + 46 <= data.count, number(offset, 4) == 0x02014b50 else { throw failure("Invalid ZIP directory") }
            let length = Int(number(offset + 28, 2)); let extra = Int(number(offset + 30, 2)); let comment = Int(number(offset + 32, 2))
            guard offset + 46 + length + extra + comment <= data.count else { throw failure("Invalid ZIP entry") }
            let name = String(decoding: data[(offset + 46)..<(offset + 46 + length)], as: UTF8.self)
            let parts = name.split(separator: "/")
            if parts.count == 3 && parts[0] == "Payload" && parts[1].hasSuffix(".app") && parts[2] == "Info.plist" {
                let mode = number(offset + 38, 4) >> 16
                guard mode & 0xf000 != 0xa000, number(offset + 24, 4) < 16_777_216, number(offset + 8, 2) & 1 == 0, info == nil else { throw failure("Invalid or ambiguous Info.plist") }
                info = name
            }
            offset += 46 + length + extra + comment
        }
        guard let info else { throw failure("Payload/*.app/Info.plist is missing") }
        // Read only the selected archive member. Never extract or follow links.
        let pattern = info.reduce("") { $0 + ("\\*?[]".contains($1) ? "\\" : "") + String($1) }
        let r = try await binaryOutput(URL(fileURLWithPath: "/usr/bin/unzip"), ["-p", url.path, pattern])
        guard let plist = try PropertyListSerialization.propertyList(from: r, format: nil) as? [String: Any], let bundle = plist["CFBundleIdentifier"] as? String else { throw failure("Invalid app plist") }
        return IPA(path: url.path, name: plist["CFBundleDisplayName"] as? String ?? plist["CFBundleName"] as? String ?? url.deletingPathExtension().lastPathComponent, bundleID: bundle, version: plist["CFBundleShortVersionString"] as? String ?? plist["CFBundleVersion"] as? String ?? "?", minimumOS: plist["MinimumOSVersion"] as? String ?? "?", size: Int64(data.count))
    }
    static func failure(_ text: String) -> NSError { NSError(domain: "IPA", code: 1, userInfo: [NSLocalizedDescriptionKey: text]) }
    static func binaryOutput(_ executable: URL, _ args: [String]) async throws -> Data {
        try await withCheckedThrowingContinuation { c in DispatchQueue.global().async {
            let p = Process(); p.executableURL = executable; p.arguments = args
            let pipe = Pipe(); p.standardOutput = pipe; p.standardError = FileHandle.nullDevice
            do { try p.run(); let bytes = pipe.fileHandleForReading.readDataToEndOfFile(); p.waitUntilExit()
                guard p.terminationStatus == 0 else { throw failure("Cannot read archive member") }; c.resume(returning: bytes)
            } catch { c.resume(throwing: error) }
        } }
    }
}
