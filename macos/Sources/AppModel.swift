import SwiftUI
import AppKit

@MainActor final class AppModel: ObservableObject {
    @Published var state: SavedState
    @Published var results: [StoreApp] = []
    @Published var popular: [StoreApp] = []
    @Published var devices: [Device] = []
    @Published var busy = false
    @Published var log = ""
    @Published var status = ""
    @Published var progress: Double?
    @Published var authSheet = false
    @Published var loginNeedsCode = false
    @Published var loginMessage = ""
    @Published var loginFailed = false
    @Published var loginEvents: [String] = []
    func loginEvent(_ event: String) {
        if event == "read.received", loginEvents.contains(event) { return }
        loginEvents.append(event); if loginEvents.count > 64 { loginEvents.removeFirst() }
    }
    func submitLoginCode(_ code: String) { guard loginNeedsCode else { return }; loginNeedsCode = false; loginMessage = t("Проверка кода…", "Verifying code…"); if runner.send(code) { loginEvent("code.sent") } else { loginEvent("input.failed"); loginMessage = t("Не удалось передать код. Отмените вход и повторите.", "Could not send code. Cancel and retry.") } }
    @Published var versions: [String] = []
    @Published var metadata = ""
    @Published var error: String?
    @Published var warning = ""
    @Published var historySource = "Offline cache"
    let downloadState = DownloadState()
    let installationState = InstallationState()
    let runner = ProcessService()
    let support: URL
    let cache: URL
    let binary: URL
    let fm = FileManager.default
    var isEN: Bool { state.settings.english }
    func t(_ ru: String, _ en: String) -> String { isEN ? en : ru }
    var history: [StoreApp] { (state.histories[state.current] ?? []).filter(\.isHistoryApp) }
    var ledger: Set<String> { state.ledger[state.current] ?? [] }
    var ipatoolHome: URL { fm.homeDirectoryForCurrentUser.appendingPathComponent(".ipatool") }

