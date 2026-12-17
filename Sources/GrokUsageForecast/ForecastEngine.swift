import Foundation

// User rule: prefer let, and keep this module on Foundation (no SwiftUI).
public enum ForecastEngine {
    public static let rollingWindowSeconds: TimeInterval = 6 * 60 * 60

    public static func forecast(snapshots: [UsageSnapshot], cycle: CycleWindow, now: Date) -> Forecast {
        let inCycle = snapshots
            .filter { $0.recordedAt >= cycle.start && $0.recordedAt <= cycle.reset && $0.recordedAt <= now }
            .sorted { $0.recordedAt < $1.recordedAt }
        let usagePercent = inCycle.last?.usagePercent ?? 0
        let elapsed = now.timeIntervalSince(cycle.start)
        let remaining = cycle.reset.timeIntervalSince(now)
        let safeElapsed = elapsed > 0 ? elapsed : 0
        let safeRemaining = remaining > 0 ? remaining : 0
        let cycleVelocity = safeElapsed > 0 ? usagePercent / safeElapsed : 0
        let rolling = rollingVelocity(inCycle, now: now)
        let hasRollingWindow = rolling != nil
        let velocity = rolling ?? cycleVelocity
        let isFlatOrFalling = velocity <= 0

        let projectedPercentAtReset: Double
        if isFlatOrFalling {
            projectedPercentAtReset = usagePercent
        } else if hasRollingWindow, let rolling {
            projectedPercentAtReset = usagePercent + rolling * safeRemaining
        } else if safeElapsed > 0 {
            projectedPercentAtReset = usagePercent * (safeElapsed + safeRemaining) / safeElapsed
        } else {
            projectedPercentAtReset = usagePercent
        }

        let band: PaceBand = isFlatOrFalling ? .onTrack : paceBand(for: projectedPercentAtReset)
        let basis: VelocityBasis = hasRollingWindow ? .rollingWindow : .cycleAverage
        let runOutAt = isFlatOrFalling ? nil : runOutDate(
            usagePercent: usagePercent,
            velocity: velocity,
            now: now,
            reset: cycle.reset
        )
        return labeledForecast(
            usagePercent: usagePercent,
            band: band,
            basis: basis,
            projectedPercentAtReset: projectedPercentAtReset,
            runOutAt: runOutAt,
            reset: cycle.reset,
            now: now
        )
    }

    private static func rollingVelocity(_ snapshots: [UsageSnapshot], now: Date) -> Double? {
        guard snapshots.count >= 2 else { return nil }
        let windowEnd = now
        let windowStart = windowEnd.addingTimeInterval(-rollingWindowSeconds)
        let recent = snapshots.filter { $0.recordedAt >= windowStart && $0.recordedAt <= windowEnd }
        let samples: [UsageSnapshot]
        if recent.count >= 2 {
            samples = recent
        } else {
            let span = snapshots[snapshots.count - 1].recordedAt.timeIntervalSince(snapshots[0].recordedAt)
            let isShortSpan = span > 0 && span <= rollingWindowSeconds
            samples = isShortSpan ? snapshots : []
        }
        guard let first = samples.first, let last = samples.last else { return nil }
        let deltaTime = last.recordedAt.timeIntervalSince(first.recordedAt)
        guard deltaTime > 0 else { return nil }
        return (last.usagePercent - first.usagePercent) / deltaTime
    }

    private static func paceBand(for projectedPercent: Double) -> PaceBand {
        if projectedPercent < 85 {
            return .onTrack
        }
        if projectedPercent < 100 {
            return .tightPace
        }
        return .likelyToRunOut
    }

    private static func runOutDate(usagePercent: Double, velocity: Double, now: Date, reset: Date) -> Date? {
        guard velocity > 0 else { return nil }
        let runOutAt: Date
        if usagePercent >= 100 {
            runOutAt = now
        } else {
            let secondsUntilEmpty = (100 - usagePercent) / velocity
            guard secondsUntilEmpty.isFinite, secondsUntilEmpty >= 0 else { return nil }
            runOutAt = now.addingTimeInterval(secondsUntilEmpty)
        }
        let isBeforeReset = runOutAt.timeIntervalSince(reset) < -0.001
        return isBeforeReset ? runOutAt : nil
    }

    private static func labeledForecast(
        usagePercent: Double,
        band: PaceBand,
        basis: VelocityBasis,
        projectedPercentAtReset: Double,
        runOutAt: Date?,
        reset: Date,
        now: Date
    ) -> Forecast {
        let compactLabel = ForecastFormatting.compactPercent(usagePercent)
        let menuLabel: String
        let heroTitle: String
        if let runOutAt {
            let when = ForecastFormatting.shortDayTime(runOutAt)
            menuLabel = "\(compactLabel) · Out \(when)"
            heroTitle = when
        } else {
            menuLabel = "\(compactLabel) · On Track"
            heroTitle = "On Track"
        }
        let finishWhen = ForecastFormatting.dayTimeWithMinutes(reset)
        let projectedFinishText = "Projected \(ForecastFormatting.roundedPercent(projectedPercentAtReset))% by \(finishWhen)"
        let resetCountdownText = ForecastFormatting.countdown(from: now, until: reset)
        return Forecast(
            usagePercent: usagePercent,
            band: band,
            basis: basis,
            projectedPercentAtReset: projectedPercentAtReset,
            runOutAt: runOutAt,
            menuLabel: menuLabel,
            compactLabel: compactLabel,
            heroTitle: heroTitle,
            projectedFinishText: projectedFinishText,
            resetCountdownText: resetCountdownText
        )
    }
}
