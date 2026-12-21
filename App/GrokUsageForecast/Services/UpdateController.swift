import Combine
import Foundation
import GrokUsageForecast
import Sparkle

// User rule: Sparkle stays in the app target. Gentle reminders keep a menu bar app from stealing focus.
@MainActor
final class UpdateController: NSObject, ObservableObject, SPUUpdaterDelegate, SPUStandardUserDriverDelegate {
    @Published private(set) var availableUpdateVersion: String?
    @Published private(set) var canCheckForUpdates = false
    @Published private(set) var automaticallyInstallsUpdates = false
    let isUpdaterEnabled: Bool

    private var updaterController: SPUStandardUpdaterController!
    private var cancellables: Set<AnyCancellable> = []
    private var backgroundCheckTimer: Timer?
    private var backgroundCheckInFlight = false
    private var lastBackgroundCheckAttempt: Date?

    var supportsGentleScheduledUpdateReminders: Bool { true }

    override init() {
        let feedURL = Bundle.main.object(forInfoDictionaryKey: "SUFeedURL") as? String
        let publicEDKey = Bundle.main.object(forInfoDictionaryKey: "SUPublicEDKey") as? String
        isUpdaterEnabled = UpdateConfiguration.shouldStartUpdater(feedURL: feedURL, publicEDKey: publicEDKey)
        super.init()
        // startingUpdater stays false until the public key is present, so unsigned builds never show a Sparkle error alert.
        updaterController = SPUStandardUpdaterController(
            startingUpdater: isUpdaterEnabled,
            updaterDelegate: self,
            userDriverDelegate: self
        )
        bindUpdaterState()
        if isUpdaterEnabled {
            configureFrequentChecks()
            refreshPublishedState()
            checkForUpdatesInBackgroundOnLaunch()
            syncBackgroundCheckTimer()
        } else {
            updaterController.updater.automaticallyChecksForUpdates = false
            updaterController.updater.automaticallyDownloadsUpdates = false
        }
    }

    func checkForUpdates() {
        guard isUpdaterEnabled else { return }
        updaterController.checkForUpdates(nil)
    }

    func installAvailableUpdate() {
        checkForUpdates()
    }

    deinit {
        backgroundCheckTimer?.invalidate()
    }

    func checkForUpdatesOnPopoverOpen() {
        checkForUpdatesInBackgroundIfEligible()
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
        syncBackgroundCheckTimer()
    }

    func updater(_ updater: SPUUpdater, didFindValidUpdate item: SUAppcastItem) {
        markAvailableUpdate(item)
    }

    func updaterDidNotFindUpdate(_ updater: SPUUpdater) {
        clearAvailableUpdate()
    }

    func updater(
        _ updater: SPUUpdater,
        didFinishUpdateCycleFor updateCheck: SPUUpdateCheck,
        error: Error?
    ) {
        backgroundCheckInFlight = false
        guard let error else { return }
        let nsError = error as NSError
        if nsError.domain == SUSparkleErrorDomain, nsError.code == Int(SUError.noUpdateError.rawValue) {
            clearAvailableUpdate()
        }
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
        markAvailableUpdate(update)
    }

    private func configureFrequentChecks() {
        // Sparkle 2 clamps scheduled checks to 1 hour. Persist 15 minutes so intent matches Info.plist.
        updaterController.updater.updateCheckInterval = UpdateCheckCadence.fifteenMinuteInterval
    }

    private func checkForUpdatesInBackgroundOnLaunch() {
        // canCheckForUpdates can still be false on the first turn after startUpdater.
        checkForUpdatesInBackgroundIfEligible(requireCanCheck: false)
    }

    private func checkForUpdatesInBackgroundIfEligible(requireCanCheck: Bool = true) {
        guard isUpdaterEnabled else { return }
        let updater = updaterController.updater
        let lastCheck = UpdateCheckCadence.latestCheckDate(
            updater.lastUpdateCheckDate,
            lastBackgroundCheckAttempt
        )
        let shouldStart = UpdateCheckCadence.shouldStartBackgroundCheck(
            automaticallyChecksForUpdates: updater.automaticallyChecksForUpdates,
            canCheckForUpdates: requireCanCheck ? updater.canCheckForUpdates : true,
            sessionInProgress: updater.sessionInProgress,
            checkInFlight: backgroundCheckInFlight,
            lastCheckDate: lastCheck,
            now: Date()
        )
        guard shouldStart else { return }
        backgroundCheckInFlight = true
        lastBackgroundCheckAttempt = Date()
        updater.checkForUpdatesInBackground()
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            if !self.updaterController.updater.sessionInProgress {
                self.backgroundCheckInFlight = false
            }
        }
    }

    private func syncBackgroundCheckTimer() {
        backgroundCheckTimer?.invalidate()
        backgroundCheckTimer = nil
        guard isUpdaterEnabled else { return }
        guard updaterController.updater.automaticallyChecksForUpdates else { return }
        let timer = Timer(
            timeInterval: UpdateCheckCadence.fifteenMinuteInterval,
            repeats: true
        ) { [weak self] _ in
            Task { @MainActor in
                self?.checkForUpdatesInBackgroundIfEligible()
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        backgroundCheckTimer = timer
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

        updaterController.updater.publisher(for: \.automaticallyChecksForUpdates)
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                self?.syncBackgroundCheckTimer()
            }
            .store(in: &cancellables)
    }

    private func refreshPublishedState() {
        canCheckForUpdates = updaterController.updater.canCheckForUpdates
        automaticallyInstallsUpdates = updaterController.updater.automaticallyDownloadsUpdates
    }

    private func markAvailableUpdate(_ item: SUAppcastItem) {
        let display = item.displayVersionString.trimmingCharacters(in: .whitespacesAndNewlines)
        if !display.isEmpty {
            availableUpdateVersion = display
            return
        }
        let version = item.versionString.trimmingCharacters(in: .whitespacesAndNewlines)
        availableUpdateVersion = version.isEmpty ? nil : version
    }

    private func clearAvailableUpdate() {
        availableUpdateVersion = nil
    }
}
