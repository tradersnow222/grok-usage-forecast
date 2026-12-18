import Foundation
import GrokUsageForecast
#if canImport(WidgetKit)
import WidgetKit
#endif

extension UsageForecastModel {
    func applyParsed(_ dashboard: ParsedDashboard, at date: Date) {
        isRefreshing = false
        isSignedIn = true
        preferences.isSignedIn = true
        let snapshot = UsageSnapshot(recordedAt: date, usagePercent: dashboard.usagePercent)
        let window = resolvedCycle(dashboard, now: date)
        if let window {
            let updated = SnapshotHistory.transition(
                snapshots: snapshots,
                archives: archives,
                from: lastRealCycle,
                to: window,
                appending: snapshot
            )
            snapshots = updated.snapshots
            archives = updated.archives
            cycle = window
            lastRealCycle = window
            preferences.cycleStart = window.start
            preferences.cycleReset = window.reset
            lastUpdated = snapshot.recordedAt
            persistHistory()
        } else {
            cycle = nil
            lastUpdated = snapshot.recordedAt
            if let retained = lastRealCycle {
                snapshots.append(snapshot)
                snapshots = snapshots.filter { $0.recordedAt >= retained.start }
                persistSnapshots()
            }
        }
        recompute(now: date)
        coordinator.recordSuccess()
    }

    /// Nil when the payload has no billing window and no weekly reset inside 7 days.
    func resolvedCycle(_ dashboard: ParsedDashboard, now: Date) -> CycleWindow? {
        CycleWindow.resolve(start: dashboard.cycleStart, reset: dashboard.cycleReset, now: now)
    }

    func loadSnapshots() {
        do {
            snapshots = try store.loadSnapshots()
            lastUpdated = snapshots.map(\.recordedAt).max()
        } catch {
            snapshots = []
            logger.error("Could not load usage snapshots")
        }
        do {
            archives = try store.loadCycleArchives()
        } catch {
            archives = []
            logger.error("Could not load cycle history")
        }
    }

    private func persistHistory() {
        do {
            try store.saveSnapshots(snapshots)
            try store.saveCycleArchives(archives)
        } catch {
            logger.error("Could not save usage snapshots")
        }
    }

    private func persistSnapshots() {
        do {
            try store.saveSnapshots(snapshots)
        } catch {
            logger.error("Could not save usage snapshots")
        }
    }

    func recompute(now: Date) {
        guard isSignedIn, let cycle else {
            forecast = nil
            sparkSamples = []
            publishWidgetSnapshot()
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
            publishWidgetSnapshot()
            return
        }
        let next = ForecastEngine.forecast(snapshots: samples, cycle: cycle, now: now, history: archives)
        let current = Self.bandKey(next.band)
        if current == "likelyToRunOut", preferences.lastBand != "likelyToRunOut" {
            notifier.notifyLikelyToRunOut(runOutAt: next.runOutAt)
        }
        preferences.lastBand = current
        forecast = next
        publishWidgetSnapshot()
    }

    /// Point engine outputs at `WidgetForecastSnapshot.make` when that slice lands.
    /// Until then, percent left is derived from percent used inside `make`.
    func publishWidgetSnapshot() {
        let snapshot: WidgetForecastSnapshot
        if let forecast {
            snapshot = WidgetForecastSnapshot.make(
                isSignedIn: isSignedIn,
                percentUsed: forecast.usagePercent,
                projectedEndPercent: forecast.projectedPercentAtReset,
                runOutText: forecast.runOutAt == nil ? nil : forecast.heroTitle,
                resetText: forecast.resetCountdownText,
                cycleKnown: cycle != nil,
                paceBand: WidgetForecastSnapshot.paceBandToken(forecast.band),
                sparkline: sparkSamples.map(\.percent),
                updatedAt: lastUpdated
            )
        } else {
            snapshot = WidgetForecastSnapshot.make(
                isSignedIn: isSignedIn,
                percentUsed: nil,
                cycleKnown: cycle != nil,
                sparkline: sparkSamples.map(\.percent),
                updatedAt: isSignedIn ? lastUpdated : nil
            )
        }
        do {
            try WidgetSnapshotFile.writeFromHost(snapshot, applicationSupportURL: SupportDirectory.url)
        } catch {
            logger.error("Could not write widget snapshot")
        }
        #if canImport(WidgetKit)
        WidgetCenter.shared.reloadAllTimelines()
        #endif
    }

    static func bandKey(_ band: PaceBand) -> String {
        switch band {
        case .onTrack:
            return "onTrack"
        case .tightPace:
            return "tightPace"
        case .likelyToRunOut:
            return "likelyToRunOut"
        }
    }

    static func percentText(_ value: Double) -> String {
        let rounded = value.rounded()
        if abs(value - rounded) < 0.05 {
            return "\(Int(rounded))%"
        }
        return "\(value.formatted(.number.precision(.fractionLength(1))))%"
    }
}
