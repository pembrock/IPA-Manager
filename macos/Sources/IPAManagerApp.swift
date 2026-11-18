import SwiftUI
@main struct IPAManagerApp: App {
    @StateObject private var model = AppModel()
    @StateObject private var updates = UpdateService()
    var body: some Scene {
        WindowGroup { ContentView().environmentObject(model).environmentObject(updates)
            .onAppear { updates.attach(model) } }
        .commands { CommandGroup(replacing: .newItem) {} }
    }
}
