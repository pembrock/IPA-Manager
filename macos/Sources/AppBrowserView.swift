import SwiftUI

enum CatalogSource { case search, history, popular, custom }

/// A native, virtualized table shared by the existing catalog entry points.
struct CatalogView: View {
    @EnvironmentObject var model: AppModel
    var source: CatalogSource
    var custom: [StoreApp] = []
    @State private var query = ""
    @State private var storeSearch = false
    @State private var submittedQuery = ""
    @State private var searched = false
    @State private var notPurchased = false
    @State private var selected = Set<String>()
    @State private var sort = [KeyPathComparator(\StoreApp.name)]
    @State private var rows: [StoreApp] = []
    @State private var rowsReady = false
    @State private var versionApp: StoreApp?
    @State private var purchaseTargets: [StoreApp] = []
    @State private var confirmPurchase = false
    @State private var requestID = UUID()
    @State private var pending: Request?
    @State private var lastRequest: Request?
    @State private var requestError: String?
    enum Request { case search, incremental, full, listUpdate }

    var apps: [StoreApp] {
        switch source { case .search: return model.results; case .history: return model.history; case .popular: return model.popular; case .custom: return custom }
    }
    var selection: [StoreApp] { rows.filter { selected.contains($0.id) } }
    var canAct: Bool { !model.busy && !model.state.settings.installer }
    var hasDates: Bool { apps.contains { !$0.purchaseDate.isEmpty } }
    var hasKinds: Bool { apps.contains { !$0.kind.isEmpty } }
    var historyFailed: Bool { model.historySource.contains("Ошибка обновления") || model.historySource.contains("Refresh failed") }
    var historyFresh: Bool { ["Обновлено", "Refreshed"].contains(model.historySource) }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            searchBar
            if source == .history { freshness }
            if source == .search, searched { Text(model.t("Результаты для: ", "Results for: ") + submittedQuery).font(.caption).foregroundStyle(.secondary).lineLimit(1) }
            if !rows.isEmpty { actionBar }
            if let requestError, !apps.isEmpty {
                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: "exclamationmark.circle").foregroundStyle(.orange)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(model.t("Не удалось обновить данные", "Could not refresh apps")).font(.system(size: 12, weight: .semibold))
                        Text(requestError).font(.caption).foregroundStyle(.secondary).lineLimit(3)
                        if !rows.isEmpty { Text(model.t("Сохранённые записи остаются доступны.", "Saved entries are still available.")).font(.caption) }
                    }
                    Spacer(minLength: 8)
                    Button(model.t("Повторить", "Retry")) { retry() }.disabled(model.busy)
                }.padding(12).background(Color.orange.opacity(0.06), in: RoundedRectangle(cornerRadius: 9))
            }
            if let pending, !rows.isEmpty {
                HStack(spacing: 9) { ProgressView().controlSize(.small); Text(pending == .search ? model.t("Поиск приложений…", "Searching apps…") : pending == .listUpdate ? model.t("Обновление списка…", "Refreshing list…") : model.t("Обновление истории…", "Refreshing history…")).font(.callout); Spacer(); Button(model.t("Отмена", "Cancel")) { if pending == .search { model.cancelSearch() } else { model.runner.cancel() } } }
            }
            if rows.isEmpty {
                emptyState.frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                appTable
            }
            HStack {
                Text("\(rows.count.formatted()) " + model.t("записей", "apps")).monospacedDigit()
                if rows.count != apps.count { Text(model.t("из ", "of ") + apps.count.formatted()).monospacedDigit() }
                if !selected.isEmpty { Text("· " + model.t("Выбрано: ", "Selected: ") + "\(selected.count)").monospacedDigit() }
                Spacer()
                if !selected.isEmpty { Button(model.t("Снять выбор", "Clear selection")) { selected = [] }.buttonStyle(.link) }
            }.font(.caption).foregroundStyle(.secondary)
        }
        .onAppear { updateRows() }
        .onChange(of: model.state.current) { _, _ in requestError = nil; pending = nil; lastRequest = nil; requestID = UUID(); updateRows() }
        .onChange(of: apps) { _, _ in updateRows() }
        .onChange(of: model.ledger) { _, _ in updateRows() }
        .onChange(of: query) { _, _ in if source != .search { updateRows() } }
        .onChange(of: notPurchased) { _, _ in updateRows() }
        .onChange(of: sort) { _, _ in updateRows() }
        // A local search can start and finish within one SwiftUI update. A
        // request-scoped task also observes that case, unlike busy onChange alone.
        .task(id: requestID) {
            guard pending != nil else { return }
            while pending == .search ? model.searching : model.busy {
                do { try await Task.sleep(nanoseconds: 50_000_000) } catch { return }
            }
            guard !Task.isCancelled else { return }
            requestError = model.error; pending = nil; updateRows()
        }
        .confirmationDialog(model.t("Получить бесплатные лицензии для выбранных приложений?", "Acquire free licenses for selected apps?"), isPresented: $confirmPurchase) { Button(model.t("Получить", "Acquire")) { model.purchase(purchaseTargets) } }
        .sheet(item: $versionApp) { VersionView(app: $0) }
    }

    var searchBar: some View {
        VStack(alignment: .leading, spacing: 10) {
            if source == .search {
                Picker(model.t("Где искать", "Search in"), selection: $storeSearch) {
                    Label(model.t("Локально", "Local"), systemImage: "internaldrive").tag(false)
                    Label("App Store", systemImage: "globe").tag(true)
                }.pickerStyle(.segmented).frame(maxWidth: 310)
            }
            HStack(spacing: 10) {
                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                    TextField(source == .search ? model.t("Название или App IDs через запятую", "Name or comma-separated App IDs") : model.t("Фильтр по названию или App ID", "Filter by name or App ID"), text: $query)
                        .textFieldStyle(.plain).onSubmit { if source == .search { request(.search) } }
                        .accessibilityLabel(model.t("Поиск приложений", "Search apps"))
                    if !query.isEmpty { Button { query = "" } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary) }.buttonStyle(.plain).help(model.t("Очистить поиск", "Clear search")) }
                }.padding(10).background(ShellStyle.card, in: RoundedRectangle(cornerRadius: 8))
                    .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(ShellStyle.border))
                if source == .search {
                    Button(model.t("Найти", "Search")) { request(.search) }.buttonStyle(.borderedProminent).disabled(query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
                if source == .history {
                    Button { request(.incremental) } label: { Label(model.t("Обновить", "Refresh"), systemImage: "arrow.clockwise") }.disabled(model.busy || model.state.current.isEmpty)
                    Button(model.t("Полная история", "Full history")) { request(.full) }.disabled(model.busy || model.state.current.isEmpty)
                }
            }
            if source == .search {
                Text(storeSearch ? model.t("Запрос в App Store отправляется только по кнопке «Найти». Поиск по IDs сохранён.", "App Store is queried only when you press Search. App ID search is supported.") : model.t("Поиск в сохранённой истории, популярных и ваших списках. Без обращения к App Store.", "Search saved history, popular apps and your lists. No App Store request.")).font(.caption).foregroundStyle(.secondary)
            }
        }
    }
    var freshness: some View {
        HStack(spacing: 9) {
            StatusPill(title: historyFailed ? "Error · Cache" : historyFresh ? "Fresh" : "Cache", active: historyFresh)
            Text(historyFailed ? model.t("Обновление не удалось — показан кэш", "Refresh failed — showing cache") : historyFresh ? model.t("История обновлена", "History refreshed") : model.t("Сохранённая история · без сетевого запроса", "Saved history · no network request")).lineLimit(1)
            Spacer(minLength: 0)
            if let date = model.state.refreshed[model.state.current] { Text(date.formatted(date: .abbreviated, time: .shortened)).lineLimit(1) }
        }.font(.caption).foregroundStyle(.secondary)
    }
    var unavailableReason: String? {
        if model.state.settings.installer { return model.t("Для скачивания отключите режим Installer в настройках.", "Disable Installer mode in Settings to download.") }
        if !model.state.settings.allowOriginalRelogin { return model.t("Разрешите повторный вход CLI в настройках Apple Account.", "Allow CLI reauthentication in Apple Account settings.") }
        if model.busy { return model.t("Дождитесь завершения текущей операции.", "Wait for the current operation to finish.") }
        return nil
    }
    var actionBar: some View {
        HStack {
            Text(unavailableReason ?? model.t("Выберите приложение и нажмите «Скачать». Версии доступны по стрелке.", "Select an app and press Download. Use the arrow to choose a version."))
                .font(.caption).foregroundStyle(.secondary)
            Spacer()
        }
    }
    func splitDownload(_ app: StoreApp) -> some View {
        HStack(spacing: 0) {
            Button { model.download([app]) } label: {
                DownloadButtonLabel(state: model.downloadState, appName: app.name, english: model.isEN).padding(.horizontal, 9).frame(height: 30)
            }.buttonStyle(SplitSegmentStyle())
            Rectangle().fill(ShellStyle.border).frame(width: 1)
            Menu { Button(model.t("Выбрать версию…", "Choose version…")) { showVersions(app) } }
                label: { Image(systemName: "chevron.down").frame(width: 28, height: 30) }
                .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
                .accessibilityLabel(model.t("Выбрать версию: ", "Choose version: ") + app.name)
        }.frame(height: 30)
            .background(ShellStyle.accent.opacity(0.09), in: RoundedRectangle(cornerRadius: 7))
            .overlay(RoundedRectangle(cornerRadius: 7).strokeBorder(ShellStyle.border))
            .disabled(!canAct || !model.state.settings.allowOriginalRelogin)
            .help(unavailableReason ?? model.t("Скачать последнюю версию", "Download latest"))
    }
    var versionButton: some View { Button(model.t("Выбрать версию…", "Choose version…")) { if let app = selection.first { showVersions(app) } }.disabled(selection.count != 1 || !canAct) }
    var licenseButton: some View { Button(model.t("Бесплатная лицензия…", "Free license…")) { purchaseTargets = selection; confirmPurchase = true }.disabled(selection.isEmpty || !canAct) }
    func listMenu(_ targets: [StoreApp]) -> some View {
        Menu(model.t("В список", "Add to list")) {
            ForEach(model.state.lists) { list in
                Button(list.name) { if let index = model.state.lists.firstIndex(where: { $0.id == list.id }) { model.state.lists[index].text += "\n" + targets.map { "\($0.name): \($0.id)" }.joined(separator: "\n"); model.save() } }
            }
            Button(model.t("Новый список", "New list")) { model.state.lists.append(AppList(name: model.t("Новый список", "New list"), text: targets.map { "\($0.name): \($0.id)" }.joined(separator: "\n"))); model.save() }
        }.disabled(targets.isEmpty || model.busy)
    }
    var appTable: some View {
        Table(rows, selection: $selected, sortOrder: $sort) {
            TableColumn(model.t("Приложение", "App"), value: \.name) { app in
                HStack(spacing: 10) {
                    Image(systemName: "app").font(.system(size: 17)).foregroundStyle(ShellStyle.accent).frame(width: 30, height: 30).background(ShellStyle.accent.opacity(0.06), in: RoundedRectangle(cornerRadius: 7))
                    VStack(alignment: .leading, spacing: 3) {
                        Text(app.name).font(.system(size: 13, weight: .medium)).lineLimit(1)
                        Text("App Store ID · " + app.id).font(.system(size: 10, design: .monospaced)).foregroundStyle(.secondary).lineLimit(1)
                    }
                }.padding(.vertical, 4).help(app.name + " · " + app.id).accessibilityElement(children: .combine)
            }.width(min: 180, ideal: 240)
            if hasDates { TableColumn(model.t("Дата покупки", "Purchase date"), value: \.purchaseSortKey) { Text($0.purchaseDate).font(.system(size: 12)).foregroundStyle(.secondary) }.width(100) }
            if hasKinds { TableColumn(model.t("Тип", "Kind"), value: \.kind) { Text($0.kind).font(.caption).foregroundStyle(.secondary) }.width(65) }
            TableColumn("") { app in
                splitDownload(app)
            }.width(140)
        }.alternatingRowBackgrounds(.disabled)
            .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(ShellStyle.border)).clipShape(RoundedRectangle(cornerRadius: 8))
    }
    var emptyPresentation: EmptyStatePresentation {
        EmptyStatePresentation.resolve(total: apps.count, visible: rows.count,
            loading: !rowsReady || pending != nil || (source == .history && model.busy && model.status == model.t("Загрузка истории", "Loading purchase history")),
            failed: requestError != nil || (source == .history && historyFailed),
            filtered: (source != .search && !query.isEmpty) || notPurchased,
            loaded: source != .history || model.state.histories[model.state.current] != nil)
    }
    @ViewBuilder var emptyState: some View {
        switch emptyPresentation {
        case .loading:
            EmptyStateView(symbol: "hourglass", title: model.t("Загрузка данных", "Loading apps"), message: model.t("Дождитесь завершения обновления.", "Wait for the refresh to finish."), isLoading: true)
        case .failure:
            EmptyStateView(symbol: "exclamationmark.circle", title: model.t("Не удалось обновить данные", "Could not refresh apps"), message: model.t("Попробуйте ещё раз. Сохранённые данные не удалены.", "Try again. Saved entries have been retained."), primaryAction: .init(title: model.t("Повторить", "Retry"), disabled: model.busy) { if lastRequest != nil { retry() } else if source == .history { request(.full) } })
        case .noMatches:
            EmptyStateView(symbol: "magnifyingglass", title: model.t("Ничего не найдено", "Nothing found"), message: model.t("Попробуйте изменить поисковый запрос.", "Try changing your search query."), primaryAction: .init(title: model.t("Очистить поиск", "Clear search")) { query = ""; notPurchased = false })
        case .notLoaded:
            EmptyStateView(symbol: "clock.arrow.circlepath", title: model.t("История ещё не загружена", "History has not been loaded"), message: model.t("Обновите историю, чтобы увидеть приложения своего Apple Account.", "Refresh history to see apps linked to your Apple Account."), primaryAction: .init(title: model.t("Обновить историю", "Refresh history"), disabled: model.busy) { request(.full) })
        case .empty, .content:
            if source == .history {
                EmptyStateView(symbol: "clock", title: model.t("В истории пока нет приложений", "Your app history is empty"), message: model.t("Приложения, связанные с вашим Apple Account,\nпоявятся здесь.", "Apps linked to your Apple Account\nwill appear here."), primaryAction: .init(title: model.t("Обновить историю", "Refresh history"), disabled: model.busy) { request(.full) })
            } else if source == .search {
                EmptyStateView(symbol: "magnifyingglass", title: searched ? model.t("Ничего не найдено", "Nothing found") : model.t("Найдите нужное приложение", "Find an app"), message: searched ? model.t("Попробуйте изменить поисковый запрос.", "Try changing your search query.") : model.t("Введите название или App IDs. Выберите локальный поиск или App Store.", "Enter a name or App IDs. Choose Local or App Store search."), primaryAction: searched ? .init(title: model.t("Повторить поиск", "Search again"), disabled: model.busy) { request(.search) } : nil)
            } else {
                EmptyStateView(symbol: "tray", title: model.t("Нет подходящих приложений", "No matching apps"), message: model.t("Записи появятся здесь, когда будут доступны.", "Apps will appear here when available."), primaryAction: source == .popular ? .init(title: model.t("Обновить список", "Refresh list"), disabled: model.busy) { request(.listUpdate) } : nil)
            }
        }
    }
    func showVersions(_ app: StoreApp) {
        versionApp = app
        #if DEBUG
        if CommandLine.arguments.contains("--ui05-preview") { model.versions = ["123456789", "123456788"]; model.metadata = ""; return }
        #endif
        model.listVersions(app)
    }
    func request(_ type: Request) {
        guard !model.busy || type == .search else { return }
        if type == .search && query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return }
        requestError = nil; model.error = nil; lastRequest = type; pending = type; requestID = UUID()
        if type == .search { submittedQuery = query; searched = true; model.search(query, remote: storeSearch) }
        else if type == .listUpdate { model.updateLists() }
        else { model.refreshHistory(full: type == .full) }
        if type == .search ? !model.searching : !model.busy { requestError = model.error; pending = nil }
    }
    func retry() { if let lastRequest { request(lastRequest) } }
    func updateRows() {
        var seen = Set<String>()
        let ledger = model.ledger
        rows = apps.filter { app in
            seen.insert(app.id).inserted && (!notPurchased || !ledger.contains(app.id)) && (source == .search || query.isEmpty || app.name.localizedCaseInsensitiveContains(query) || app.id.contains(query))
        }.sorted(using: sort)
        selected.formIntersection(Set(rows.map(\.id)))
        rowsReady = true
    }
}

private struct SplitSegmentStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        Segment(label: configuration.label, pressed: configuration.isPressed)
    }
    private struct Segment<Content: View>: View {
        var label: Content
        var pressed: Bool
        @State private var hover = false
        @Environment(\.isFocused) private var focused
        var body: some View {
            label.background(ShellStyle.accent.opacity(pressed ? 0.22 : hover ? 0.12 : 0))
                .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(focused ? ShellStyle.accent : .clear, lineWidth: 2))
                .contentShape(Rectangle()).onHover { hover = $0 }
        }
    }
}

private struct DownloadButtonLabel: View {
    @ObservedObject var state: DownloadState
    var appName: String
    var english: Bool
    var active: Bool { state.visible && state.name == appName && [.preparing, .downloading, .importing].contains(state.phase) }
    var body: some View {
        Label(active ? (english ? "Downloading…" : "Загрузка…") : (english ? "Download" : "Скачать"), systemImage: active ? "hourglass" : "arrow.down")
    }
}
