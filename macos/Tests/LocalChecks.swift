import Foundation
@main struct LocalChecks {
    static func main() async throws {
        let home = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: home) }
        let a = ["account": Data("A".utf8), "adi-state": Data("A-state".utf8), "storefront": Data("US".utf8)]
        let b = ["account": Data("B".utf8), "cookies": Data("cookie-B".utf8)]
        for expected in [a, b, b.merging(["adi-state": Data("B-state".utf8)]) { _, new in new }, a, [:], b] {
            try AccountSession.replace(expected, at: home)
            let restored = try AccountSession.read(home)
            precondition(restored == expected)
        }
        precondition(AccountSession.field("storefront", in: #"email=a@b name=A storefront="US""#) == "US")
        precondition(AccountSession.field("email", in: #"{"email":"a@b"}"#) == "a@b")
        precondition(AccountSession.field("releaseDate", in: "releaseDate=2025-03-01, displayVersion=1.0") == "2025-03-01")
        let legacy = StoreApp.legacyHistory("Film: 10 Movie (HD) 09.09.2025\nClip: 11 Video\nТест: 12 iOS App 09.09.2025")
        precondition(legacy.map(\.id) == ["12"] && legacy[0].purchaseDate == "09.09.2025")
        print("PASS: A/B/empty/restore ADI, cookies, storefront, auth and version fields, legacy media")
        let parser = InstallationOutput()
        parser.consume("Copying 'sample' to device...\n")
        precondition(parser.snapshot().fraction == nil && !parser.snapshot().installing)
        parser.consume("Install: InstallingApplication (4")
        parser.consume("2%)\r")
        precondition(parser.snapshot().fraction == 0.42 && parser.snapshot().installing)
        parser.consume("Install: Complete\n")
        precondition(parser.snapshot().fraction == nil)
        parser.consume("Install: InstallingApplication (999%)\nHTTP 50%\n")
        precondition(parser.snapshot().fraction == nil)
        parser.consume("ERROR: Install failed")
        precondition(parser.snapshot(final: true).reportedError)
        let upgrade = InstallationOutput(); upgrade.consume("Upgrade: InstallingApplication (75%)\r")
        precondition(upgrade.snapshot().fraction == 0.75)
        print("PASS: installation split/CR/EOF, stages, unknown/invalid percentages and installer errors")
        let root = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let tools = root.appendingPathComponent("MainApp/" + DeviceTools.architecture)
        try FileManager.default.createDirectory(at: tools, withIntermediateDirectories: true)
        let cli = tools.appendingPathComponent("idevice_id")
        try Data([0xcf, 0xfa, 0xed, 0xfe]).write(to: cli)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: cli.path)
        precondition(DeviceTools.resolve("idevice_id", resources: root) == cli)
        precondition(DeviceTools.resolve("ideviceinfo", resources: root) == nil)
        precondition(DeviceTools.resolve("../idevice_id", resources: root) == nil)
        precondition(DeviceTools.resolve("idevice_id", resources: root, externalDirectory: tools.path) == cli)
        precondition(DeviceTools.resolve("idevice_id", resources: root, externalDirectory: root.path) == nil)
        try FileManager.default.setAttributes([.posixPermissions: 0o644], ofItemAtPath: cli.path)
        precondition(DeviceTools.resolve("idevice_id", resources: root) == nil)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: cli.path)
        try Data("damaged".utf8).write(to: cli)
        precondition(DeviceTools.resolve("idevice_id", resources: root) == nil)
        do { try DeviceTools.validateLibraries(nextTo: cli); preconditionFailure("Missing libraries accepted") }
        catch { precondition(error.localizedDescription.contains("libimobiledevice")) }
        for library in ["libimobiledevice-1.0.6.dylib", "libplist-2.0.12.dylib"] {
            try Data([0xcf, 0xfa, 0xed, 0xfe]).write(to: tools.appendingPathComponent(library))
        }
        try DeviceTools.validateLibraries(nextTo: cli)
        try Data("corrupt".utf8).write(to: tools.appendingPathComponent("libplist-2.0.12.dylib"))
        do { try DeviceTools.validateLibraries(nextTo: cli); preconditionFailure("Corrupt library accepted") }
        catch { precondition(error.localizedDescription.contains("libplist")) }
        let suite = "IPA-UI06-tests-" + UUID().uuidString
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        for theme in AppAppearance.allCases {
            defaults.set(theme.rawValue, forKey: "appearance")
            precondition(AppAppearance.restored(UserDefaults(suiteName: suite)!.string(forKey: "appearance")) == theme)
        }
        precondition(AppAppearance.restored(nil) == .system && AppAppearance.restored("bad") == .system)
        print("PASS: bundled resolution, missing/non-executable components, explicit external override, theme persistence")
        let devices = [Device(id: "a", name: "Real name", os: "18", network: false), Device(id: "b", name: "Other", os: "18", network: false)]
        precondition(Device.selectedID("", in: devices) == "a")
        precondition(Device.selectedID("b", in: devices) == "b")
        precondition(Device.selectedID("removed", in: devices) == "a")
        precondition(Device.selectedID("b", in: []) == "")
        print("PASS: device selection initially, preserved, removed, disconnected")
        let apps = StoreApp.parse(#"{"apps":[{"id":123,"name":"Тест 🎵 العربية","kind":"iOS App","purchaseDate":"2020-01-01"}]}"#)!
        precondition(apps.count == 1 && apps[0].name == "Тест 🎵 العربية")
        precondition(StoreApp.list("App: Test: 123456\nДругой: 7654321").count == 2)
        precondition(StoreApp.parse("HTTP 500") == nil)
        let progress = DownloadOutput()
        progress.consume("PROG"); progress.consume("RESS:51\r51% (428 MB/843 MB, 5.2 MB/s)\r")
        precondition(progress.snapshot().fraction == 0.51)
        precondition(progress.snapshot().detail == "428 MB/843 MB")
        precondition(progress.snapshot().speed == "5.2 MB/s")
        progress.consume("PROGRESS:999\nHTTP 401\n")
        precondition(progress.snapshot().fraction == 0.51)
        progress.consume("PROGRESS:100")
        precondition(progress.snapshot(final: true).fraction == 1)
        let unknown = DownloadOutput(); unknown.consume("Preparing account 123\n")
        precondition(unknown.snapshot().fraction == nil)
        print("PASS: split progress, CR frames, real CLI units, unknown totals, invalid percent, EOF flush")
        let runner = ProcessService()
        let bounded = try await runner.run(URL(fileURLWithPath: "/usr/bin/printf"), ["%s", String(repeating: "x", count: 50000)], cwd: URL(fileURLWithPath: "/tmp"), outputLimit: 1024)
        precondition(bounded.output.utf8.count == 1024)
        for i in 0..<10000 { progress.consume("PROGRESS:\(i % 101)\r") }
        precondition(progress.snapshot().fraction != nil)
        let value = "a b;$(touch /tmp/never-execute-ipa-manager)"
        let result = try await runner.run(URL(fileURLWithPath: "/usr/bin/printf"), ["%s",value], cwd: URL(fileURLWithPath: "/tmp"))
        precondition(result.status == 0 && result.output == value)
        let ipa = try await IPAInspector.inspect(URL(fileURLWithPath: "/tmp/ipa-manager-tests/valid.ipa"))
        precondition(ipa.version == "2.7" && ipa.minimumOS == "15.0" && ipa.name == "Тест 🎵 العربية")
        do { _ = try await IPAInspector.inspect(URL(fileURLWithPath: "/tmp/ipa-manager-tests/bad.ipa")); fatalError("Symlink plist accepted") } catch { }
        let interactive = ProcessService()
        let t = Task { try await interactive.run(URL(fileURLWithPath: "/bin/cat"), [], cwd: URL(fileURLWithPath: "/tmp"), interactive: true) }
        try await Task.sleep(nanoseconds: 200_000_000); interactive.send("PTY response"); try await Task.sleep(nanoseconds: 200_000_000); interactive.cancel()
        let response = try await t.value
        precondition(response.output.contains("PTY response"))
        print("PASS: Unicode history, list parser, invalid response, literal argv, IPA metadata, safe symlink, rejected symlink plist, PTY input and cancel")
    }
}
