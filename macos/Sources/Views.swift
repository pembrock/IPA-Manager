import SwiftUI
import UniformTypeIdentifiers
import AppKit

enum Page: Int, CaseIterable, Identifiable {
    case home, search, history, popular, lists, downloads, library, devices, account, settings
    var id: Int { rawValue }
    var ru: String { ["Главная", "Поиск приложений", "Мои приложения", "Популярные", "Мои списки", "Загрузки", "Библиотека IPA", "Устройства", "Apple Account", "Настройки"][rawValue] }
    var en: String { ["Home", "Search apps", "My apps", "Popular", "My lists", "Downloads", "IPA library", "Devices", "Apple Account", "Settings"][rawValue] }
    var icon: String { ["house", "magnifyingglass", "clock", "star", "list.bullet", "arrow.down.circle", "archivebox", "iphone", "person.crop.circle", "gear"][rawValue] }
}
struct ContentView: View {
    @EnvironmentObject var model: AppModel
    @State private var page: Page? = .history
    @AppStorage("appearance") private var appearance = "system"
    private var current: Page { page ?? .history }
    var body: some View {
        GeometryReader { geometry in
        NavigationSplitView {
            VStack(spacing: 0) {
                HStack(spacing: 10) {
                    Image(systemName: "square.stack.3d.up.fill").font(.system(size: 18, weight: .medium)).foregroundStyle(.white)
                        .frame(width: 34, height: 34).background(ShellStyle.accent, in: RoundedRectangle(cornerRadius: 9))
                    VStack(alignment: .leading, spacing: 2) {
                        Text("IPA Manager").font(.system(size: 14, weight: .semibold))
                        Text("macOS").font(.caption2).foregroundStyle(.secondary)
                    }
                    Spacer()
                }.padding(.horizontal, 18).padding(.top, 20).padding(.bottom, 18)
                List(selection: $page) {
                    ForEach([Page.history, .library]) { item in
                        SidebarLabel(page: item, english: model.isEN).tag(item)
                    }
                }.listStyle(.sidebar).frame(minHeight: 0, maxHeight: .infinity)
                VStack(spacing: 4) {
                    Divider().padding(.bottom, 8)
                    sidebarUtility(.settings).keyboardShortcut(",", modifiers: .command)
                    HStack(spacing: 7) {
                        Image(systemName: model.state.current.isEmpty ? "person.crop.circle.badge.questionmark" : "person.crop.circle.badge.checkmark")
                            .foregroundStyle(model.state.current.isEmpty ? Color.secondary : ShellStyle.accent)
                        Text(model.state.current.isEmpty ? model.t("Нет сохранённой сессии", "No saved session") : model.t("Сессия сохранена", "Session saved"))
                            .font(.caption).foregroundStyle(.secondary)
                        Spacer(minLength: 0)
                    }.padding(.horizontal, 10).padding(.top, 10).padding(.bottom, 6).accessibilityElement(children: .combine)
                }.padding(.horizontal, 12).padding(.bottom, 12)
            }.frame(minHeight: 0, maxHeight: .infinity, alignment: .top).clipped().navigationSplitViewColumnWidth(min: 210, ideal: 230, max: 280)
        } detail: {
            VStack(spacing: 0) {
                contentHeader
                Divider()
                Group {
                    switch current {
                    case .home: DashboardView { page = $0 }
                    case .search: CatalogView(source: .search).padding(20)
                    case .history:
                        if model.state.current.isEmpty {
                            if model.busy && model.authSheet {
                                EmptyStateView(symbol: "person.crop.circle", title: model.t("Выполняется вход", "Signing in"), message: model.t("Завершите вход в открытой форме Apple Account.", "Complete sign-in in the Apple Account form."), isLoading: true)
                            } else {
                                EmptyStateView(symbol: "person.crop.circle", title: model.t("Войдите в Apple Account", "Sign in to Apple Account"), message: model.t("Чтобы увидеть историю своих приложений,\nвойдите в Apple Account.", "Sign in to Apple Account\nto see your app history."), primaryAction: .init(title: model.t("Войти в аккаунт", "Sign in"), disabled: model.busy) { model.authSheet = true })
                            }
                        } else { CatalogView(source: .history).padding(20) }
                    case .popular: CatalogView(source: .popular).padding(20)
                    case .lists: ListsView().padding(20)
                    case .downloads: DownloadsView().padding(20)
                    case .library: LibraryView().padding(20)
                    case .devices: DevicesView().padding(20)
                    case .account: AccountView().padding(20)
                    case .settings: SettingsView().padding(20)
                    }
                }.frame(maxWidth: .infinity, minHeight: 0, maxHeight: .infinity, alignment: .topLeading)
                OperationPanel(installation: model.installationState, download: model.downloadState, english: model.isEN, busy: model.busy) { model.runner.cancel() }

            }.frame(minHeight: 0, maxHeight: .infinity).clipped().background(ShellStyle.canvas).navigationTitle("")
        }
        .navigationSplitViewStyle(.balanced).tint(ShellStyle.accent)
        .frame(width: geometry.size.width, height: geometry.size.height)
        }
        .frame(minWidth: 1000, minHeight: 640)
        .modifier(ApplicationAppearance(choice: AppAppearance.restored(appearance)))
        .sheet(isPresented: $model.authSheet) { LoginView() }
        .sheet(isPresented: $model.state.settings.firstRun) { setup }
        .alert(model.t("Сообщение", "Message"), isPresented: Binding(get: { model.error != nil }, set: { if !$0 { model.error = nil } })) { Button("OK") { model.error = nil } } message: { Text(model.error ?? "") }
        .onAppear {
            #if DEBUG
            if CommandLine.arguments.contains("--ui05-preview") {
                if CommandLine.arguments.contains("--ui062-empty-history") { model.state.histories[model.state.current] = [] }
                if CommandLine.arguments.contains("--ui062-unloaded-history") { model.state.histories.removeValue(forKey: model.state.current) }
                if CommandLine.arguments.contains("--ui062-empty-library") { model.state.library = [] }
                if CommandLine.arguments.contains("--ui062-history-error") { model.historySource = "Refresh failed — showing old cache" }
                if CommandLine.arguments.contains("--ui062-loading") { model.busy = true; model.status = model.t("Загрузка истории", "Loading purchase history") }
            }
            model.syntheticDownload()
            model.syntheticInstallation()
            #endif
        }
        .onChange(of: model.state.settings) { _, _ in model.save() }
    }
    func sidebarUtility(_ item: Page) -> some View {
        Button { page = item } label: {
            SidebarLabel(page: item, english: model.isEN).padding(.horizontal, 8)
                .foregroundStyle(current == item ? ShellStyle.accent : Color.primary)
                .background(current == item ? ShellStyle.accent.opacity(0.1) : .clear, in: RoundedRectangle(cornerRadius: 7))
        }.buttonStyle(.plain).accessibilityAddTraits(current == item ? .isSelected : [])
    }
    var contentHeader: some View {
        HStack(alignment: .center, spacing: 20) {
            VStack(alignment: .leading, spacing: 5) {
                Text(current == .home ? "IPA Manager" : model.isEN ? current.en : current.ru)
                    .font(.system(size: 24, weight: .semibold)).accessibilityAddTraits(.isHeader)
                Text(description).font(.system(size: 12)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 8)
            if current == .home {
                Button { page = .search } label: { Label(model.t("Найти приложение", "Find an app"), systemImage: "magnifyingglass") }
                    .buttonStyle(.borderedProminent).keyboardShortcut("f", modifiers: [.command, .shift])
            }

        }.padding(.horizontal, ShellStyle.inset).padding(.vertical, 20)
    }
    var description: String {
        let ru = ["Ваши приложения, файлы и устройства — в одном месте.", "Поиск по названию или App ID.", "История приложений вашего аккаунта.", "Приложения из списка IPA Downloader.", "Ваши подборки приложений.", "Ход текущей операции и файлы загрузок.", "Локальные IPA: импорт, экспорт и установка.", "Подключения iPhone и iPad.", "Вход и управление сохранёнными сессиями.", "Аккаунт, оформление и информация о приложении."]
        let en = ["Your apps, files and devices. All in one place.", "Find apps by name or App ID.", "Your account’s app history.", "Apps from the IPA Downloader list.", "Your personal app collections.", "Current operation progress and downloaded files.", "Local IPAs: import, export and install.", "Your iPhone and iPad connections.", "Sign in and manage saved sessions.", "Account, appearance and app information."]
        return (model.isEN ? en : ru)[current.rawValue]
    }
    var setup: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text(model.t("Первый запуск", "Welcome")).font(.title)
            Toggle("English", isOn: $model.state.settings.english)
            Toggle(model.t("Режим Installer — Apple Account не нужен", "Installer mode — no Apple Account required"), isOn: $model.state.settings.installer)
            Text(model.t("Все необходимые инструменты включены. Подключите разблокированный iPhone по USB и подтвердите доверие Mac.", "All required tools are included. Connect an unlocked iPhone via USB and trust this Mac."))
            Button(model.t("Начать", "Get started")) { model.state.settings.firstRun = false; model.save() }.buttonStyle(.borderedProminent)
        }.padding(30).frame(width: 520)
    }
}


