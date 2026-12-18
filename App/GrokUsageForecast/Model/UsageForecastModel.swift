import Combine
import Foundation
import GrokUsageForecast
import OSLog

// User rule: MVVM, with this file kept under 300 lines. Views stay separate.
final class UsageForecastModel: ObservableObject, DashboardSessionDelegate {
    @Published internal(set) var forecast: Forecast?
    @Published internal(set) var isSignedIn: Bool
    @Published internal(set) var isRefreshing = false
    @Published internal(set) var isBackingOff = false
    @Published internal(set) var lastUpdated: Date?
    @Published internal(set) var sparkSamples: [SparkSample] = []
    @Published private(set) var intervalRaw: Int
    @Published private(set) var prefersCompact: Bool
    @Published private(set) var burnRateMode: BurnRateDisplayMode
    @Published private(set) var diagnostic = UsageLoadDiagnostic()

    var preferences: AppPreferences
    var store: SnapshotStore
    var snapshots: [UsageSnapshot] = []
    var archives: [CycleArchive] = []
    var cycle: CycleWindow?
    var lastRealCycle: CycleWindow?
    let coordinator: RefreshCoordinator
    private let session: DashboardSession
    private let presenter = SignInPresenter()
    let notifier = RunOutNotifier()
    let logger = Logger(subsystem: "grok-usage-forecast", category: "forecast")
    private var acceptsDashboard = true

    init() {
        let preferences = AppPreferences()
        self.preferences = preferences
        intervalRaw = preferences.intervalRaw
        prefersCompact = preferences.prefersCompact
        burnRateMode = preferences.burnRateMode
        isSignedIn = preferences.isSignedIn
        try? FileManager.default.createDirectory(
            at: SupportDirectory.url,
            withIntermediateDirectories: true
        )
        store = SnapshotStore(directoryURL: SupportDirectory.url)
        let interval = RefreshInterval(rawValue: preferences.intervalRaw)
            ?? RefreshInterval(rawValue: 300)!
        coordinator = RefreshCoordinator(interval: interval)
        session = DashboardSession()
        wireServices()
    }

    var menuText: String {
        guard isSignedIn, let usagePercentValue else { return "Usage" }
        if prefersCompact {
            return ForecastDisplay.compactMenuLabel(usagePercentValue)
        }
        return fullMenuLabel
    }

    var tooltip: String {
        guard isSignedIn else { return AppBranding.displayName }
        guard usagePercentValue != nil else { return AppBranding.displayName }
        return "\(AppBranding.displayName). \(fullMenuLabel)"
    }

    private var fullMenuLabel: String {
        guard let usage = usagePercentValue else { return "Usage" }
        guard let forecast else {
            return ForecastDisplay.wholeUsedText(usage)
        }
        return MenuBarCopy.menuLabel(
            usagePercent: forecast.usagePercent,
            band: forecast.band,
            runOutAt: forecast.runOutAt,
            now: Date(),
            burnPerDay: forecast.dailyBurnPercent,
            burnReady: forecast.burnReady,
            mode: burnRateMode
        )
    }

    var paceBand: PaceBand? {
        guard isSignedIn else { return nil }
        return forecast?.band
    }

    var heroPercentText: String? {
        guard isSignedIn, let forecast else { return nil }
        return Self.percentText(Double(forecast.usagePercent))
    }

    var widgetStatusLine: String {
        if !isSignedIn { return "Sign in to load usage." }
        return diagnostic.statusLine
    }

    var debugText: String { diagnostic.debugText() }

    func signIn() {
        acceptsDashboard = true
        presenter.show()
        beginLoad(manual: true)
    }

    func signOut() {
        acceptsDashboard = false
        isRefreshing = false
        isBackingOff = false
        session.closePopups()
        session.clearDataStore { }
        presenter.close()
        isSignedIn = false
        preferences.isSignedIn = false
        preferences.eTag = nil
        preferences.lastModified = nil
        preferences.resolvedDashboardURL = nil
        coordinator.restoreValidators(eTag: nil, lastModified: nil)
        coordinator.stop()
        forecast = nil
        sparkSamples = []
        diagnostic = UsageLoadDiagnostic()
        publishWidgetSnapshot(now: Date())
    }

    func refresh() {
        guard acceptsDashboard, isSignedIn, !isRefreshing else { return }
        beginLoad(manual: false)
    }

    func refreshNow() {
        guard acceptsDashboard, isSignedIn else { return }
        coordinator.prepareManualRefresh()
        beginLoad(manual: true)
    }

