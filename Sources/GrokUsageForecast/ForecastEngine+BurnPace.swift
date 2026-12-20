import Foundation

extension ForecastEngine {
    /// Floor for cycle-to-date division so a just-started cycle cannot explode.
    static let minimumElapsedForBurn: TimeInterval = 60

    /// Live burn for display. Cycle-to-date while samples warm up, then the recent window.
    static func liveDailyBurn(
        samples: [UsageSnapshot],
        usagePercent: Double,
        elapsed: TimeInterval,
        now: Date
    ) -> Double {
        guard !samples.isEmpty else { return 0 }
        let used = usagePercent.isFinite ? max(0, usagePercent) : 0
        if used <= 0 { return 0 }
        let cycleToDate = cycleToDateDailyBurn(usagePercent: used, elapsed: elapsed)
        if samplesAreShort(samples) {
            return cycleToDate
        }
        if let recent = recentWindowDailyBurn(samples, now: now) {
            return recent
        }
        return cycleToDate
    }

    static func cycleToDateDailyBurn(usagePercent: Double, elapsed: TimeInterval) -> Double {
        let safeElapsed = max(elapsed, minimumElapsedForBurn)
        let days = safeElapsed / 86_400
        guard days > 0 else { return 0 }
        let rate = usagePercent / days
        return rate.isFinite ? max(0, rate) : 0
    }

    static func recentWindowDailyBurn(_ snapshots: [UsageSnapshot], now: Date) -> Double? {
        guard let velocity = rollingVelocity(snapshots, now: now), velocity.isFinite else {
            return nil
        }
        return max(0, velocity * 86_400)
    }
}
