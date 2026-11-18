import SwiftUI
import AppKit

/// Shared only by the app shell and dashboard; feature screens keep native controls.
enum ShellStyle {
    static let accent = Color(nsColor: NSColor(name: nil) { appearance in
        appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            ? NSColor(red: 0.57, green: 0.59, blue: 1, alpha: 1)
            : NSColor(red: 0.35, green: 0.33, blue: 0.83, alpha: 1)
    })
    static let canvas = Color(nsColor: .windowBackgroundColor)
    static let card = Color(nsColor: .controlBackgroundColor)
    static let border = Color.primary.opacity(0.09)
    static let radius: CGFloat = 12
    static let gap: CGFloat = 16
    static let inset: CGFloat = 24
}

struct ShellCard<Content: View>: View {
    @ViewBuilder var content: Content
    var body: some View {
        content.padding(18).frame(maxWidth: .infinity, alignment: .leading)
            .background(ShellStyle.card, in: RoundedRectangle(cornerRadius: ShellStyle.radius))
            .overlay(RoundedRectangle(cornerRadius: ShellStyle.radius).strokeBorder(ShellStyle.border))
    }
}
struct StatusPill: View {
    var title: String
    var active: Bool = false
    var body: some View {
        HStack(spacing: 6) {
            Circle().fill(active ? ShellStyle.accent : Color.secondary).frame(width: 5, height: 5)
            Text(title).font(.caption).fontWeight(.medium)
        }.foregroundStyle(.secondary).padding(.horizontal, 9).padding(.vertical, 5)
            .background(Color.primary.opacity(0.045), in: Capsule())
            .accessibilityElement(children: .combine)
    }
}
struct ShellActionStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        HoverSurface(content: configuration.label, pressed: configuration.isPressed)
    }
    private struct HoverSurface<Label: View>: View {
        var content: Label
        var pressed: Bool
        @State private var hover = false
        @Environment(\.isFocused) private var focused
        var body: some View {
            content.padding(14).frame(maxWidth: .infinity, alignment: .leading)
                .background(ShellStyle.accent.opacity(pressed ? 0.14 : hover ? 0.08 : 0.035), in: RoundedRectangle(cornerRadius: 10))
                .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(ShellStyle.accent.opacity(focused ? 0.8 : hover ? 0.3 : 0.1)))
                .contentShape(RoundedRectangle(cornerRadius: 10)).onHover { hover = $0 }
        }
    }
}
struct SidebarLabel: View {
    let page: Page
    var english: Bool
    @State private var hover = false
    var body: some View {
        Label { Text(english ? page.en : page.ru).font(.system(size: 13, weight: .medium)) }
        icon: { Image(systemName: page.icon).font(.system(size: 14)).frame(width: 20) }
            .padding(.vertical, 5).frame(maxWidth: .infinity, alignment: .leading)
            .background(hover ? Color.primary.opacity(0.035) : .clear, in: RoundedRectangle(cornerRadius: 6))
            .contentShape(Rectangle()).onHover { hover = $0 }
    }
}

struct ShellCardButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        Surface(label: configuration.label, pressed: configuration.isPressed)
    }
    private struct Surface<Label: View>: View {
        var label: Label
        var pressed: Bool
        @State private var hover = false
        @Environment(\.isFocused) private var focused
        var body: some View {
            label.overlay(RoundedRectangle(cornerRadius: ShellStyle.radius).strokeBorder(ShellStyle.accent.opacity(focused ? 0.8 : hover ? 0.45 : 0), lineWidth: focused ? 2 : 1))
                .opacity(pressed ? 0.8 : 1).contentShape(RoundedRectangle(cornerRadius: ShellStyle.radius))
                .onHover { hover = $0 }
        }
    }
}

@MainActor final class DownloadState: ObservableObject {
    enum Phase { case preparing, downloading, importing, completed, failed, cancelled }
    @Published var phase = Phase.preparing
    @Published var visible = false
    @Published var name = ""
    @Published var fraction: Double?
    @Published var detail = ""
    @Published var speed = ""
    private var dismissal: Task<Void, Never>?
    func begin(_ name: String) {
        dismissal?.cancel(); self.name = name; fraction = nil; detail = ""; speed = ""
        phase = .preparing; visible = true
    }
    func update(_ snapshot: DownloadOutput.Snapshot) {
        guard phase == .preparing || phase == .downloading else { return }
        if let value = snapshot.fraction, fraction != value { fraction = value; phase = .downloading }
        if !snapshot.detail.isEmpty, detail != snapshot.detail { detail = snapshot.detail; phase = .downloading }
        if !snapshot.speed.isEmpty, speed != snapshot.speed { speed = snapshot.speed }
    }
    func finish(_ phase: Phase) {
        self.phase = phase
        dismissal = Task {
            do { try await Task.sleep(for: .seconds(4)) } catch { return }
            visible = false
        }
    }
}

