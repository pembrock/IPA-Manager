import Foundation
@main struct InstallationChecks {
    @MainActor static func main() {
        let state = InstallationState()
        state.begin(app: "Notes", device: "Test iPhone")
        precondition(state.visible && state.active && state.phase == .preparing && state.fraction == nil)
        state.update(.init(installing: true, fraction: 0.42))
        precondition(state.phase == .installing && state.fraction == 0.42)
        state.finish(.failed, error: "Exit 128: device error")
        precondition(!state.active && state.visible && state.failure.contains("128"))
        state.update(.init(installing: true, fraction: 0.9))
        precondition(state.phase == .failed && state.fraction == nil)
        state.begin(app: "Retry", device: "Other")
        precondition(state.failure.isEmpty && state.fraction == nil)
        state.finish(.completed)
        precondition(state.visible && !state.active && state.phase == .completed)
        state.finish(.cancelled)
        precondition(!state.active && state.phase == .cancelled)
        print("PASS: immediate installation presentation, real progress, errors, retry reset, completion and cancellation")
    }
}
