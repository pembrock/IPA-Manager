import SwiftUI

/// Fills only the space proposed by its content pane. The scroll container
/// keeps actions reachable when that space is shorter than the message.
struct EmptyStateView: View {
    struct Action {
        var title: String
        var disabled = false
        var perform: () -> Void
    }
    var symbol: String
    var title: String
    var message: String
    var primaryAction: Action? = nil
    var secondaryAction: Action? = nil
    var isLoading = false

    var body: some View {
        GeometryReader { geometry in
            ScrollView {
                VStack(spacing: 14) {
                    Image(systemName: symbol).font(.system(size: 36, weight: .light))
                        .foregroundStyle(ShellStyle.accent).accessibilityHidden(true)
                    Text(title).font(.system(size: 20, weight: .semibold)).accessibilityAddTraits(.isHeader)
                    Text(message).font(.callout).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    if isLoading { ProgressView().controlSize(.small).padding(.top, 4) }
                    if primaryAction != nil || secondaryAction != nil {
                        VStack(spacing: 10) {
                            if let action = primaryAction {
                                Button(action.title, action: action.perform).buttonStyle(.borderedProminent)
                                    .controlSize(.large).disabled(action.disabled).focusable(!action.disabled)
                                    .onKeyPress(keys: [.space, .return], phases: .down) { _ in
                                        guard !action.disabled else { return .ignored }
                                        action.perform(); return .handled
                                    }
                                    .accessibilityIdentifier("emptyState.primaryAction")
                            }
                            if let action = secondaryAction {
                                Button(action.title, action: action.perform).buttonStyle(.link)
                                    .disabled(action.disabled).focusable(!action.disabled)
                                    .onKeyPress(keys: [.space, .return], phases: .down) { _ in
                                        guard !action.disabled else { return .ignored }
                                        action.perform(); return .handled
                                    }
                            }
                        }.padding(.top, 6)
                    }
                }
                .multilineTextAlignment(.center).frame(maxWidth: 420).padding(24)
                .frame(maxWidth: .infinity, minHeight: geometry.size.height)
            }.frame(width: geometry.size.width, height: geometry.size.height)
        }.frame(maxWidth: .infinity, minHeight: 0, maxHeight: .infinity)
    }
}