struct DownloadPanel: View {
    @ObservedObject var state: DownloadState
    let english: Bool
    var busy = false
    let cancel: () -> Void
    private var active: Bool { state.phase == .preparing || state.phase == .downloading || state.phase == .importing }
    private var title: String {
        switch state.phase {
        case .preparing: return english ? "Preparing…" : "Подготовка…"
        case .downloading: return english ? "Downloading IPA" : "Загрузка IPA"
        case .importing: return english ? "Importing into library…" : "Импорт в библиотеку…"
        case .completed: return english ? "Download completed" : "Загрузка завершена"
        case .failed: return english ? "Download failed. Retry from the app list." : "Ошибка загрузки. Повторите из списка приложений."
        case .cancelled: return english ? "Download cancelled" : "Загрузка отменена"
        }
    }
    var body: some View {
        if state.visible {
            VStack(alignment: .leading, spacing: 7) {
                Divider()
                HStack {
                    Text(state.name).font(.callout.weight(.semibold)).lineLimit(1)
                    Text(title).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                    Spacer()
                    if active { Button(english ? "Cancel" : "Отменить", action: cancel).controlSize(.small) }
                    else { Button(english ? "Dismiss" : "Закрыть") { state.visible = false }.controlSize(.small) }
                }
                HStack {
                    if let fraction = state.fraction { ProgressView(value: fraction); Text(fraction, format: .percent.precision(.fractionLength(0))).monospacedDigit().frame(width: 45) }
                    else { ProgressView().controlSize(.small); Spacer() }
                }.frame(height: 16)
                HStack { Text(state.detail); Spacer(); Text(state.speed) }.font(.caption).foregroundStyle(.secondary).monospacedDigit().frame(height: 15)
            }.padding(.horizontal, 20).padding(.bottom, 12).frame(height: 108)
        } else if busy {
            HStack { ProgressView().controlSize(.small); Text(english ? "Operation in progress" : "Выполняется операция").font(.caption); Spacer(); Button(english ? "Cancel" : "Отмена", action: cancel).controlSize(.small) }.padding(12)
        }
    }
}

struct InstallationPanel: View {
    @ObservedObject var state: InstallationState
    var english: Bool
    var cancel: () -> Void
    private var title: String {
        switch state.phase {
        case .preparing: return english ? "Preparing" : "Подготовка"
        case .installing: return english ? "Installing" : "Установка"
        case .completed: return english ? "Installation completed" : "Установка завершена"
        case .failed: return english ? "Installation failed" : "Ошибка установки"
        case .cancelled: return english ? "Installation cancelled" : "Установка отменена"
        }
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            Divider()
            HStack {
                Text(state.app).font(.callout.weight(.semibold)).lineLimit(1)
                Text(state.device).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                Spacer()
                if state.active { Button(english ? "Cancel" : "Отменить", action: cancel).controlSize(.small) }
                else { Button(english ? "Dismiss" : "Закрыть") { state.visible = false }.controlSize(.small) }
            }
            HStack {
                if state.active {
                    if let fraction = state.fraction { ProgressView(value: fraction); Text(fraction, format: .percent.precision(.fractionLength(0))).monospacedDigit().frame(width: 45) }
                    else { ProgressView().controlSize(.small); Spacer() }
                } else {
                    Image(systemName: state.phase == .completed ? "checkmark.circle" : "exclamationmark.circle")
                    Spacer()
                }
            }.frame(height: 16)
            Text(title).font(.caption).foregroundStyle(.secondary).frame(height: 15)
        }.padding(.horizontal, 20).padding(.bottom, 12).frame(height: 108)
            .accessibilityElement(children: .contain)
    }
}

/// Reserve the same detail-column height for all operation states. This stops
/// transient progress content changing NavigationSplitView's ideal height.
struct OperationPanel: View {
    @ObservedObject var installation: InstallationState
    let download: DownloadState
    var english: Bool
    var busy: Bool
    var cancel: () -> Void
    var body: some View {
        ZStack(alignment: .bottom) {
            if installation.visible {
                InstallationPanel(state: installation, english: english, cancel: cancel)
            } else {
                DownloadPanel(state: download, english: english, busy: busy, cancel: cancel)
            }
        }.frame(height: 108, alignment: .bottom)
    }
}
