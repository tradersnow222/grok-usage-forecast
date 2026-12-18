import Foundation

// User rule: simplicity first. Shrink observed burn toward a prior instead of extrapolating raw velocity.
public enum ForecastEngine {
    public static let rollingWindowSeconds: TimeInterval = 6 * 60 * 60
    public static let maxProjectedPercent: Double = 200

    private static let secondsPerDay: Double = 86_400
    private static let earlyCycleHours: Double = 24
    private static let neutralPriorDays: Double = 7
    private static let historyPriorDays: Double = 14

    public static func forecast(
        snapshots: [UsageSnapshot],
        cycle: CycleWindow,
        now: Date,
        history: [CycleArchive] = []
    ) -> Forecast {
        let inCycle = snapshots
            .filter { $0.recordedAt >= cycle.start && $0.recordedAt <= cycle.reset && $0.recordedAt <= now }
            .sorted { $0.recordedAt < $1.recordedAt }
        let usagePercent = finite(inCycle.last?.usagePercent ?? 0, fallback: 0)
        let percentLeft = remainingPercent(usagePercent)
        let elapsed = max(0, now.timeIntervalSince(cycle.start))
        let remaining = max(0, cycle.reset.timeIntervalSince(now))
        let cycleLength = max(cycle.reset.timeIntervalSince(cycle.start), 1)
        let safePace = safeDailyPace(percentLeft: percentLeft, remaining: remaining)
        let rolling = rollingVelocity(inCycle, now: now)
        let hasRollingWindow = rolling != nil
        let isFlatOrFalling = isFlat(rolling: rolling, usagePercent: usagePercent, elapsed: elapsed)

        let projectedPercentAtReset: Double
        let dailyRate: Double
        if isFlatOrFalling {
            dailyRate = 0
            projectedPercentAtReset = clampProjected(usagePercent)
        } else {
            dailyRate = shrunkDailyBurn(
                usagePercent: usagePercent,
                elapsed: elapsed,
                cycleLength: cycleLength,
                history: history
            )
            let remainingDays = remaining / secondsPerDay
            projectedPercentAtReset = clampProjected(usagePercent + dailyRate * remainingDays)
        }

        // A full allowance that has stopped moving is still critical. Flat usage under 100% stays on track.
        let band: PaceBand
        if isFlatOrFalling && usagePercent >= 100 {
            band = .likelyToRunOut
        } else if isFlatOrFalling {
            band = .onTrack
        } else {
            band = paceBand(for: projectedPercentAtReset)
        }
        let basis: VelocityBasis = hasRollingWindow ? .rollingWindow : .cycleAverage
        let level = confidence(elapsed: elapsed, cycleLength: cycleLength, hasHistory: !history.isEmpty)
        let bounds = projectionBounds(projectedPercentAtReset, confidence: level)
        let runOutAt = isFlatOrFalling ? nil : runOutDate(
            usagePercent: usagePercent,
            velocity: dailyRate / secondsPerDay,
            now: now,
            reset: cycle.reset
        )
        return labeledForecast(
            usagePercent: usagePercent,
            percentLeft: percentLeft,
            safeDailyPacePercent: safePace,
            band: band,
            basis: basis,
            projectedPercentAtReset: projectedPercentAtReset,
            confidence: level,
            lowerBoundPercent: bounds.lower,
            upperBoundPercent: bounds.upper,
            runOutAt: runOutAt,
            reset: cycle.reset,
            now: now
        )
    }

    private static func remainingPercent(_ usagePercent: Double) -> Double {
        let left = 100 - usagePercent
        if left <= 0 { return 0 }
        if left >= 100 { return 100 }
        return left
    }

    /// Remaining percent spread across the days left. Under one day, the pace is the rest of the allowance.
    private static func safeDailyPace(percentLeft: Double, remaining: TimeInterval) -> Double {
        let remainingDays = max(0, remaining) / secondsPerDay
        let divisor = max(remainingDays, 1)
        let pace = percentLeft / divisor
        return pace.isFinite && pace > 0 ? pace : 0
    }