    init() {
        #if DEBUG
        let testRoot: URL? = Bundle.main.bundleIdentifier == "ru.pembrock.IPAManager.UpdateTest" ? URL(fileURLWithPath: "/tmp/ipa-manager-update-test-data") : nil
        #else
        let testRoot: URL? = nil
        #endif
        support = testRoot?.appendingPathComponent("Support") ?? fm.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("IPA Manager")
        cache = testRoot?.appendingPathComponent("Cache") ?? fm.urls(for: .cachesDirectory, in: .userDomainMask)[0].appendingPathComponent("IPA Manager")
        binary = Bundle.main.resourceURL!.appendingPathComponent("MainApp/macOS_arm64/ipatool-cpp-macOS-arm64")
        for url in [support, cache] { try? fm.createDirectory(at: url, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700]) }
        state = (try? JSONDecoder().decode(SavedState.self, from: Data(contentsOf: support.appendingPathComponent("state.json")))) ?? SavedState()
        #if DEBUG
        if CommandLine.arguments.contains("--ui05-preview") || CommandLine.arguments.contains("--ui06-preview") {
            state = SavedState(); state.settings.firstRun = false
            if !CommandLine.arguments.contains("--signed-out") {
                state.current = "preview@example.com"; state.accounts = [state.current]
                state.settings.allowOriginalRelogin = true
                state.histories[state.current] = [StoreApp(id: "100001", name: "Заметки", kind: "iOS App", purchaseDate: "12.11.2026"), StoreApp(id: "100002", name: "Музыка", kind: "iOS App", purchaseDate: "10.11.2026")]
            }
            if CommandLine.arguments.contains("--ui06-preview") {
                devices = [Device(id: "synthetic-device", name: "iPhone · GUI sample", os: "18.0", network: false)]
            }
            state.library = [IPA(path: "/tmp/ui05-preview.ipa", name: "Заметки", bundleID: "com.example.notes", version: "2.1", minimumOS: "16.0", size: 24000000)]
        }
        #endif
        popular = StoreApp.list((try? String(contentsOf: support.appendingPathComponent("AppsList.txt"), encoding: .utf8)) ?? (try? String(contentsOf: Bundle.main.url(forResource: "AppsList", withExtension: "txt")!, encoding: .utf8)) ?? "")
        warning = (try? String(contentsOf: support.appendingPathComponent("Warning.txt"), encoding: .utf8)) ?? (try? String(contentsOf: Bundle.main.url(forResource: "Warning", withExtension: "txt")!, encoding: .utf8)) ?? ""
    }
    func save() {
        #if DEBUG
        if CommandLine.arguments.contains("--ui04-synthetic") || CommandLine.arguments.contains("--ui05-preview") || CommandLine.arguments.contains("--ui06-preview") { return }
        #endif
        do { try JSONEncoder().encode(state).write(to: support.appendingPathComponent("state.json"), options: .atomic) } catch { self.error = error.localizedDescription }
    }
    func perform(_ title: String, _ action: @escaping @MainActor () async throws -> Void) {
        #if DEBUG
        if (CommandLine.arguments.contains("--ui05-preview") || CommandLine.arguments.contains("--ui06-preview")) && title != "UI-04 synthetic" && title != "UI-06 synthetic" { return }
        #endif
        guard !busy else { return }; runner.resetCancellation(); busy = true; status = title; progress = nil; log = ""
        Task {
            defer { busy = false; progress = nil; save() }
            do { try await action(); status = t("Готово", "Completed") }
            catch { if !runner.isCancelled { self.error = error.localizedDescription }; status = runner.isCancelled ? t("Отменено", "Cancelled") : t("Ошибка", "Failed") }
        }
    }
    func command(_ arguments: [String], interactive: Bool = false, executable: URL? = nil, cwd: URL? = nil, timeout: TimeInterval? = nil, downloadOutput: Bool = false, installationOutput: Bool = false) async throws -> String {
        if runner.isCancelled { throw CancellationError() }
        let authCommands = ["purchase", "download", "list-versions", "get-version-metadata"]
        if executable == nil, let first = arguments.first, authCommands.contains(first), !state.settings.allowOriginalRelogin {
            throw IPAInspector.failure(t("Оригинальный CLI может автоматически повторить вход. Разрешите это в Apple Account или выполните повторный вход с согласием.", "Original CLI may automatically reauthenticate. Enable this in Apple Account or sign in with consent."))
        }
        // A separate CLI or another build may have changed the active account.
        if (executable == nil && (authCommands.contains(arguments.first ?? "") || arguments == ["kbsync"] || arguments == ["auth", "revoke"])) || arguments.contains("-Account") {
            guard !state.current.isEmpty else { throw IPAInspector.failure(t("Выберите аккаунт", "Select an account")) }
            let info = try await runner.run(binary, ["auth", "info"], cwd: cache, timeout: 15)
            guard !runner.isCancelled, !info.timedOut, info.status == 0 else { throw IPAInspector.failure("Cannot verify active session") }
            try identify(info.output, expected: state.current)
        }
        let hideOutput = executable == nil && arguments.first == "kbsync"
        let downloading = downloadOutput || (executable == nil && arguments.first == "download")
        let installOutput = InstallationOutput()
        let installTicker = installationOutput ? Task { @MainActor in
            while !Task.isCancelled {
                self.installationState.update(installOutput.snapshot())
                do { try await Task.sleep(for: .milliseconds(200)) } catch { break }
            }
        } : nil
        defer { installTicker?.cancel() }
        let output = DownloadOutput()
        let ticker = downloading ? Task { @MainActor in
            while !Task.isCancelled {
                var snapshot = output.snapshot()
                if snapshot.detail.isEmpty, let index = arguments.firstIndex(of: "-o"), arguments.indices.contains(index + 1) {
                    let path = arguments[index + 1]
                    let bytes = await Task.detached(priority: .utility) { (try? FileManager.default.attributesOfItem(atPath: path)[.size] as? NSNumber)?.int64Value }.value
                    if let bytes { snapshot.detail = String(format: "%.1f MB", Double(bytes) / 1_000_000) }
                }
                if !Task.isCancelled { self.downloadState.update(snapshot) }
                do { try await Task.sleep(for: .milliseconds(200)) } catch { break }
            }
        } : nil
        defer { ticker?.cancel() }
        let result = try await runner.run(executable ?? binary, arguments, cwd: cwd ?? cache, interactive: interactive, outputLimit: (downloading || installationOutput) ? 16_384 : nil, timeout: timeout, onOutput: { [weak self] chunk in
            if downloading { output.consume(chunk); return }
            if installationOutput { installOutput.consume(chunk); return }
            guard !hideOutput else { return }
            Task { @MainActor in
                guard let self else { return }
                // Login output may include email and masks, never the submitted input.
                self.log += chunk
                if self.log.count > 200_000 { self.log = String(self.log.suffix(150_000)) }
                if let regex = try? NSRegularExpression(pattern: "(\\d+(?:\\.\\d+)?)%"), let match = regex.matches(in: chunk, range: NSRange(chunk.startIndex..., in: chunk)).last, let range = Range(match.range(at: 1), in: chunk), let number = Double(chunk[range]) { self.progress = number / 100 }
            }
        })
        if downloading { downloadState.update(output.snapshot(final: true)) }
        if installationOutput { installationState.update(installOutput.snapshot(final: true)); log += result.output }
        if runner.isCancelled { throw CancellationError() }
        if result.timedOut { throw IPAInspector.failure(t("Истекло время ожидания процесса", "Process timed out")) }
        guard result.status == 0 else { throw IPAInspector.failure(hideOutput ? "kbsync failed (exit \(result.status))" : "Exit \(result.status): \(String(result.output.suffix(3000)))") }
        if installationOutput && installOutput.snapshot().reportedError { throw IPAInspector.failure(String(result.output.suffix(3000))) }
        if hideOutput { log += "kbsync completed\n" }
        return result.output
    }
    private var syntheticStarted = false
    @Published var searching = false
    private var searchRunner: ProcessService?
    private var searchID = UUID()
    func cancelSearch() { searchTask?.cancel(); searchRunner?.cancel(); searching = false }
    private var searchTask: Task<Void, Never>?
    func search(_ query: String, remote: Bool) {
        cancelSearch()
        let id = UUID(); searchID = id
        let service = ProcessService(); searchRunner = service; searching = true
        searchTask = Task { @MainActor in
          defer { if self.searchID == id { self.searching = false } }
          do {
            let ids = query.components(separatedBy: CharacterSet(charactersIn: ",; \n")).filter { !$0.isEmpty }
            if !ids.isEmpty && ids.allSatisfy({ $0.allSatisfy(\.isNumber) }) {
                let known = self.popular + self.history + self.state.lists.flatMap { StoreApp.list($0.text) }
                self.results = ids.map { id in known.first { $0.id == id } ?? StoreApp(id: id, name: id) }; return
            }
            var local = (self.popular + self.history + self.state.lists.flatMap { StoreApp.list($0.text) }).filter { $0.name.localizedCaseInsensitiveContains(query) || $0.id.contains(query) }
            if remote {
                let result = try await service.run(self.binary, ["search", query, "--limit", "50", "--format", "json"], cwd: self.cache, timeout: 30)
                guard !Task.isCancelled else { return }
                guard result.status == 0 else { throw IPAInspector.failure(self.t("Поиск не выполнен", "Search failed")) }
                let output = result.output
                guard let apps = StoreApp.parse(output) else { throw IPAInspector.failure("Invalid search response") }; local += apps
            }
            var seen = Set<String>(); self.results = local.filter { seen.insert($0.id).inserted }
          } catch { if !Task.isCancelled { self.error = error.localizedDescription } }
        }
    }
    func refreshHistory(full: Bool) {
        guard !state.current.isEmpty else { error = t("Выберите аккаунт", "Select an account"); return }
        perform(t("Загрузка истории", "Loading purchase history")) {
            let account = self.state.current; let cached = self.history
            let runtime = Bundle.main.resourceURL!.appendingPathComponent("pwsh/pwsh")
            guard self.fm.isExecutableFile(atPath: runtime.path) else { throw IPAInspector.failure("Bundled PowerShell runtime is missing") }
            let bridge = Bundle.main.resourceURL!.appendingPathComponent("HistoryBridge.ps1")
            var args = ["-NoLogo", "-NoProfile", "-NonInteractive", "-File", bridge.path, "-Account", account, "-Support", self.support.path, "-Binary", self.binary.path]
            if full { args.append("-Full") }
            do {
                let output = try await self.command(args, executable: runtime)
                guard let line = output.components(separatedBy: .newlines).last(where: { $0.hasPrefix("IPA_MANAGER_RESULT=") }), let bytes = String(line.dropFirst("IPA_MANAGER_RESULT=".count)).data(using: .utf8), let envelope = try JSONSerialization.jsonObject(with: bytes) as? [String: Any], envelope["Success"] as? Bool == true else { throw IPAInspector.failure("History request failed; old cache retained") }
                let rows = envelope["Apps"] as? [[String: Any]] ?? []
                let apps = rows.compactMap { row -> StoreApp? in
                    guard let id = row["ID"] else { return nil }
                    return StoreApp(id: "\(id)", name: row["Name"] as? String ?? "\(id)", kind: row["Kind"] as? String ?? "", purchaseDate: row["PurchaseDate"] as? String ?? "")
                }
                var merged = Dictionary(cached.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
                for app in apps { merged[app.id] = app }
                self.state.histories[account] = merged.values.filter(\.isHistoryApp).sorted { $0.purchaseSortKey > $1.purchaseSortKey }
                if envelope["Fresh"] as? Bool == true {
                    self.state.refreshed[account] = Date(); self.historySource = self.t("Обновлено", "Refreshed")
                } else {
                    self.historySource = self.t("Ошибка обновления — показан старый кэш", "Refresh failed — showing old cache")
                    throw IPAInspector.failure(self.historySource)
                }
            } catch { self.historySource = self.t("Ошибка обновления — показан старый кэш", "Refresh failed — showing old cache"); throw error }
        }
    }
    func download(_ apps: [StoreApp], version: String? = nil) {
        guard !apps.isEmpty, !busy else { return }
        installationState.visible = false
        let acquire = state.settings.allowPurchase
        perform(t("Скачивание IPA", "Downloading IPA")) {
            self.downloadState.begin(apps[0].name)
            var succeeded = false
            defer {
                self.downloadState.finish(self.runner.isCancelled ? .cancelled : succeeded ? .completed : .failed)
            }
            let folder = URL(fileURLWithPath: self.state.settings.downloadPath)
            try self.fm.createDirectory(at: folder, withIntermediateDirectories: true)
            var failures: [String] = []
            for (index, app) in apps.enumerated() {
                try Task.checkCancellation(); if self.runner.isCancelled { throw CancellationError() }; self.downloadState.begin(app.name); self.status = "\(index + 1)/\(apps.count) \(app.name)"
                let target = folder.appendingPathComponent("\(app.id)-\(version ?? "latest")-\(UUID().uuidString.prefix(8)).ipa")
                var args = ["download", "-i", app.id, "-o", target.path]
                if let version { args += ["--external-version-id", version] }
                else if acquire { args += ["--purchase"] }
                do {
                    _ = try await self.command(args)
                    guard !self.runner.isCancelled else { throw CancellationError() }
                    self.downloadState.phase = .importing
                    let ipa = try await IPAInspector.inspect(target)
                    guard !self.runner.isCancelled else { throw CancellationError() }
                    self.state.library.append(ipa)
                    if acquire && version == nil { self.state.ledger[self.state.current, default: []].insert(app.id) }
                    self.save()
                    do { try self.snapshotSession() } catch { self.error = error.localizedDescription }
                } catch {
                    if self.fm.fileExists(atPath: target.path) { try? self.fm.moveItem(at: target, to: target.appendingPathExtension("partial")) }
                    if self.runner.isCancelled { throw CancellationError() }
                    self.downloadState.phase = .failed
                    failures.append("\(app.name): \(error.localizedDescription)")
                }
            }
            if !failures.isEmpty { self.downloadState.phase = .failed; throw IPAInspector.failure(self.t("Не удалось скачать: ", "Download failed: ") + apps.filter { app in failures.contains { $0.hasPrefix(app.name + ":") } }.map(\.name).joined(separator: ", ") + self.t(". Повторите загрузку из списка приложений.", ". Retry from the app list.")) }
            succeeded = true
        }
    }
    func purchase(_ apps: [StoreApp]) {
        perform(t("Получение бесплатных лицензий", "Acquiring free licenses")) {
            var failures: [String] = []
            for app in apps {
                do { _ = try await self.command(["purchase", "-i", app.id]); self.state.ledger[self.state.current, default: []].insert(app.id); self.save() }
                catch { if self.runner.isCancelled { throw CancellationError() }; failures.append("\(app.name): \(error.localizedDescription)") }
            }
            try self.snapshotSession()
            if !failures.isEmpty { throw IPAInspector.failure(failures.joined(separator: "\n")) }
        }
    }
    func listVersions(_ app: StoreApp) {
        versions = []; metadata = ""
        perform(t("Список версий", "Listing versions")) {
            var args = ["list-versions", "-i", app.id]
            if self.state.settings.allowPurchase { args.append("--purchase") }
            let output = try await self.command(args)
            let re = try NSRegularExpression(pattern: "externalVersionIdentifiers[\"= :]+(\\[[^\\]]*\\])")
            if let match = re.firstMatch(in: output, range: NSRange(output.startIndex..., in: output)), let range = Range(match.range(at: 1), in: output), let data = String(output[range]).data(using: .utf8), let values = try JSONSerialization.jsonObject(with: data) as? [Any] {
                var seen = Set<String>(); self.versions = values.map { "\($0)" }.filter { !$0.isEmpty && $0.allSatisfy(\.isNumber) && seen.insert($0).inserted }
            }
            if self.versions.isEmpty { throw IPAInspector.failure("No version IDs in response") }
        }
    }
    func versionMetadata(_ app: StoreApp, version: String) {
        perform(t("Метаданные версии", "Loading version metadata")) {
            let output = try await self.command(["get-version-metadata", "-i", app.id, "--external-version-id", version])
            let fields = ["displayVersion", "releaseDate", "minimumOSVersion"].compactMap { key in
                AccountSession.field(key, in: output).map { key + ": " + $0 }
            }
            self.metadata = (fields + [output]).joined(separator: "\n")
        }
    }
    func authInfo() {
        perform(t("Проверка сессии", "Checking session")) {
            let output = try await self.command(["auth", "info"])
            try self.identify(output, expected: self.state.current)
            try self.snapshotSession()
            self.status = output
        }
    }
    private func identify(_ output: String, expected: String) throws {
        guard let account = AccountSession.field("email", in: output),
              expected.isEmpty || expected.caseInsensitiveCompare(account) == .orderedSame else {
            throw IPAInspector.failure(t("Сессия не соответствует аккаунту", "Session account mismatch"))
        }
        if let region = AccountSession.field("storefront", in: output) {
            try Data(region.utf8).write(to: ipatoolHome.appendingPathComponent("storefront"), options: .atomic)
        }
        state.current = expected.isEmpty ? account : expected
        if !state.accounts.contains(state.current) { state.accounts.append(state.current) }
    }
    private func backupActive() async throws -> AccountSession.Files {
        let files = try AccountSession.read(ipatoolHome)
        guard files["account"] != nil else { return files }
        let info = try await command(["auth", "info"], timeout: 15)
        try identify(info, expected: state.current)
        try snapshotSession()
        return try AccountSession.read(ipatoolHome)
    }
    func login(email: String, password: String) {
        guard !busy else { return }
        loginNeedsCode = false; loginFailed = false; loginEvents = []
        loginMessage = t("Выполняется вход…", "Signing in…")
        authSheet = true
        perform(t("Вход в Apple Account", "Signing in")) {
            let backup: AccountSession.Files
            do { backup = try await self.backupActive() }
            catch {
                self.loginFailed = true
                self.loginMessage = error.localizedDescription
                throw error
            }
            let previous = self.state
            do {
                try AccountSession.replace([:], at: self.ipatoolHome)
                let prompts = LoginPrompts()
                let process = self.runner
                self.loginMessage = self.t("Ожидание запроса Apple ID от ipatool…", "Waiting for ipatool Apple ID prompt…")
                let result = try await process.run(self.binary, ["auth", "login"], cwd: self.cache, interactive: true, retainOutput: false, timeout: 120, onEvent: { event in
                    Task { @MainActor in self.loginEvent(event) }
                }) { chunk in
                    for event in prompts.consume(chunk) {
                        switch event {
                        case .email:
                            let sent = process.send(email)
                            Task { @MainActor in
                                self.loginEvent("email.prompt"); self.loginEvent(sent ? "email.sent" : "input.failed")
                                self.loginMessage = sent ? self.t("Apple ID записан в PTY. Ожидание запроса пароля…", "Apple ID written to PTY. Waiting for password prompt…") : self.t("Не удалось записать Apple ID в PTY. Отмените вход и повторите.", "Could not write Apple ID to PTY. Cancel and retry.")
                            }
                        case .password:
                            let sent = process.send(password)
                            Task { @MainActor in
                                self.loginEvent("password.prompt"); self.loginEvent(sent ? "password.sent" : "input.failed")
                                self.loginMessage = sent ? self.t("Пароль записан в PTY. Ожидание ответа ipatool…", "Password written to PTY. Waiting for ipatool response…") : self.t("Не удалось записать пароль в PTY. Отмените вход и повторите.", "Could not write password to PTY. Cancel and retry.")
                            }
                        case .code:
                            Task { @MainActor in
                                self.loginEvent("code.prompt"); self.loginNeedsCode = true
                                self.loginMessage = self.t("Введите код двухфакторной аутентификации", "Enter your two-factor authentication code")
                            }
                        }
                    }
                }
                if result.timedOut {
                    throw IPAInspector.failure(self.t("Время ожидания входа истекло (120 с). Последний этап: ", "Sign-in timed out (120 s). Last stage: ") + self.loginMessage)
                }
                guard !self.runner.isCancelled else { throw CancellationError() }
                if prompts.status204 { self.loginEvent("login.status204") }
                guard result.status == 0 && !prompts.status204 else {
                    let message = prompts.status204
                        ? self.t("ipatool сообщил status=204. Причина неизвестна. Попробуйте повторить вход позже. Это не код завершения процесса.", "ipatool reported status=204. The cause is unknown. Try signing in again later. This is not the process exit code.")
                        : self.t("Вход не выполнен. Проверьте Apple ID, пароль и код 2FA и попробуйте снова.", "Sign-in failed. Check your Apple ID, password and 2FA code, then try again.")
                    throw IPAInspector.failure(message)
                }
                self.loginEvent("account.info.started")
                self.loginMessage = self.t("Проверка сохранённой сессии…", "Checking saved session…")
                let info = try await process.run(self.binary, ["auth", "info"], cwd: self.cache, timeout: 15)
                guard info.status == 0 && !info.timedOut else { throw IPAInspector.failure(self.t("Не удалось проверить сохранённую сессию", "Could not verify saved session")) }
                try self.identify(info.output, expected: ""); self.loginEvent("account.info.completed")
                try Data().write(to: self.ipatoolHome.appendingPathComponent("login"), options: .atomic)
                try self.snapshotSession()
            } catch {
                self.state = previous
                try AccountSession.replace(backup, at: self.ipatoolHome)
                self.loginNeedsCode = false; self.loginFailed = true
                self.loginMessage = self.runner.isCancelled ? self.t("Вход отменён", "Sign-in cancelled") : error.localizedDescription
                throw error
            }
            self.loginNeedsCode = false
            self.results = []
            self.loginMessage = self.t("Вход выполнен: ", "Signed in: ") + self.state.current
        }
    }
    func snapshotSession() throws {
        guard !state.current.isEmpty else { return }
        let files = try AccountSession.read(ipatoolHome)
        guard files["account"] != nil else { return }
        try fm.setAttributes([.posixPermissions: 0o700], ofItemAtPath: ipatoolHome.path)
        for name in files.keys {
            try fm.setAttributes([.posixPermissions: 0o600], ofItemAtPath: ipatoolHome.appendingPathComponent(name).path)
        }
        try Vault.set(state.current, data: JSONEncoder().encode(files))
    }
    func restore(_ account: String) {
        guard !busy, !account.isEmpty else { return }
        perform(t("Смена аккаунта", "Switching account")) {
            let backup = try await self.backupActive()
            let previous = self.state
            guard let bytes = Vault.get(account) else { throw IPAInspector.failure("Keychain session unavailable") }
            let files = try JSONDecoder().decode(AccountSession.Files.self, from: bytes)
            guard files["account"] != nil else { throw IPAInspector.failure("Incomplete session") }
            do {
                try AccountSession.replace(files, at: self.ipatoolHome)
                let info = try await self.command(["auth", "info"], timeout: 15)
                try self.identify(info, expected: account)
                try self.snapshotSession()
                self.historySource = "Offline cache"
                self.results = []
            } catch {
                self.state = previous
                try AccountSession.replace(backup, at: self.ipatoolHome)
                throw error
            }
        }
    }
    func importLegacySession(_ folder: URL, account: String) {
        do {
            guard !account.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { throw IPAInspector.failure("Account name is required") }
            let files = try AccountSession.read(folder)
            guard files["account"] != nil else { throw IPAInspector.failure("Selected folder has no original account file") }
            try Vault.set(account, data: JSONEncoder().encode(files))
            if !state.accounts.contains(account) { state.accounts.append(account) }; save()
        } catch { self.error = error.localizedDescription }
    }
    func logoutSaved(_ account: String) {
        guard !account.isEmpty, account != state.current, !busy else { return }
        Vault.delete(account); state.accounts.removeAll { $0 == account }; save()
    }
    func logout(all: Bool) {
        perform(t("Выход", "Signing out")) {
            _ = try await self.command(["auth", "revoke"])
            let accounts = all ? self.state.accounts : [self.state.current]
            for account in accounts { Vault.delete(account); self.state.accounts.removeAll { $0 == account } }
            self.state.current = ""
        }
    }
    func refreshDevices(network requestedNetwork: Bool? = nil) {
        #if DEBUG
        if CommandLine.arguments.contains("--ui05-preview") || CommandLine.arguments.contains("--ui06-preview") { devices = []; return }
        #endif
        perform(t("Поиск устройств", "Discovering devices")) {
            let id = try DeviceTools.required("idevice_id"), info = try DeviceTools.required("ideviceinfo")
            let network = requestedNetwork ?? self.state.settings.wifi
            let output = try await self.command([network ? "-n" : "-l"], executable: id)
            var found: [Device] = []
            for udid in output.components(separatedBy: .newlines).filter({ $0.range(of: "^[0-9A-Fa-f-]{20,}$", options: .regularExpression) != nil }) {
                let prefix = (network ? ["-n"] : []) + ["-u", udid]
                let name = try await self.command(prefix + ["-k", "DeviceName"], executable: info)
                let os = try await self.command(prefix + ["-k", "ProductVersion"], executable: info)
                found.append(Device(id: udid, name: name.trimmingCharacters(in: .whitespacesAndNewlines), os: os.trimmingCharacters(in: .whitespacesAndNewlines), network: network))
            }
            self.devices = found
        }
    }
    func install(_ ipas: [IPA], devices: [Device], upgrade: Bool) {
        guard !busy, let firstIPA = ipas.first, let firstDevice = devices.first else { return }
        installationState.begin(app: firstIPA.name, device: firstDevice.name)
        perform(t("Установка IPA", "Installing IPA")) {
          do {
            let installer = try DeviceTools.required("ideviceinstaller")
            let help = try await self.command(["--help"], executable: installer)
            var failures: [String] = []
            for ipa in ipas { for device in devices {
                self.installationState.begin(app: ipa.name, device: device.name)
                do {
                    guard ipa.minimumOS == "?" || device.os.compare(ipa.minimumOS, options: .numeric) != .orderedAscending else { throw IPAInspector.failure("\(ipa.name): iOS \(ipa.minimumOS)+ required; device has \(device.os)") }
                    var args = (device.network ? ["-n"] : []) + ["-u", device.id]
                    if help.contains("--install") { args += [upgrade ? "--upgrade" : "--install", ipa.path] }
                    else if help.contains("install") { args += [upgrade ? "upgrade" : "install", ipa.path] }
                    else { throw IPAInspector.failure("Unknown ideviceinstaller syntax") }
                    _ = try await self.command(args, executable: installer, installationOutput: true)
                } catch { if self.runner.isCancelled { throw CancellationError() }; failures.append("\(device.name) / \(ipa.name): \(error.localizedDescription)") }
            } }
            if !failures.isEmpty { throw IPAInspector.failure(failures.joined(separator: "\n")) }
            self.installationState.finish(.completed)
          } catch {
            self.installationState.finish(self.runner.isCancelled ? .cancelled : .failed, error: error.localizedDescription)
            throw error
          }
        }
    }
    func importIPAs(_ urls: [URL]) {
        perform(t("Импорт IPA", "Importing IPA")) {
            let folder = URL(fileURLWithPath: self.state.settings.downloadPath)
            try self.fm.createDirectory(at: folder, withIntermediateDirectories: true)
            for url in urls {
                _ = try await IPAInspector.inspect(url)
                let target = folder.appendingPathComponent("\(UUID().uuidString.prefix(8))-\(url.lastPathComponent)")
                try self.fm.copyItem(at: url, to: target)
                self.state.library.append(try await IPAInspector.inspect(target))
            }
        }
    }
    func deleteIPAs(_ ipas: [IPA]) {
        do { for ipa in ipas { try fm.trashItem(at: URL(fileURLWithPath: ipa.path), resultingItemURL: nil); state.library.removeAll { $0.id == ipa.id } }; save() } catch { self.error = error.localizedDescription }
    }
    func exportIPAs(_ ipas: [IPA]) {
        let panel = NSOpenPanel(); panel.canChooseDirectories = true; panel.canChooseFiles = false; panel.prompt = t("Экспортировать", "Export")
        if panel.runModal() == .OK, let folder = panel.url {
            do { for ipa in ipas { try fm.copyItem(at: URL(fileURLWithPath: ipa.path), to: folder.appendingPathComponent(URL(fileURLWithPath: ipa.path).lastPathComponent)) } } catch { self.error = error.localizedDescription }
        }
    }
    func importLegacy(_ folder: URL) {
        perform(t("Импорт старых данных", "Importing legacy data")) {
            let files = folder.appendingPathComponent("Files")
            let base = self.fm.fileExists(atPath: files.path) ? files : folder
            for url in try self.fm.contentsOfDirectory(at: base, includingPropertiesForKeys: nil) where url.pathExtension == "txt" {
                let text = try String(contentsOf: url, encoding: .utf8)
                if url.lastPathComponent.hasPrefix("AppsListAccount_") {
                    let account = String(url.deletingPathExtension().lastPathComponent.dropFirst("AppsListAccount_".count))
                    self.state.histories[account] = StoreApp.legacyHistory(text)
                } else if url.lastPathComponent.contains("Custom") { self.state.lists.append(AppList(name: url.deletingPathExtension().lastPathComponent, text: text)) }
            }
            if let data = try? Data(contentsOf: base.appendingPathComponent("PurchasedAppsList.json")), let json = try? JSONSerialization.jsonObject(with: data) as? [String: [[String: Any]]] {
                for (account, rows) in json { for row in rows { if let id = row["AppID"] { self.state.ledger[account, default: []].insert("\(id)") } } }
            }
            let appsFolder = folder.appendingPathComponent("Apps")
            if let urls = try? self.fm.contentsOfDirectory(at: appsFolder, includingPropertiesForKeys: nil) {
                let destination = URL(fileURLWithPath: self.state.settings.downloadPath); try self.fm.createDirectory(at: destination, withIntermediateDirectories: true)
                for url in urls where url.pathExtension.lowercased() == "ipa" {
                    _ = try await IPAInspector.inspect(url)
                    let target = destination.appendingPathComponent("\(UUID().uuidString.prefix(8))-\(url.lastPathComponent)")
                    try self.fm.copyItem(at: url, to: target); self.state.library.append(try await IPAInspector.inspect(target))
                }
            }
        }
    }
    func updateLists() {
        perform(t("Обновление списков", "Updating lists")) {
            for name in ["AppsList.txt", "Warning.txt"] {
                let url = URL(string: "https://raw.githubusercontent.com/kda2495/IPA_Downloader/3c31038ebb54ed761f00a934df1ea70fe852d0ba/Files/\(name)")!
                let (data, response) = try await URLSession.shared.data(from: url)
                guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw IPAInspector.failure("HTTP error; local list retained") }
                try data.write(to: self.support.appendingPathComponent(name), options: .atomic)
                if name == "AppsList.txt" { self.popular = StoreApp.list(String(decoding: data, as: UTF8.self)) } else { self.warning = String(decoding: data, as: UTF8.self) }
            }
        }
    }
    func checkUpdate() {
        perform(t("Проверка обновлений", "Checking updates")) {
            let (data, response) = try await URLSession.shared.data(from: URL(string: "https://api.github.com/repos/kda2495/IPA_Downloader/releases/latest")!)
            guard (response as? HTTPURLResponse)?.statusCode == 200, let json = try JSONSerialization.jsonObject(with: data) as? [String: Any] else { throw IPAInspector.failure("Update check failed") }
            self.log = "Upstream: \(json["tag_name"] ?? "?")\nPinned: 4.6.5\n\(json["html_url"] ?? "")\n" + self.t("Автоматическая замена binaries отключена.", "Binaries are not replaced automatically.")
        }
    }
}

