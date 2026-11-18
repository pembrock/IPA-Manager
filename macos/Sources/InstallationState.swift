import SwiftUI

@MainActor final class InstallationState: ObservableObject {
    enum Phase { case preparing, installing, completed, failed, cancelled }
    @Published private(set) var phase = Phase.preparing
    @Published var visible = false
    @Published private(set) var app = ""
    @Published private(set) var device = ""
    @Published private(set) var fraction: Double?
    @Published private(set) var failure = ""
    var active: Bool { phase == .preparing || phase == .installing }
    func begin(app: String, device: String) {
        self.app = app; self.device = device; phase = .preparing; fraction = nil; failure = ""; visible = true
    }
    func update(_ snapshot: InstallationOutput.Snapshot) {
        guard active else { return }
        if snapshot.installing && phase != .installing { phase = .installing }
        if fraction != snapshot.fraction { fraction = snapshot.fraction }
    }
    func finish(_ phase: Phase, error: String = "") {
        self.phase = phase; failure = error; fraction = nil
    }
}

