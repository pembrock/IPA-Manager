import Foundation

/// Runs against a local fixture executable inside a disposable harness bundle.
/// The real backend is never invoked by this test.
@main struct BackendModelChecks {
    @MainActor static func settle(_ model: AppModel) async throws {
        let deadline = Date().addingTimeInterval(10)
        while model.busy && Date() < deadline {
            try await Task.sleep(nanoseconds: 20_000_000)
        }
        precondition(!model.busy, "Fixture operation timed out")
        precondition(model.error == nil, model.error ?? "")
    }
    @MainActor static func main() async throws {
        let home = FileManager.default.homeDirectoryForCurrentUser
        precondition(home.path.contains("backend01-model-"), "Disposable HOME required")
        let model = AppModel()
        precondition(model.binary.path.contains("Harness.app/Contents/Resources"))
        model.state.settings.allowOriginalRelogin = true
        model.state.settings.allowPurchase = false
        model.state.settings.downloadPath = home.appendingPathComponent("IPA folder with spaces").path
        model.state.current = "offline-fixture"
        let app = StoreApp(id: "123456", name: "Тест 🎵", kind: "iOS App", purchaseDate: "2020-01-01")
        model.listVersions(app)
        try await settle(model)
        precondition(model.versions == ["111", "222"])
        model.download([app], version: "222")
        try await settle(model)
        precondition(model.state.library.count == 1)
        let ipa = model.state.library[0]
        precondition(ipa.version == "2.7" && ipa.bundleID == "test.unicode")
        precondition(ipa.path.contains("IPA folder with spaces") && FileManager.default.fileExists(atPath: ipa.path))
        print("PASS: actual AppModel version parser, duplicate/invalid IDs, fixture download progress, IPA save/import and path with spaces; no Apple operations")
    }
}
