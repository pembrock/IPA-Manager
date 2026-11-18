import AppKit

@main struct SettingsChecks {
    @MainActor static func main() throws {
        let app = NSApplication.shared
        let previousAppearance = app.appearance
        defer { app.appearance = previousAppearance }
        app.appearance = nil
        let inherited = app.effectiveAppearance.bestMatch(from: [.aqua, .darkAqua])
        let sequences: [[AppAppearance]] = [
            [.system, .light, .system], [.system, .dark, .system],
            [.light, .dark, .system], [.dark, .light, .system]
        ]
        let suite = "IPA-UI061-" + UUID().uuidString
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        for sequence in sequences {
            for value in sequence {
                defaults.set(value.rawValue, forKey: "appearance")
                let restored = AppAppearance.restored(UserDefaults(suiteName: suite)!.string(forKey: "appearance"))
                precondition(restored == value)
                restored.apply(to: app)
                precondition(app.appearance?.name == value.nativeAppearance?.name)
                if value == .system {
                    precondition(app.appearance == nil)
                    precondition(app.effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == inherited)
                }
            }
        }
        precondition(AppAppearance.restored("invalid").nativeAppearance == nil)
        print("PASS: four theme sequences, System=nil with live native inheritance, saved theme restoration")

        var state = SavedState()
        state.settings.english = true; state.settings.installer = true; state.settings.allowOriginalRelogin = true
        state.settings.downloadPath = "/tmp/Приложения/IPA"
        state.current = "saved@example.com"; state.accounts = [state.current]
        let restoredState = try JSONDecoder().decode(SavedState.self, from: JSONEncoder().encode(state))
        precondition(restoredState.settings == state.settings && restoredState.accounts == state.accounts && restoredState.current == state.current)
        precondition(AppInformation.version(info: [:]) == "—")
        precondition(AppInformation.version(info: ["CFBundleShortVersionString": "2.3", "CFBundleVersion": "7"]) == "2.3 (7)")
        precondition(AppInformation.version(info: ["CFBundleShortVersionString": "2.3"]) == "2.3")
        let product = URL(fileURLWithPath: FileManager.default.currentDirectoryPath).appendingPathComponent(".DerivedData/Build/Products/Debug/IPA Manager.app")
        let bundle = Bundle(url: product)!
        let version = bundle.object(forInfoDictionaryKey: "CFBundleShortVersionString") as! String
        let build = bundle.object(forInfoDictionaryKey: "CFBundleVersion") as! String
        precondition(AppInformation.version(info: bundle.infoDictionary!) == "\(version) (\(build))")
        let report = AppInformation.diagnostics(bundle: bundle)
        precondition(report.contains("IPA Manager: \(version) (\(build))"))
        for secret in ["saved@example.com", "password=", "cookies=", "token=", "Keychain"] { precondition(!report.contains(secret)) }
        print("PASS: settings roundtrip, actual bundle version \(version) (\(build)), allowlisted credential-free diagnostics")
    }
}