    func setIntervalRaw(_ raw: Int) {
        guard [60, 120, 300, 900].contains(raw), let interval = RefreshInterval(rawValue: raw) else {
            return
        }
        intervalRaw = raw
        preferences.intervalRaw = raw
        coordinator.replaceInterval(interval)
    }

    func setPrefersCompact(_ value: Bool) {
        prefersCompact = value
        preferences.prefersCompact = value
    }

    func setBurnRateMode(_ mode: BurnRateDisplayMode) {
        burnRateMode = mode
        preferences.burnRateMode = mode
        publishWidgetSnapshot(now: Date())
    }

    func exportPayload() -> Data? {
        do {
            return try store.exportJSON()
        } catch {
            logger.error("Could not export usage")
            return nil
        }
    }

    func dashboardSessionDidResolveDashboard(_ url: URL) {
        guard acceptsDashboard else { return }
        preferences.resolvedDashboardURL = url
    }

    func dashboardSessionDidReachDashboard() {
        guard acceptsDashboard, !isSignedIn else { return }
        isSignedIn = true
        preferences.isSignedIn = true
        recompute(now: Date())
    }

    func dashboardSessionDidParse(_ dashboard: ParsedDashboard, at date: Date) {
        guard acceptsDashboard else { return }
        applyParsed(dashboard, at: date)
        presenter.close()
    }

    func dashboardSessionDidFail(_ failure: DashboardLoadFailure) {
        guard acceptsDashboard else { return }
        isRefreshing = false
        switch failure {
        case .rateLimited:
            coordinator.recordRateLimited()
        case .server:
            coordinator.recordServerError()
        case .other:
            guard isSignedIn else { return }
            coordinator.recordFailure()
        }
    }

    func dashboardSessionDidStall() {
        guard acceptsDashboard else { return }
        isRefreshing = false
        guard isSignedIn else { return }
        coordinator.recordFailure()
    }

    func dashboardSessionDidUpdateValidators(eTag: String?, lastModified: String?) {
        guard acceptsDashboard else { return }
        coordinator.updateValidators(eTag: eTag, lastModified: lastModified)
        if let eTag {
            preferences.eTag = eTag
        }
        if let lastModified {
            preferences.lastModified = lastModified
        }
    }

    func dashboardSessionDidUpdateDiagnostic(_ diagnostic: UsageLoadDiagnostic) {
        self.diagnostic = diagnostic
        logDiagnostic()
    }

    private func wireServices() {
        session.delegate = self
        presenter.attach(session.webView)
        // Next turn: ordering a window here re-enters SwiftUI layout and aborts.
        presenter.schedulePark()
        presenter.onClose = { [weak self] in self?.session.closePopups() }
        coordinator.onFire = { [weak self] in
            self?.refresh()
        }
        coordinator.onPhaseChange = { [weak self] phase in
            if case .backingOff = phase {
                self?.isBackingOff = true
            } else {
                self?.isBackingOff = false
            }
        }
        coordinator.restoreValidators(eTag: preferences.eTag, lastModified: preferences.lastModified)
        coordinator.startNetworkWatch()
        loadSnapshots()
        // v1.0.0 saved a fabricated UTC month-end cycle. Only restore a cycle this version verified.
        if let window = SavedCycleRestore.restored(
            verified: preferences.cycleVerified,
            start: preferences.cycleStart,
            reset: preferences.cycleReset,
            now: Date()
        ) {
            cycle = window
            lastRealCycle = window
        } else {
            preferences.cycleStart = nil
            preferences.cycleReset = nil
            preferences.cycleVerified = false
        }
        if isSignedIn {
            recompute(now: Date())
            // After park. session.load publishes during this call, so it must not run inside init.
            DispatchQueue.main.async { [weak self] in
                self?.refresh()
            }
        } else {
            publishWidgetSnapshot(now: Date())
        }
    }

    private func beginLoad(manual: Bool) {
        let validators = RefreshPolicy.conditionalValidators(
            forecastLoaded: forecast != nil,
            isManual: manual,
            eTag: coordinator.eTag,
            lastModified: coordinator.lastModified
        )
        isRefreshing = true
        presenter.schedulePark()
        session.load(
            eTag: validators.eTag,
            lastModified: validators.lastModified,
            rememberedDashboard: preferences.resolvedDashboardURL
        )
    }

    private func logDiagnostic() {
        let outcome = diagnostic.outcome
        let path = diagnostic.urlPath
        let status = diagnostic.httpStatus ?? 0
        let payloads = diagnostic.payloadCount
        let domLength = diagnostic.domTextLength
        logger.notice(
            "usage outcome \(outcome, privacy: .public) http \(status, privacy: .public) path \(path, privacy: .public) payloads \(payloads, privacy: .public) dom \(domLength, privacy: .public)"
        )
    }
}
