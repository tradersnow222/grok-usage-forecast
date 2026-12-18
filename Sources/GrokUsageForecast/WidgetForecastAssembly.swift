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
        let hasUsage = usagePercent != nil || percentLeft != nil
        let state: String
        if !isSignedIn {
            state = stateSignedOut
        } else if !hasUsage || !cycleKnown {
            state = stateSyncing
        } else {
            state = stateReady
        }

        let left = resolvedPercentLeft(percentLeft: percentLeft, usagePercent: usagePercent)
        let pace = resolvedPace(
            explicit: safeDailyPacePercent,
            percentLeft: left,
            cycleKnown: isSignedIn && cycleKnown,
            now: now,
            reset: reset
        )
        let showCycle = isSignedIn && cycleKnown
        let used = ForecastDisplay.usedPercent(usagePercent: usagePercent, percentLeft: left)

        return WidgetForecastSnapshot(
            state: state,
            percentLeft: isSignedIn ? left : nil,
            safeDailyPacePercent: isSignedIn ? pace : nil,
            projectedEndPercent: showCycle ? projectedEndPercent : nil,
            confidence: showCycle ? confidence : nil,
            lowerBoundPercent: showCycle ? lowerBoundPercent : nil,
            upperBoundPercent: showCycle ? upperBoundPercent : nil,
            runOutText: showCycle ? runOutText : nil,
            resetText: showCycle ? resetText : nil,
            cycleKnown: showCycle,
            paceBand: isSignedIn ? band.map { paceBandToken($0) } : nil,
            sparkline: isSignedIn ? sparkline : [],
            updatedAt: updatedAt,
            percentUsed: isSignedIn ? used : nil,
            dailyBurnPercent: showCycle ? dailyBurnPercent : nil,
            burnReady: showCycle && burnReady,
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