    private static func shrunkDailyBurn(
        usagePercent: Double,
        elapsed: TimeInterval,
        cycleLength: TimeInterval,
        history: [CycleArchive]
    ) -> Double {
        let elapsedDays = elapsed / secondsPerDay
        let cycleDays = max(cycleLength / secondsPerDay, 1.0 / 24.0)
        let elapsedHours = elapsed / 3600
        let earlyWeight = min(1, max(0, elapsedHours) / earlyCycleHours)
        let observedDaily = elapsedDays > 0 ? usagePercent / elapsedDays : 0
        let prior = priorDailyBurn(history: history, cycleDays: cycleDays)
        let observationStrength = max(0, elapsedDays) * earlyWeight
        let weight = prior.strength + observationStrength
        guard weight > 0 else { return max(0, prior.daily) }
        let blended = (prior.strength * prior.daily + observationStrength * observedDaily) / weight
        return finite(max(0, blended), fallback: 0)
    }

    private static func priorDailyBurn(
        history: [CycleArchive],
        cycleDays: Double
    ) -> (daily: Double, strength: Double) {
        let burns = history.map(\.dailyBurnPercent).filter { $0.isFinite && $0 >= 0 }
        guard let oldest = burns.first else {
            return (100 / cycleDays, neutralPriorDays)
        }
        let ewma = burns.dropFirst().reduce(oldest) { partial, burn in
            (partial + burn) / 2
        }
        return (ewma, historyPriorDays)
    }

    private static func isFlat(rolling: Double?, usagePercent: Double, elapsed: TimeInterval) -> Bool {
        if let rolling {
            return rolling <= 0
        }
        return usagePercent <= 0 || elapsed <= 0
    }

    private static func confidence(
        elapsed: TimeInterval,
        cycleLength: TimeInterval,
        hasHistory: Bool
    ) -> ForecastConfidence {
        let hours = elapsed / 3600
        let fraction = cycleLength > 0 ? elapsed / cycleLength : 0
        if hours < earlyCycleHours || (!hasHistory && fraction < 0.1) {
            return .low
        }
        if fraction >= 0.5 || (hasHistory && fraction >= 0.25) {
            return .high
        }
        return .medium
    }

    private static func projectionBounds(
        _ projected: Double,
        confidence: ForecastConfidence
    ) -> (lower: Double, upper: Double) {
        let spread: Double
        switch confidence {
        case .low:
            spread = 25
        case .medium:
            spread = 12
        case .high:
            spread = 5
        }
        return (
            lower: clampProjected(projected - spread),
            upper: clampProjected(projected + spread)
        )
    }

    private static func clampProjected(_ value: Double) -> Double {
        let finiteValue = finite(value, fallback: 0)
        return min(maxProjectedPercent, max(0, finiteValue))
    }

    private static func finite(_ value: Double, fallback: Double) -> Double {
        value.isFinite ? value : fallback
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
        percentLeft: Double,
        safeDailyPacePercent: Double,
        band: PaceBand,
        basis: VelocityBasis,
        projectedPercentAtReset: Double,
        confidence: ForecastConfidence,
        lowerBoundPercent: Double,
        upperBoundPercent: Double,
        runOutAt: Date?,
        reset: Date,
        now: Date
    ) -> Forecast {
        let compactLabel = ForecastFormatting.compactPercent(usagePercent)
        // Menu label leads with percent left and safe daily pace.
        let leftText = ForecastDisplay.percentLeftText(percentLeft)
        let paceText = ForecastDisplay.safePaceText(safeDailyPacePercent)
        let menuLabel: String
        let heroTitle: String
        if let runOutAt {
            let when = ForecastFormatting.shortDayTime(runOutAt)
            menuLabel = "\(leftText) · \(paceText) · Out \(when)"
            heroTitle = when
        } else {
            menuLabel = "\(leftText) · \(paceText)"
            heroTitle = "On Track"
        }
        let finishWhen = ForecastFormatting.dayTimeWithMinutes(reset)
        let projectedFinishText = "Projected \(ForecastFormatting.roundedPercent(projectedPercentAtReset))% by \(finishWhen)"
        let resetCountdownText = ForecastFormatting.countdown(from: now, until: reset)
        return Forecast(
            usagePercent: usagePercent,
            percentLeft: percentLeft,
            safeDailyPacePercent: safeDailyPacePercent,
            band: band,
            basis: basis,
            projectedPercentAtReset: projectedPercentAtReset,
            confidence: confidence,
            lowerBoundPercent: lowerBoundPercent,
            upperBoundPercent: upperBoundPercent,
            runOutAt: runOutAt,
            menuLabel: menuLabel,
            compactLabel: compactLabel,
            heroTitle: heroTitle,
            projectedFinishText: projectedFinishText,
            resetCountdownText: resetCountdownText
        )
    }
}