struct VersionView: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) var dismiss
    var app: StoreApp
    @State private var version: String?
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(app.name).font(.title2)
            Text("externalVersionId ≠ displayVersion").foregroundStyle(.secondary)
            HStack {
                List(model.versions, id: \.self, selection: $version) { Text($0) }.frame(width: 230)
                ScrollView { Text(model.metadata.isEmpty ? model.t("Выберите ID и запросите метаданные: displayVersion, releaseDate и minimumOSVersion.", "Choose an ID, then load its displayVersion, releaseDate and minimumOSVersion.") : model.metadata).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading) }
            }
            HStack {
                Button(model.t("Метаданные", "Metadata")) { if let version { model.versionMetadata(app, version: version) } }.disabled(version == nil || model.busy)
                Button(model.t("Скачать эту версию", "Download this version")) { if let version { model.download([app], version: version); dismiss() } }.disabled(version == nil || model.busy)
                Spacer(); Button(model.t("Закрыть", "Close")) { dismiss() }
            }
        }.padding().frame(width: 750, height: 500)
    }
}
struct ListsView: View {
    @EnvironmentObject var model: AppModel
    @State private var selected: UUID?
    @State private var editing = false
    @State private var importing = false
    @State private var deleting = false
    var body: some View {
        VStack {
            HStack {
                Picker(model.t("Список", "List"), selection: $selected) { Text("—").tag(UUID?.none); ForEach(model.state.lists) { Text($0.name).tag(Optional($0.id)) } }
                Button("+") { let list = AppList(name: model.t("Новый список", "New list"), text: ""); model.state.lists.append(list); selected = list.id; editing = true; model.save() }
                Button(model.t("Редактировать", "Edit")) { editing = true }.disabled(selected == nil)
                Button(model.t("Удалить…", "Delete…"), role: .destructive) { deleting = true }.disabled(selected == nil)
                Button(model.t("Импорт .txt", "Import .txt")) { importing = true }
                Button(model.t("Экспорт", "Export")) {
                    guard let list = model.state.lists.first(where: { $0.id == selected }) else { return }
                    let panel = NSSavePanel(); panel.nameFieldStringValue = list.name + ".txt"
                    if panel.runModal() == .OK, let url = panel.url { do { try list.text.write(to: url, atomically: true, encoding: .utf8) } catch { model.error = error.localizedDescription } }
                }.disabled(selected == nil)
            }
            if let list = model.state.lists.first(where: { $0.id == selected }) { CatalogView(source: .custom, custom: StoreApp.list(list.text)) } else { ContentUnavailableView(model.t("Создайте или импортируйте список", "Create or import a list"), systemImage: "list.bullet") }
        }
        .confirmationDialog(model.t("Удалить список?", "Delete list?"), isPresented: $deleting) { Button(model.t("Удалить", "Delete"), role: .destructive) { model.state.lists.removeAll { $0.id == selected }; selected = nil; model.save() } }
        .sheet(isPresented: $editing) {
            if let index = model.state.lists.firstIndex(where: { $0.id == selected }) {
                VStack { TextField(model.t("Имя списка", "List name"), text: $model.state.lists[index].name); Text("Name: App ID"); TextEditor(text: $model.state.lists[index].text).font(.system(.body, design: .monospaced)); Button(model.t("Сохранить", "Save")) { model.save(); editing = false } }.padding().frame(width: 650, height: 450)
            }
        }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.plainText]) { result in
            do { let url = try result.get(); let text = try String(contentsOf: url, encoding: .utf8); model.state.lists.append(AppList(name: url.deletingPathExtension().lastPathComponent, text: text)); model.save() } catch { model.error = error.localizedDescription }
        }
    }
}
struct DownloadsView: View {
    @EnvironmentObject var model: AppModel
    var body: some View {
        VStack(alignment: .leading) {
            Text(model.status).font(.headline)
            if model.busy { if let progress = model.progress { ProgressView(value: progress) } else { ProgressView() }; Button(model.t("Отменить операцию", "Cancel operation")) { model.runner.cancel() } }
            ScrollView { Text(model.downloadState.visible ? model.t("Состояние загрузки показано в нижней панели.", "Download status is shown below.") : model.log).font(.system(.caption, design: .monospaced)).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading) }
            Button(model.t("Открыть папку загрузок", "Open downloads folder")) { NSWorkspace.shared.open(URL(fileURLWithPath: model.state.settings.downloadPath)) }
        }
    }
}
struct LibraryView: View {
    @EnvironmentObject var model: AppModel
    @State private var selected = Set<String>()
    @State private var sort = [KeyPathComparator(\IPA.name)]
    @State private var query = ""
    @State private var importing = false
    @State private var deleting = false
    @State private var deviceID = ""
    @State private var allDevices = false
    @State private var upgrade = false
    @State private var confirmingInstall = false
    var rows: [IPA] { model.state.library.filter { query.isEmpty || $0.name.localizedCaseInsensitiveContains(query) || $0.bundleID.localizedCaseInsensitiveContains(query) }.sorted(using: sort) }
    var selection: [IPA] { rows.filter { selected.contains($0.id) } }
    var body: some View {
        VStack {
            ShellCard {
                VStack(alignment: .leading, spacing: 10) {
                    if let device = model.devices.first(where: { $0.id == deviceID }) {
                        Label("\(device.name) · iOS \(device.os) · \(device.network ? "Wi-Fi" : "USB")", systemImage: "iphone")
                        StatusPill(title: model.t("Подключён", "Connected"), active: true)
                    } else {
                        Text(model.t("iPhone не обнаружен. Подключите устройство по USB", "No iPhone detected. Connect your device via USB"))
                    }
            HStack {
                Picker(model.t("Выбрать устройство", "Choose device"), selection: $deviceID) { Text("—").tag(""); ForEach(model.devices) { Text("\($0.name) · iOS \($0.os)").lineLimit(1).tag($0.id) } }.frame(maxWidth: 320)
                Button(model.t("Обновить", "Refresh")) { model.refreshDevices(network: false) }.disabled(model.busy)
                Toggle(model.t("Обновление", "Upgrade"), isOn: $upgrade)
                Button(model.t("Установить…", "Install…")) { confirmingInstall = true }.disabled(selection.isEmpty || (allDevices ? model.devices.isEmpty : deviceID.isEmpty) || model.busy)
            }

                }
            }

            HStack {
                Button(model.t("Импорт IPA…", "Import IPA…")) { importing = true }.disabled(model.busy)
                Button(model.t("Экспорт…", "Export…")) { model.exportIPAs(selection) }.disabled(selection.isEmpty)
                Button(model.t("Показать в Finder", "Reveal in Finder")) { NSWorkspace.shared.activateFileViewerSelecting(selection.map { URL(fileURLWithPath: $0.path) }) }.disabled(selection.isEmpty)
                Button(model.t("Удалить…", "Delete…"), role: .destructive) { deleting = true }.disabled(selection.isEmpty || model.busy)
                Spacer(); TextField(model.t("Поиск", "Search"), text: $query).frame(maxWidth: 220)
            }
            if rows.isEmpty {
                if !query.isEmpty {
                    EmptyStateView(symbol: "magnifyingglass", title: model.t("Ничего не найдено", "Nothing found"), message: model.t("Попробуйте изменить поисковый запрос.", "Try changing your search query."), primaryAction: .init(title: model.t("Очистить поиск", "Clear search")) { query = "" })
                } else {
                    EmptyStateView(symbol: "archivebox", title: model.t("Библиотека пока пуста", "Your library is empty"), message: model.t("Скачанные приложения появятся здесь.\nВы также можете импортировать существующий IPA.", "Downloaded apps will appear here.\nYou can also import an existing IPA."), primaryAction: .init(title: model.t("Импортировать IPA", "Import IPA"), disabled: model.busy) { importing = true })
                }
            } else {
            Table(rows, selection: $selected, sortOrder: $sort) {
                TableColumn(model.t("Приложение", "App"), value: \.name)
                TableColumn("Bundle ID", value: \.bundleID)
                TableColumn(model.t("Версия", "Version"), value: \.version).width(80)
                TableColumn("Min iOS", value: \.minimumOS).width(70)
                TableColumn(model.t("Размер", "Size")) { Text(ByteCountFormatter.string(fromByteCount: $0.size, countStyle: .file)) }.width(90)
            }.frame(minHeight: 0, maxHeight: .infinity)
            }
        }.frame(minHeight: 0, maxHeight: .infinity)
        .onAppear { selectDevice(); if model.devices.isEmpty && !model.busy { model.refreshDevices(network: false) } }
        .onChange(of: model.devices.map(\.id)) { _, _ in selectDevice() }
        .fileImporter(isPresented: $importing, allowedContentTypes: [UTType(filenameExtension: "ipa") ?? .zip, .zip], allowsMultipleSelection: true) { result in do { model.importIPAs(try result.get()) } catch { model.error = error.localizedDescription } }
        .confirmationDialog(model.t("Переместить выбранные IPA в Корзину?", "Move selected IPAs to Trash?"), isPresented: $deleting) { Button(model.t("В Корзину", "Move to Trash"), role: .destructive) { model.deleteIPAs(selection) } }
        .confirmationDialog(model.t("Установить выбранные IPA на устройство?", "Install selected IPAs on the device?"), isPresented: $confirmingInstall) { Button(model.t("Установить", "Install")) { let devices = allDevices ? model.devices : model.devices.filter { $0.id == deviceID }; model.install(selection, devices: devices, upgrade: upgrade) } }
    }
    func selectDevice() {
        deviceID = Device.selectedID(deviceID, in: model.devices)
    }

}
struct DevicesView: View {
    @EnvironmentObject var model: AppModel
    var body: some View {
        VStack(alignment: .leading) {
            HStack { Toggle(model.t("Wi-Fi (требуется настроенное сопряжение)", "Wi-Fi (requires configured pairing)"), isOn: $model.state.settings.wifi); Button(model.t("Найти устройства", "Discover devices")) { model.refreshDevices() }.disabled(model.busy) }
            Table(model.devices) {
                TableColumn(model.t("Имя", "Name"), value: \.name)
                TableColumn("iOS", value: \.os)
                TableColumn("UDID", value: \.id)
                TableColumn(model.t("Подключение", "Connection")) { Text($0.network ? "Wi-Fi" : "USB") }
            }
            Text(model.t("Для установки выберите IPA и устройство в Библиотеке IPA. Разблокируйте iPhone и подтвердите доверие Mac.", "To install, select IPAs and a device in IPA library. Unlock the iPhone and trust this Mac."))
        }
    }
}
struct AccountView: View {
    @EnvironmentObject var model: AppModel
    @State private var account = ""
    @State private var logout = false
    @State private var logoutAll = false
    @State private var logoutSaved = false
    @State private var legacySession = false
    @State private var sessionFolder: URL?
    @State private var sessionName = ""
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(model.state.current.isEmpty ? model.t("Нет выбранного аккаунта", "No selected account") : model.t("Текущий аккаунт: ", "Current account: ") + model.state.current).font(.headline)
            HStack {
                Button(model.state.current.isEmpty ? model.t("Войти в Apple Account", "Sign in to Apple Account") : model.t("Повторный вход", "Sign in again")) { model.authSheet = true }.disabled(model.busy)
                if !model.state.current.isEmpty { Button(model.t("Выйти", "Sign out")) { logout = true }.disabled(model.busy) }
            }
            if !model.state.accounts.isEmpty {
                HStack {
                    Picker(model.t("Сохранённый аккаунт", "Saved account"), selection: $account) { Text("—").tag(""); ForEach(model.state.accounts, id: \.self) { Text($0).tag($0) } }.frame(maxWidth: 340)
                    Button(model.t("Сменить аккаунт", "Switch account")) { model.restore(account) }.disabled(account.isEmpty || model.busy)
                    Spacer(minLength: 0)
                }
            }
            DisclosureGroup(model.t("Дополнительные параметры", "Advanced options")) {
              VStack(alignment: .leading, spacing: 12) {
                Toggle(model.t("Разрешать автоматический повторный вход", "Allow automatic sign-in again"), isOn: $model.state.settings.allowOriginalRelogin).disabled(model.busy)
                Text(model.t("Разрешает повторный вход, когда он требуется для загрузки или получения версий. Сам по себе не восстанавливает сессию при запуске приложения.", "Allows signing in again when downloading or loading versions requires it. It does not restore a session on app launch by itself.")).font(.caption).foregroundStyle(.secondary)
              HStack {
                Button(model.t("Статус", "Status")) { model.authInfo() }.disabled(model.busy)
                Button("kbsync — refresh") { model.perform("kbsync") { _ = try await model.command(["kbsync"]); try model.snapshotSession() } }.disabled(model.busy)
            }
            Button(model.t("Импорт legacy сессии…", "Import legacy session…")) { legacySession = true }.disabled(model.busy)
            HStack {
                Button(model.t("Выйти из выбранного сохранённого…", "Sign out selected saved…")) { logoutSaved = true }.disabled(account.isEmpty || account == model.state.current || model.busy)
            }
            HStack {
                Button(model.t("Выйти из текущего…", "Sign out current…")) { logout = true }.disabled(model.state.current.isEmpty || model.busy)
                Button(model.t("Выйти из всех…", "Sign out all…")) { logoutAll = true }.disabled(model.busy)
            }

            Text(model.t("Сессии сохраняются в Keychain. Оригинальный CLI использует ~/.ipatool; существующие данные доступны через «Статус». Для восстановления требуется разблокированная связка ключей.", "Session snapshots are stored in Keychain. Original CLI uses ~/.ipatool; use Status to adopt an existing session. Restoration requires an unlocked Keychain."))
                      }
            }
        }
        .fileImporter(isPresented: $legacySession, allowedContentTypes: [.folder]) { result in
            do { let url = try result.get(); sessionName = url.lastPathComponent; sessionFolder = url } catch { model.error = error.localizedDescription }
        }
        .sheet(isPresented: Binding(get: { sessionFolder != nil }, set: { if !$0 { sessionFolder = nil } })) {
            VStack(alignment: .leading, spacing: 16) {
                Text(model.t("Импорт сессии в Keychain", "Import session to Keychain")).font(.headline)
                TextField("Apple Account", text: $sessionName)
                Text(model.t("Будут скопированы account/adi-state/cookies/login/storefront/name. Исходная папка останется без изменений. Восстановление выполняется отдельной кнопкой.", "Copies account/adi-state/cookies/login/storefront/name. Source folder is preserved. Restore is a separate action."))
                HStack { Button(model.t("Импортировать", "Import")) { if let folder = sessionFolder { model.importLegacySession(folder, account: sessionName); sessionFolder = nil } }.disabled(sessionName.isEmpty); Button(model.t("Отмена", "Cancel")) { sessionFolder = nil } }
            }.padding().frame(width: 500)
        }
        .confirmationDialog(model.t("Удалить выбранную сохранённую сессию?", "Remove selected saved session?"), isPresented: $logoutSaved) { Button(model.t("Выйти", "Sign out"), role: .destructive) { model.logoutSaved(account); account = "" } }
        .confirmationDialog(model.t("Выйти из текущего аккаунта?", "Sign out current account?"), isPresented: $logout) { Button(model.t("Выйти", "Sign out"), role: .destructive) { model.logout(all: false) } }
        .confirmationDialog(model.t("Удалить все сохранённые сессии приложения?", "Remove all saved app sessions?"), isPresented: $logoutAll) { Button(model.t("Выйти из всех", "Sign out all"), role: .destructive) { model.logout(all: true) } }
    }
}
struct LoginView: View {
    @EnvironmentObject var model: AppModel
    @State private var email = ""
    @State private var password = ""
    @State private var code = ""
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Apple Account").font(.title2)
            TextField("Email / Apple ID", text: $email).textContentType(.username).disabled(model.busy)
            SecureField(model.t("Пароль", "Password"), text: $password).textContentType(.password).disabled(model.busy).onSubmit { signIn() }
            Text(model.t("Пароль и код не записываются в журнал GUI. Оригинальный ipatool сохраняет зашифрованную сессию, включая пароль; отдельного флага отключения этого поведения у него нет. Разрешение automatic relogin в настройках не требуется для самого входа.", "Password and code are excluded from GUI logs. Original ipatool stores an encrypted session including the password; it has no flag to disable this behavior. Automatic relogin consent in settings is not required to sign in.")).font(.caption).foregroundStyle(.secondary)
            if model.loginNeedsCode {
                SecureField(model.t("Код 2FA", "2FA code"), text: $code).textContentType(.oneTimeCode).onSubmit { submitCode() }
                Button(model.t("Подтвердить код", "Verify code")) { submitCode() }.disabled(code.isEmpty)
            }
            if model.busy { ProgressView().controlSize(.small) }
            Text(model.loginMessage).foregroundStyle(model.loginFailed ? .red : .primary).accessibilityIdentifier("loginStatus")
            if !model.loginEvents.isEmpty {
                DisclosureGroup(model.t("Диагностика стадий (без личных данных)", "Stage diagnostics (no personal data)")) {
                    Text(model.loginEvents.joined(separator: " · ")).font(.caption).textSelection(.enabled)
                }
            }
            HStack {
                Button(model.t("Войти", "Sign in")) { signIn() }.buttonStyle(.borderedProminent).disabled(model.busy || email.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || password.isEmpty)
                Spacer()
                Button(model.busy ? model.t("Отмена", "Cancel") : model.t("Закрыть", "Close")) {
                    if model.busy { model.runner.cancel() } else { model.authSheet = false }
                    password = ""; code = ""
                }
            }
        }.textFieldStyle(.roundedBorder).padding(24).frame(width: 520)
        .onDisappear { password = ""; code = "" }
    }
    func signIn() {
        guard !model.busy, !email.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, !password.isEmpty else { return }
        model.login(email: email.trimmingCharacters(in: .whitespacesAndNewlines), password: password)
        password = ""; code = ""
    }
    func submitCode() { guard !code.isEmpty else { return }; model.submitLoginCode(code); code = "" }
}
struct SettingsView: View {
    @EnvironmentObject private var updates: UpdateService
    @EnvironmentObject var model: AppModel
    @AppStorage("appearance") private var appearance = "system"
    @State private var showingLicenses = false
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                ShellCard {
                    VStack(alignment: .leading, spacing: 14) {
                        Text("Apple Account").font(.title3.weight(.semibold))
                        AccountView()
                    }
                }
                ShellCard {
                    VStack(alignment: .leading, spacing: 14) {
                        Text(model.t("Основные настройки", "General settings")).font(.title3.weight(.semibold))
                        Picker(model.t("Оформление", "Appearance"), selection: $appearance) {
                            Text(model.t("Системное", "System")).tag("system")
                            Text(model.t("Светлое", "Light")).tag("light")
                            Text(model.t("Тёмное", "Dark")).tag("dark")
                        }.pickerStyle(.segmented)
                        Picker(model.t("Язык", "Language"), selection: $model.state.settings.english) {
                            Text("Русский").tag(false)
                            Text("English").tag(true)
                        }.frame(maxWidth: 340, alignment: .leading)
                        Text(model.t("Технические сообщения и часть данных могут оставаться на английском.", "Technical messages and some content may remain in their original language.")).font(.caption).foregroundStyle(.secondary)
                        VStack(alignment: .leading, spacing: 7) {
                            HStack {
                                Text(model.t("Папка сохранения IPA", "IPA save folder")).font(.callout.weight(.medium))
                                Spacer()
                                Button(model.t("Выбрать…", "Choose…")) { chooseFolder() }
                            }
                            Text(model.state.settings.downloadPath).font(.caption).foregroundStyle(.secondary)
                                .textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
                        }
                        DisclosureGroup(model.t("Дополнительные параметры", "Advanced options")) {
                            VStack(alignment: .leading, spacing: 6) {
                                Toggle(model.t("Только установка IPA", "IPA installation only"), isOn: $model.state.settings.installer)
                                Text(model.t("Отключает действия скачивания в каталоге. Импорт и установка локальных IPA остаются доступны без Apple Account.", "Disables download actions in the catalog. Local IPA import and installation remain available without Apple Account.")).font(.caption).foregroundStyle(.secondary)
                            }.padding(.top, 6)
                        }
                    }
                }
                ShellCard {
                    VStack(alignment: .leading, spacing: 12) {
                        Text(model.t("О приложении", "About")).font(.title3.weight(.semibold))
                        HStack(alignment: .firstTextBaseline) {
                            Text("IPA Manager").font(.headline)
                            Spacer()
                            Text(model.t("Версия: ", "Version: ") + AppInformation.version).font(.callout).foregroundStyle(.secondary)
                        }
                        HStack {
                            Text(model.t("Разработчик: pembrock", "Developer: pembrock"))
                            Spacer()
                            Link("GitHub · pembrock", destination: URL(string: "https://github.com/pembrock")!)
                        }
                        Button(model.t("Проверить обновления", "Check for updates")) { updates.check() }
                            .disabled(!updates.canCheck || model.busy)
                        if !updates.configured {
                            Text(model.t("Источник обновлений ещё не настроен.", "The update source has not been configured yet.")).font(.caption).foregroundStyle(.secondary)
                        }
                        if model.busy {
                            Text(model.t("Обновление доступно после завершения текущей операции.", "Updates are available after the current operation finishes.")).font(.caption).foregroundStyle(.secondary)
                        }
                        Text(model.t("Основано на: ", "Based on: ") + AppInformation.backend).foregroundStyle(.secondary)
                        Link(model.t("Оригинальный проект — IPA Downloader", "Original project — IPA Downloader"), destination: URL(string: "https://github.com/kda2495/IPA_Downloader")!)
                        Button(model.t("Лицензии и сторонние компоненты", "Licenses and third-party components")) { showingLicenses = true }.buttonStyle(.link)
                        DisclosureGroup(model.t("Диагностика", "Diagnostics")) {
                            VStack(alignment: .leading, spacing: 10) {
                                Text(AppInformation.diagnostics()).font(.system(.caption, design: .monospaced))
                                    .textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
                                Button(model.t("Копировать сведения", "Copy system information")) {
                                    NSPasteboard.general.clearContents()
                                    NSPasteboard.general.setString(AppInformation.diagnostics(), forType: .string)
                                }
                                Text(model.t("Копируются только сведения о приложении и инструментах. Данные аккаунта и журнал не включаются.", "Copies only app and tool information. Account data and logs are excluded.")).font(.caption).foregroundStyle(.secondary)
                                DisclosureGroup(model.t("Журнал операций", "Operation log")) { DownloadsView().frame(height: 200) }
                            }.padding(.top, 8)
                        }
                    }.font(.callout)
                }
            }.padding(4).frame(maxWidth: .infinity, alignment: .leading)
        }
        .sheet(isPresented: $showingLicenses) { LicenseNoticesView() }
    }
    private func chooseFolder() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false; panel.canChooseDirectories = true; panel.canCreateDirectories = true
        if panel.runModal() == .OK, let url = panel.url { model.state.settings.downloadPath = url.path }
    }
}

