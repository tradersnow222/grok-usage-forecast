import Foundation

public extension WidgetForecastSnapshot {
    /// File the widget reads. Pass `percentLeft` and `safeDailyPacePercent` when the
    /// forecast engine provides them. Otherwise they are derived from usage percent.
    static func assembled(
        isSignedIn: Bool,
        usagePercent: Double?,
        projectedEndPercent: Double?,
        band: PaceBand?,
        runOutText: String?,
        resetText: String?,
        cycleKnown: Bool,
        sparkline: [Double],
        updatedAt: Date?,
        now: Date,
        reset: Date?,
        confidence: String? = nil,
        lowerBoundPercent: Double? = nil,
        upperBoundPercent: Double? = nil,
        percentLeft: Double? = nil,
        safeDailyPacePercent: Double? = nil,
        dailyBurnPercent: Double? = nil,
        burnReady: Bool = false,
        burnRateMode: String = BurnRateDisplayMode.perDay.rawValue
    ) -> WidgetForecastSnapshot {
        let rolledOver = reset.map { $0 <= now } ?? false
        let liveUsage = rolledOver ? nil : usagePercent
        let liveLeft = rolledOver ? nil : percentLeft
        let liveCycle = cycleKnown && !rolledOver
        let hasUsage = liveUsage != nil || liveLeft != nil
        let state: String
        if !isSignedIn {
            state = stateSignedOut
        } else if !hasUsage || !liveCycle {
            state = stateSyncing
        } else {
            state = stateReady
        }

        let left = resolvedPercentLeft(percentLeft: liveLeft, usagePercent: liveUsage)
        let pace = resolvedPace(
            explicit: safeDailyPacePercent,
            percentLeft: left,
            cycleKnown: isSignedIn && liveCycle,
            now: now,
            reset: reset
        )
        let showCycle = isSignedIn && liveCycle
        let used = ForecastDisplay.usedPercent(usagePercent: liveUsage, percentLeft: left)

        return WidgetForecastSnapshot(
            state: state,
            percentLeft: isSignedIn && !rolledOver ? left : nil,
            safeDailyPacePercent: isSignedIn && !rolledOver ? pace : nil,
            projectedEndPercent: showCycle ? projectedEndPercent : nil,
            confidence: showCycle ? confidence : nil,
            lowerBoundPercent: showCycle ? lowerBoundPercent : nil,
            upperBoundPercent: showCycle ? upperBoundPercent : nil,
            runOutText: showCycle ? runOutText : nil,
            resetText: showCycle ? resetText : nil,
            cycleKnown: showCycle,
            paceBand: isSignedIn && !rolledOver ? band.map { paceBandToken($0) } : nil,
            sparkline: isSignedIn && !rolledOver ? sparkline : [],
            updatedAt: updatedAt,
            percentUsed: isSignedIn && !rolledOver ? used : nil,
            dailyBurnPercent: showCycle ? dailyBurnPercent : nil,
            burnReady: showCycle && burnReady,
            burnRateMode: burnRateMode
        )
    }

    /// Same inputs `publishWidgetSnapshot` writes. A rolled-over cycle drops prior-cycle usage.
    static func hostSnapshot(
        isSignedIn: Bool,
        forecast: Forecast?,
        cycleReset: Date?,
        sparkline: [Double],
        updatedAt: Date?,
        now: Date,
        burnRateMode: String
    ) -> WidgetForecastSnapshot {
        let live = cycleReset.map { $0 > now } ?? false
        let current = live ? forecast : nil
        let known = current != nil
        return assembled(
            isSignedIn: isSignedIn,
            usagePercent: ForecastDisplay.visibleUsagePercent(
                forecastPercent: current?.usagePercent,
                cycleReset: cycleReset,
                now: now
            ),
            projectedEndPercent: current?.projectedPercentAtReset,
            band: current?.band,
            runOutText: current?.runOutAt == nil ? nil : current?.heroTitle,
            resetText: known ? current?.resetCountdownText : nil,
            cycleKnown: known,
            sparkline: known ? sparkline : [],
            updatedAt: isSignedIn ? updatedAt : nil,
            now: now,
            reset: cycleReset,
            confidence: known ? current?.confidence.rawValue : nil,
            lowerBoundPercent: known ? current?.lowerBoundPercent : nil,
            upperBoundPercent: known ? current?.upperBoundPercent : nil,
            percentLeft: known ? current?.percentLeft : nil,
            safeDailyPacePercent: known ? current?.safeDailyPacePercent : nil,
            dailyBurnPercent: known ? current?.dailyBurnPercent : nil,
            burnReady: known && (current?.burnReady ?? false),
            burnRateMode: burnRateMode
        )
    }

    private static func resolvedPercentLeft(percentLeft: Double?, usagePercent: Double?) -> Double? {
        if let percentLeft {
            return min(100, max(0, percentLeft))
        }
        return usagePercent.map(ForecastDisplay.percentLeft)
    }

    private static func resolvedPace(
        explicit: Double?,
        percentLeft: Double?,
        cycleKnown: Bool,
        now: Date,
        reset: Date?
    ) -> Double? {
        if let explicit {
            return explicit
        }
        guard cycleKnown, let percentLeft, let reset else { return nil }
        return ForecastDisplay.safeDailyPacePercent(percentLeft: percentLeft, now: now, reset: reset)
    }

    /// onTrack = safe, tightPace = watch, likelyToRunOut = hot.
    static func paceBandToken(_ band: PaceBand) -> String {
        switch band {
        case .onTrack:
            return "safe"
        case .tightPace:
            return "watch"
        case .likelyToRunOut:
            return "hot"
        }
    }
}
