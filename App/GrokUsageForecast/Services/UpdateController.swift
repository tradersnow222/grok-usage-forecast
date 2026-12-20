import Combine
import Foundation
import GrokUsageForecast
import Sparkle

// User rule: Sparkle stays in the app target. Gentle reminders keep a menu bar app from stealing focus.
@MainActor
final class UpdateController: NSObject, ObservableObject, SPUStandardUserDriverDelegate {
    @Published private(set) var updateAvailable = false
    @Published private(set) var availableVersion: String?
    @Published private(set) var canCheckForUpdates = false
    @Published private(set) var automaticallyInstallsUpdates = false
    let isUpdaterEnabled: Bool

    private var updaterController: SPUStandardUpdaterController!
    private var cancellables: Set<AnyCancellable> = []

    var supportsGentleScheduledUpdateReminders: Bool { true }

    override init() {
        let feedURL = Bundle.main.object(forInfoDictionaryKey: "SUFeedURL") as? String
        let publicEDKey = Bundle.main.object(forInfoDictionaryKey: "SUPublicEDKey") as? String
        isUpdaterEnabled = UpdateConfiguration.shouldStartUpdater(feedURL: feedURL, publicEDKey: publicEDKey)
        super.init()
        // startingUpdater stays false until the public key is present, so unsigned builds never show a Sparkle error alert.
        updaterController = SPUStandardUpdaterController(
            startingUpdater: isUpdaterEnabled,
            updaterDelegate: nil,
            userDriverDelegate: self
        )
        bindUpdaterState()
        if isUpdaterEnabled {
            refreshPublishedState()
        } else {
            updaterController.updater.automaticallyChecksForUpdates = false
            updaterController.updater.automaticallyDownloadsUpdates = false
        }
    }

    func checkForUpdates() {
        guard isUpdaterEnabled else { return }
        updaterController.checkForUpdates(nil)
    }

    func setAutomaticallyInstallsUpdates(_ enabled: Bool) {
        guard isUpdaterEnabled else {
            automaticallyInstallsUpdates = false
            return
        }
        if enabled {
            updaterController.updater.automaticallyChecksForUpdates = true
        }
        updaterController.updater.automaticallyDownloadsUpdates = enabled
        automaticallyInstallsUpdates = enabled
    }

    func standardUserDriverShouldHandleShowingScheduledUpdate(
        _ update: SUAppcastItem,
        andInImmediateFocus immediateFocus: Bool
    ) -> Bool {
        false
    }

    func standardUserDriverWillHandleShowingUpdate(
        _ handleShowingUpdate: Bool,
        forUpdate update: SUAppcastItem,
        state: SPUUserUpdateState
    ) {
        guard !handleShowingUpdate else { return }
        availableVersion = update.displayVersionString
        updateAvailable = true
    }

    func standardUserDriverDidReceiveUserAttention(forUpdate update: SUAppcastItem) {
        clearAvailableUpdate()
    }

    func standardUserDriverWillFinishUpdateSession() {
        clearAvailableUpdate()
    }

    private func bindUpdaterState() {
        updaterController.updater.publisher(for: \.canCheckForUpdates)
            .receive(on: RunLoop.main)
            .sink { [weak self] value in
                self?.canCheckForUpdates = value
            }
            .store(in: &cancellables)

        updaterController.updater.publisher(for: \.automaticallyDownloadsUpdates)
            .receive(on: RunLoop.main)
            .sink { [weak self] value in
                self?.automaticallyInstallsUpdates = value
            }
            .store(in: &cancellables)
    }

    private func refreshPublishedState() {
        canCheckForUpdates = updaterController.updater.canCheckForUpdates
        automaticallyInstallsUpdates = updaterController.updater.automaticallyDownloadsUpdates
    }

    private func clearAvailableUpdate() {
        updateAvailable = false
        availableVersion = nil
    }
}
