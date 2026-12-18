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
    @Published private(set) var showsDesktopWidget: Bool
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
    private let widget = DesktopWidgetController()
    let notifier = RunOutNotifier()
    let logger = Logger(subsystem: "grok-usage-forecast", category: "forecast")
    private var acceptsDashboard = true
    private var ignoredNotModified = false

    init() {
        let preferences = AppPreferences()
        self.preferences = preferences
        intervalRaw = preferences.intervalRaw
        prefersCompact = preferences.prefersCompact
        showsDesktopWidget = preferences.showsDesktopWidget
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
        guard isSignedIn, let forecast else { return "Usage" }
        return prefersCompact ? forecast.compactLabel : forecast.menuLabel
    }

    var tooltip: String {
        guard isSignedIn, let forecast else { return "Grok Usage Forecast" }
        let text = prefersCompact ? forecast.compactLabel : forecast.menuLabel
        return "Grok Usage Forecast. \(text)"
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

    var showsDiagnostic: Bool {
        guard isSignedIn else { return false }
        if forecast == nil { return true }
        if let status = diagnostic.httpStatus, status >= 400 { return true }
        let outcome = diagnostic.outcome.lowercased()
        return outcome.contains("no usage") || outcome.contains("error")
            || outcome.contains("fail") || outcome.contains("navigation")
    }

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
        coordinator.restoreValidators(eTag: nil, lastModified: nil)
        coordinator.stop()
        forecast = nil
        sparkSamples = []
        diagnostic = UsageLoadDiagnostic()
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

    func setShowsDesktopWidget(_ value: Bool) {
        showsDesktopWidget = value
        preferences.showsDesktopWidget = value
        widget.sync(visible: value, model: self)
    }

    func exportPayload() -> Data? {
        do {
            return try store.exportJSON()
        } catch {
            logger.error("Could not export usage")
            return nil
        }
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

    func dashboardSessionDidConfirmUnchanged() {
        guard acceptsDashboard else { return }
        if !RefreshPolicy.acceptsNotModified(forecastLoaded: forecast != nil), !ignoredNotModified {
            ignoredNotModified = true
            diagnostic = diagnostic.withOutcome("HTTP 304 with no forecast. Reloading.")
            logDiagnostic()
            session.load(eTag: nil, lastModified: nil)
            return
        }
        isRefreshing = false
        coordinator.recordSuccess()
        recompute(now: Date())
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
        if let start = preferences.cycleStart, let reset = preferences.cycleReset, reset > start {
            let window = CycleWindow(start: start, reset: reset)
            cycle = window
            lastRealCycle = window
        }
        if isSignedIn {
            recompute(now: Date())
            refresh()
        }
        widget.sync(visible: showsDesktopWidget, model: self)
    }

    private func beginLoad(manual: Bool) {
        let validators = RefreshPolicy.conditionalValidators(
            forecastLoaded: forecast != nil,
            isManual: manual,
            eTag: coordinator.eTag,
            lastModified: coordinator.lastModified
        )
        ignoredNotModified = false
        isRefreshing = true
        session.load(eTag: validators.eTag, lastModified: validators.lastModified)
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
