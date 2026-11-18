import SwiftUI
import AppKit

extension AppAppearance {
    var nativeAppearance: NSAppearance? {
        switch self {
        case .system: return nil
        case .light: return NSAppearance(named: .aqua)
        case .dark: return NSAppearance(named: .darkAqua)
        }
    }
    @MainActor func apply(to application: NSApplication) {
        // One application-level override. System removes it and leaves AppKit
        // and SwiftUI to inherit live OS changes; no manual theme detection.
        application.appearance = nativeAppearance
    }
}

struct ApplicationAppearance: ViewModifier {
    let choice: AppAppearance
    func body(content: Content) -> some View {
        content.onAppear { choice.apply(to: .shared) }
            .onChange(of: choice) { _, value in value.apply(to: .shared) }
    }
}
