import SwiftUI

struct DashboardView: View {
    @EnvironmentObject var model: AppModel
    var navigate: (Page) -> Void
    private var recent: [IPA] { Array(model.state.library.suffix(4).reversed()) }
    var body: some View {
        GeometryReader { geometry in
        let columns = Array(repeating: GridItem(.flexible(), spacing: ShellStyle.gap), count: geometry.size.width >= 1000 ? 4 : 2)
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                HStack {
                    Text(model.t("ОБЗОР", "OVERVIEW")).font(.system(size: 10, weight: .semibold)).tracking(1.4).foregroundStyle(.secondary)
                    Spacer()
                    StatusPill(title: model.state.settings.installer ? "Installer" : "Downloader", active: true)
                }
                LazyVGrid(columns: columns, spacing: ShellStyle.gap) {
                    metric("Apple Account", icon: "person.crop.circle", value: model.state.current.isEmpty ? model.t("Не подключён", "Not connected") : model.t("Сессия сохранена", "Session saved"), note: model.t("Управление входом и сессией", "Manage sign-in and session"), destination: .account)
                    metric(model.t("Устройства", "Devices"), icon: "iphone", value: model.devices.isEmpty ? "—" : String(model.devices.count), note: model.devices.isEmpty ? model.t("Откройте раздел для поиска", "Open Devices to discover") : model.t("По результатам последнего поиска", "From the last discovery"), destination: .devices)
                    metric(model.t("Библиотека IPA", "IPA library"), icon: "archivebox", value: String(model.state.library.count), note: model.t("Приложений в библиотеке", "Apps in your library"), destination: .library)
                    metric(model.t("Активные загрузки", "Active downloads"), icon: "arrow.down.circle", value: model.busy ? "—" : "0", note: model.busy ? model.t("Есть активная операция · открыть статус", "Operation in progress · view status") : model.t("Нет активных операций", "No operations in progress"), destination: .downloads)
                }
                VStack(alignment: .leading, spacing: 12) {
                    sectionTitle(model.t("Быстрый доступ", "Quick access"))
                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                        shortcut(.search, subtitle: model.t("Найти по названию или App ID", "Find by name or App ID"))
                        shortcut(.history, subtitle: model.t("История приложений аккаунта", "Your account’s app history"))
                        shortcut(.library, subtitle: model.t("Импорт, экспорт и установка IPA", "Import, export and install IPA"))
                        shortcut(.devices, subtitle: model.t("Подключения USB и Wi-Fi", "USB and Wi-Fi connections"))
                    }
                }
                VStack(alignment: .leading, spacing: 12) {
                    HStack { sectionTitle(model.t("Последние IPA", "Recent IPAs")); Spacer(); Button(model.t("Вся библиотека", "View library")) { navigate(.library) }.buttonStyle(.link) }
                    // The existing model contains library insertion order, not a separate
                    // download history. Imported files are deliberately not labelled downloads.
                    ShellCard {
                        if recent.isEmpty {
                            HStack(spacing: 16) {
                                Image(systemName: "tray").font(.system(size: 26, weight: .light)).foregroundStyle(ShellStyle.accent)
                                VStack(alignment: .leading, spacing: 5) {
                                    Text(model.t("Здесь появятся ваши IPA", "Your IPAs will appear here")).font(.headline)
                                    Text(model.t("Найдите приложение или импортируйте готовый файл в библиотеку.", "Find an app or import an existing file into your library.")).font(.callout).foregroundStyle(.secondary)
                                }
                                Spacer(minLength: 0)
                            }.padding(.vertical, 10)
                        } else {
                            VStack(spacing: 0) {
                                ForEach(Array(recent.enumerated()), id: \.element.id) { index, ipa in
                                    if index > 0 { Divider().padding(.vertical, 10) }
                                    HStack(spacing: 12) {
                                        Image(systemName: "app.dashed").font(.title3).foregroundStyle(ShellStyle.accent).frame(width: 30)
                                        VStack(alignment: .leading, spacing: 3) {
                                            Text(ipa.name).font(.system(size: 13, weight: .medium)).lineLimit(1)
                                            Text(model.t("Версия ", "Version ") + ipa.version).font(.caption).foregroundStyle(.secondary)
                                        }
                                        Spacer()
                                        Text(ByteCountFormatter.string(fromByteCount: ipa.size, countStyle: .file)).font(.caption).foregroundStyle(.secondary).monospacedDigit()
                                    }.accessibilityElement(children: .combine)
                                }
                            }
                        }
                    }
                    Text(model.t("Недавно добавленные файлы библиотеки, включая импортированные IPA.", "Recently added library files, including imported IPAs.")).font(.caption).foregroundStyle(.secondary)
                }
                if !model.warning.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    ShellCard { DisclosureGroup(model.t("Предупреждения автора", "Author notices")) { Text(model.warning).font(.callout).textSelection(.enabled).padding(.top, 8) } }
                }
                HStack {
                    Text("IPA Downloader 4.6.5").font(.caption).foregroundStyle(.secondary)
                    Spacer()
                    Link(model.t("Об оригинальном проекте", "About the original project"), destination: URL(string: "https://github.com/kda2495/IPA_Downloader")!).font(.caption)
                }
            }.padding(ShellStyle.inset).frame(maxWidth: 1120).frame(maxWidth: .infinity)
        }.background(ShellStyle.canvas)
        }
    }
    func sectionTitle(_ text: String) -> some View { Text(text).font(.system(size: 15, weight: .semibold)) }
    func metric(_ title: String, icon: String, value: String, note: String, destination: Page) -> some View {
        Button { navigate(destination) } label: {
            ShellCard {
                VStack(alignment: .leading, spacing: 12) {
                    HStack(spacing: 8) {
                        Image(systemName: icon).font(.system(size: 15, weight: .medium)).foregroundStyle(ShellStyle.accent)
                        Text(title).font(.system(size: 12, weight: .medium)).foregroundStyle(.secondary)
                        Spacer(minLength: 0)
                        Image(systemName: "arrow.up.right").font(.caption2).foregroundStyle(.tertiary)
                    }
                    Text(value).font(.system(size: value.count > 8 ? 18 : 27, weight: .semibold, design: .rounded)).lineLimit(1).minimumScaleFactor(0.8).frame(height: 34, alignment: .leading)
                    Text(note).font(.caption).foregroundStyle(.secondary).lineLimit(2).frame(height: 30, alignment: .topLeading)
                }
            }
        }.buttonStyle(ShellCardButtonStyle()).accessibilityLabel(title + ", " + value + ", " + note).help(note)
    }
    func shortcut(_ page: Page, subtitle: String) -> some View {
        Button { navigate(page) } label: {
            HStack(spacing: 12) {
                Image(systemName: page.icon).font(.system(size: 17)).foregroundStyle(ShellStyle.accent).frame(width: 24)
                VStack(alignment: .leading, spacing: 4) {
                    Text(model.isEN ? page.en : page.ru).font(.system(size: 13, weight: .semibold))
                    Text(subtitle).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                }
                Spacer(minLength: 4)
                Image(systemName: "chevron.right").font(.caption2).foregroundStyle(.tertiary)
            }
        }.buttonStyle(ShellActionStyle())
    }
}