struct LicenseNoticesView: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @State private var selected = "LICENSE"
    private var notices: [(String, String)] {
        [("IPA Downloader", "LICENSE"), ("Компоненты устройств / Device components", "ThirdPartyNotices/README.md")]
        + ((try? FileManager.default.contentsOfDirectory(atPath: Bundle.main.resourceURL!.appendingPathComponent("ThirdPartyNotices").path)) ?? [])
            .filter { $0.hasSuffix(".txt") }.sorted().map { ($0, "ThirdPartyNotices/" + $0) }
        + [("PowerShell", "pwsh/LICENSE.txt"), ("PowerShell · Third-party notices", "pwsh/ThirdPartyNotices.txt")]
    }
    private var text: String {
        guard let url = Bundle.main.resourceURL?.appendingPathComponent(selected), let text = try? String(contentsOf: url, encoding: .utf8) else { return model.t("Уведомление недоступно в этой сборке.", "Notice unavailable in this build.") }
        return text
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(model.t("Лицензии и сторонние компоненты", "Licenses and third-party components")).font(.headline)
            Picker(model.t("Компонент", "Component"), selection: $selected) {
                ForEach(notices, id: \.1) { Text($0.0).tag($0.1) }
            }
            ScrollView { Text(text).font(.system(.caption, design: .monospaced)).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading).fixedSize(horizontal: false, vertical: true) }
            HStack { Spacer(); Button(model.t("Закрыть", "Close")) { dismiss() }.keyboardShortcut(.cancelAction) }
        }.padding(22).frame(width: 660, height: 480)
    }
}
