import AppKit
import Combine
import Sparkle

/// Sparkle owns downloading, Ed25519 verification, installation and relaunch.
@MainActor final class UpdateService: NSObject, ObservableObject, SPUUpdaterDelegate {
    @Published private(set) var canCheck = false
    @Published private(set) var configured = false
    private var controller: SPUStandardUpdaterController!
    private weak var model: AppModel?
    private var observations: Set<AnyCancellable> = []
    private var pendingRelaunch: (() -> Void)?

    override init() {
        super.init()
        controller = SPUStandardUpdaterController(startingUpdater: false, updaterDelegate: self, userDriverDelegate: nil)
        let info = Bundle.main.infoDictionary ?? [:]
        if let raw = info["SUFeedURL"] as? String, let url = URL(string: raw),
           url.scheme == "https", url.host != nil,
           let key = info["SUPublicEDKey"] as? String, Data(base64Encoded: key)?.count == 32 {
            do {
                try controller.updater.start()
                configured = true
                // Restore scheduled checks for installations that used the old toggle.
                if !controller.updater.automaticallyChecksForUpdates {
                    controller.updater.automaticallyChecksForUpdates = true
                }
            } catch { NSLog("Updater configuration error: %@", error.localizedDescription) }
        }
        controller.updater.publisher(for: \.canCheckForUpdates)
            .receive(on: RunLoop.main).sink { [weak self] in self?.canCheck = $0 }.store(in: &observations)
    }

    func attach(_ model: AppModel) {
        guard self.model == nil else { return }
        self.model = model
        model.$busy.removeDuplicates().receive(on: RunLoop.main).sink { [weak self] busy in
            guard let self, !busy, let resume = self.pendingRelaunch else { return }
            self.pendingRelaunch = nil
            model.save()
            resume()
        }.store(in: &observations)
    }
    func check() { guard configured, canCheck, model?.busy != true else { return }; controller.checkForUpdates(nil) }
    func updater(_ updater: SPUUpdater, mayPerform updateCheck: SPUUpdateCheck) throws {
        if model?.busy == true { throw operationError() }
        let values = try Bundle.main.bundleURL.resourceValues(forKeys: [.volumeIsReadOnlyKey])
        if values.volumeIsReadOnly == true {
            throw NSError(domain: "IPAManager.Update", code: 2, userInfo: [NSLocalizedDescriptionKey: model?.t("Сначала скопируйте IPA Manager в Applications.", "Copy IPA Manager to Applications first.") ?? "Copy IPA Manager to Applications first."])
        }
    }
    func updater(_ updater: SPUUpdater, shouldProceedWithUpdate item: SUAppcastItem, updateCheck: SPUUpdateCheck) throws {
        if model?.busy == true { throw operationError() }
        guard item.fileURL?.scheme == "https" else {
            throw NSError(domain: "IPAManager.Update", code: 3, userInfo: [NSLocalizedDescriptionKey: "Update downloads require HTTPS."])
        }
    }
    func updater(_ updater: SPUUpdater, shouldPostponeRelaunchForUpdate item: SUAppcastItem, untilInvokingBlock installHandler: @escaping () -> Void) -> Bool {
        guard model?.busy == true else { model?.save(); return false }
        pendingRelaunch = installHandler
        return true
    }
    func updaterWillRelaunchApplication(_ updater: SPUUpdater) { model?.save() }
    private func operationError() -> NSError {
        NSError(domain: "IPAManager.Update", code: 1, userInfo: [NSLocalizedDescriptionKey: model?.t("Дождитесь завершения текущей операции.", "Wait for the current operation to finish.") ?? "Wait for the current operation to finish."])
    }
}
