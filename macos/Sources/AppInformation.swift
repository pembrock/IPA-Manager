import Foundation

enum AppInformation {
    static func version(info: [String: Any]) -> String {
        let version = (info["CFBundleShortVersionString"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let build = (info["CFBundleVersion"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard !version.isEmpty else { return build.isEmpty ? "—" : "Build \(build)" }
        return build.isEmpty ? version : "\(version) (\(build))"
    }
    static var version: String { version(info: Bundle.main.infoDictionary ?? [:]) }
    static let backend = "IPA Downloader 4.4.3"
    static let backendCommit = "83246aeb8a790548eef7ece1bb8d2bc808a3c1bf"
    // Deliberate allowlist: never serialize SavedState, logs, errors, process
    // environment, auth output or Keychain into the clipboard report.
    static func diagnostics(bundle: Bundle = .main) -> String {
        let resources = bundle.resourceURL
        let tools = DeviceTools.names.map { name in
            let path = DeviceTools.resolve(name, resources: resources, externalDirectory: DeviceTools.externalDirectory)?.path ?? "Missing / damaged"
            return "\(name): \(path)"
        }
        return (["IPA Manager: \(version(info: bundle.infoDictionary ?? [:]))",
                 "macOS: \(ProcessInfo.processInfo.operatingSystemVersionString)",
                 "Backend: \(backend)", "Backend commit: \(backendCommit)",
                 "Architecture: \(DeviceTools.architecture)",
                 "ipatool: \(resources?.appendingPathComponent("MainApp/" + DeviceTools.architecture + "/ipatool-cpp-" + DeviceTools.architecture.replacingOccurrences(of: "_", with: "-")).path ?? "Missing")",
                 "PowerShell runtime: \(resources?.appendingPathComponent("pwsh").path ?? "Missing")",
                 "Device tools source: \(DeviceTools.externalDirectory == nil ? "Bundled" : "Explicit diagnostic override (IPA_MANAGER_DEVICE_TOOLS_DIR)")"] + tools).joined(separator: "\n")
    }
}