#if DEBUG
extension AppModel {
    func syntheticInstallation() {
        guard CommandLine.arguments.contains("--ui06-preview"), !busy, !syntheticStarted else { return }
        syntheticStarted = true
        installationState.begin(app: "Заметки · Synthetic", device: "iPhone · GUI sample")
        perform("UI-06 synthetic") {
            do {
                _ = try await self.command(["-c", "printf \"Copying 'sample' to device...\\n\"; sleep 3; i=0; while [ $i -le 100 ]; do printf 'Install: InstallingApplication (%d%%)\\r' $i; i=$((i+1)); sleep 1; done"], executable: URL(fileURLWithPath: "/bin/sh"), installationOutput: true)
                self.installationState.finish(.completed)
            } catch { self.installationState.finish(self.runner.isCancelled ? .cancelled : .failed, error: error.localizedDescription) }
        }
    }
    func syntheticDownload() {
        guard CommandLine.arguments.contains("--ui04-synthetic"), !busy, !syntheticStarted else { return }
        syntheticStarted = true
        state.settings.firstRun = false
        perform("UI-04 synthetic") {
            self.downloadState.begin("UI-04 · Synthetic IPA")
            defer { self.downloadState.finish(self.runner.isCancelled ? .cancelled : .completed) }
            _ = try await self.command(["-c", "i=0; while [ $i -lt 6000 ]; do printf 'PROGRESS:%d\\r%d%% (428 MB/843 MB, 5.2 MB/s)\\r' $((i%100)) $((i%100)); i=$((i+1)); sleep 0.02; done"], executable: URL(fileURLWithPath: "/bin/sh"), downloadOutput: true)
        }
    }
}
#endif
