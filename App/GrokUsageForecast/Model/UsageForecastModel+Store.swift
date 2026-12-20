import Foundation
import GrokUsageForecast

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
            preferences.cycleVerified = true
            lastUpdated = snapshot.recordedAt
            persistHistory()
        } else if let current = cycle, current.reset > date {
            // A live percent with no new reset must not wipe a cycle that is still open.
            lastUpdated = snapshot.recordedAt
            snapshots.append(snapshot)
            snapshots = snapshots.filter { $0.recordedAt >= current.start }
            persistSnapshots()
        } else {
            cycle = nil
            preferences.cycleStart = nil
            preferences.cycleReset = nil
            preferences.cycleVerified = false
            lastUpdated = snapshot.recordedAt
            snapshots.append(snapshot)
            if let retained = lastRealCycle {
                snapshots = snapshots.filter { $0.recordedAt >= retained.start }
            }
            persistSnapshots()
        }
        recompute(now: date)
        coordinator.recordSuccess()
    }

    /// Nil when the payload has no billing window and no weekly reset inside 7 days.
    func resolvedCycle(_ dashboard: ParsedDashboard, now: Date) -> CycleWindow? {
        guard let live = CycleWindow.resolve(start: dashboard.cycleStart, reset: dashboard.cycleReset, now: now) else {
            return nil
        }
        return SavedCycleRestore.preferred(saved: cycle, live: live, now: now)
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
        defer { publishWidgetSnapshot(now: now) }
        guard isSignedIn else {
            forecast = nil
            sparkSamples = []
            return
        }
        guard let cycle else {
            forecast = nil
            sparkSamples = latestSparkline()
            return
        }
        let samples = snapshots
            .filter { $0.recordedAt >= cycle.start && $0.recordedAt <= cycle.reset }
            .sorted { $0.recordedAt < $1.recordedAt }
        sparkSamples = samples.map {
            SparkSample(recordedAt: $0.recordedAt, percent: Double($0.usagePercent))
        }
        guard !samples.isEmpty else {
            forecast = nil
            return
        }
        let next = ForecastEngine.forecast(snapshots: samples, cycle: cycle, now: now, history: archives)
        let current = Self.bandKey(next.band)
        if current == "likelyToRunOut", preferences.lastBand != "likelyToRunOut" {
            notifier.notifyLikelyToRunOut(runOutAt: next.runOutAt)
        }
        preferences.lastBand = current
        forecast = next
    }

    private func latestSparkline() -> [SparkSample] {
        guard let latest = snapshots.max(by: { $0.recordedAt < $1.recordedAt }) else { return [] }
        return [
            SparkSample(recordedAt: latest.recordedAt, percent: latest.usagePercent)
        ]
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
