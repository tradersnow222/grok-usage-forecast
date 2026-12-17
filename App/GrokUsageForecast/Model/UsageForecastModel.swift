import Combine
import Foundation
import GrokUsageForecast
import OSLog
import WebKit

// User rule: MVVM, with this file kept under 300 lines. Views stay separate.
final class UsageForecastModel: ObservableObject, DashboardSessionDelegate {
    @Published private(set) var forecast: Forecast?
    @Published private(set) var isSignedIn: Bool
    @Published private(set) var isRefreshing = false
    @Published private(set) var isBackingOff = false
    @Published private(set) var lastUpdated: Date?
    @Published private(set) var sparkSamples: [SparkSample] = []
    @Published private(set) var intervalRaw: Int
    @Published private(set) var prefersCompact: Bool

    private let preferences: AppPreferences
    private var store: SnapshotStore
    private var snapshots: [UsageSnapshot] = []
    private var cycle: CycleWindow?
    private let coordinator: RefreshCoordinator
    private let session: DashboardSession
    private let presenter = SignInPresenter()
    private let notifier = RunOutNotifier()
    private let logger = Logger(subsystem: "grok-usage-forecast", category: "forecast")
    private var acceptsDashboard = true

    init() {
        let preferences = AppPreferences()
        self.preferences = preferences
        intervalRaw = preferences.intervalRaw
        prefersCompact = preferences.prefersCompact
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

    func signIn() {
        acceptsDashboard = true
        presenter.show()
        beginLoad(eTag: nil, lastModified: nil)
    }

    func signOut() {
        acceptsDashboard = false
        isRefreshing = false
        isBackingOff = false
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
    }

    func refresh() {
        guard acceptsDashboard, isSignedIn, !isRefreshing else { return }
        beginLoad(eTag: coordinator.eTag, lastModified: coordinator.lastModified)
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
        isRefreshing = false
        isSignedIn = true
        preferences.isSignedIn = true
        if let cycleStart = dashboard.cycleStart, let cycleReset = dashboard.cycleReset {
            let window = CycleWindow(start: cycleStart, reset: cycleReset)
            cycle = window
            preferences.cycleStart = cycleStart
            preferences.cycleReset = cycleReset
            remember(
                UsageSnapshot(recordedAt: date, usagePercent: dashboard.usagePercent),
                cycle: window
            )
            recompute(now: date)
        } else if let cycle {
            remember(
                UsageSnapshot(recordedAt: date, usagePercent: dashboard.usagePercent),
                cycle: cycle
            )
            recompute(now: date)
        }
        coordinator.recordSuccess()
        presenter.close()
    }

    func dashboardSessionDidConfirmUnchanged() {
        guard acceptsDashboard else { return }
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

    private func wireServices() {
        session.delegate = self
        presenter.attach(session.webView)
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
        loadSnapshots()
        if let start = preferences.cycleStart, let reset = preferences.cycleReset {
            cycle = CycleWindow(start: start, reset: reset)
        }
        if isSignedIn {
            recompute(now: Date())
            refresh()
        }
    }

    private func beginLoad(eTag: String?, lastModified: String?) {
        isRefreshing = true
        session.load(eTag: eTag, lastModified: lastModified)
    }

    private func loadSnapshots() {
        do {
            snapshots = try store.loadSnapshots()
            lastUpdated = snapshots.map(\.recordedAt).max()
        } catch {
            snapshots = []
            logger.error("Could not load usage snapshots")
        }
    }

    private func remember(_ snapshot: UsageSnapshot, cycle: CycleWindow) {
        snapshots.append(snapshot)
        snapshots = snapshots.filter { $0.recordedAt >= cycle.start }
        lastUpdated = snapshot.recordedAt
        do {
            try store.saveSnapshots(snapshots)
        } catch {
            logger.error("Could not save usage snapshots")
        }
    }

    private func recompute(now: Date) {
        guard isSignedIn, let cycle else {
            forecast = nil
            sparkSamples = []
            return
        }
        let samples = snapshots
            .filter { $0.recordedAt >= cycle.start && $0.recordedAt <= cycle.reset }
            .sorted { $0.recordedAt < $1.recordedAt }
        sparkSamples = samples.map {
            SparkSample(id: $0.recordedAt.timeIntervalSinceReferenceDate, percent: Double($0.usagePercent))
        }
        guard !samples.isEmpty else {
            forecast = nil
            return
        }
        let next = ForecastEngine.forecast(snapshots: samples, cycle: cycle, now: now)
        let current = Self.bandKey(next.band)
        if current == "likelyToRunOut", preferences.lastBand != "likelyToRunOut" {
            notifier.notifyLikelyToRunOut(runOutAt: next.runOutAt)
        }
        preferences.lastBand = current
        forecast = next
    }

    private static func bandKey(_ band: PaceBand) -> String {
        switch band {
        case .onTrack:
            return "onTrack"
        case .tightPace:
            return "tightPace"
        case .likelyToRunOut:
            return "likelyToRunOut"
        }
    }

    private static func percentText(_ value: Double) -> String {
        let rounded = value.rounded()
        if abs(value - rounded) < 0.05 {
            return "\(Int(rounded))%"
        }
        return "\(value.formatted(.number.precision(.fractionLength(1))))%"
    }
}
