import Foundation

// User rule: one banner, two lines, no extra cards. Files stay under 300 lines.

/// Two lines for the existing tinted callout. `detail` is nil when a pace cannot be shown.
public struct ForecastCallout: Equatable, Sendable {
    public let headline: String
    public let detail: String?
}

extension PopoverCopy {
    /// Headline plus one pace line. At Risk and Watch say what pace lasts until reset.
    /// On Track states the headroom. A full allowance names the reset instead.
    public static func forecastCallout(
        runOutAt: Date?,
        band: PaceBand,
        percentLeft: Double,
        reset: Date?,
        now: Date,
        mode: BurnRateDisplayMode = .perDay
    ) -> ForecastCallout {
        ForecastCallout(
            headline: insightLine(
                runOutAt: runOutAt,
                band: band,
                percentLeft: percentLeft,
                reset: reset
            ),
            detail: calloutDetail(
                runOutAt: runOutAt,
                band: band,
                percentLeft: percentLeft,
                reset: reset,
                now: now,
                mode: mode
            )
        )
    }

    /// Safe pace from `ForecastDisplay.safeDailyPacePercent`, or hours when the unit is `/hr`.
    /// Under one day left, the daily pace stays the remaining percent so it cannot explode.
    /// Nil when the reset is missing, no time remains, or the inputs are not finite.
    public static func allowanceRate(
        remainingPercent: Double,
        now: Date,
        reset: Date?,
        mode: BurnRateDisplayMode
    ) -> Double? {
        guard let reset, remainingPercent.isFinite, remainingPercent > 0 else { return nil }
        let seconds = reset.timeIntervalSince(now)
        guard seconds > 0, seconds.isFinite else { return nil }
        let daily = ForecastDisplay.safeDailyPacePercent(
            percentLeft: remainingPercent,
            now: now,
            reset: reset
        )
        let rate = mode == .perHour ? daily / 24 : daily
        guard rate.isFinite, rate > 0 else { return nil }
        return rate
    }

    private static func calloutDetail(
        runOutAt: Date?,
        band: PaceBand,
        percentLeft: Double,
        reset: Date?,
        now: Date,
        mode: BurnRateDisplayMode
    ) -> String? {
        if percentLeft.isFinite, percentLeft <= 0 {
            return limitReachedDetail(reset: reset, now: now)
        }
        guard let rate = allowanceRate(
            remainingPercent: percentLeft,
            now: now,
            reset: reset,
            mode: mode
        ) else { return nil }
        let text = paceRate(rate, hourly: mode == .perHour)
        if band == .onTrack, runOutAt == nil {
            return "Up to \(text) available until reset"
        }
        return "Stay under \(text) to last until reset"
    }

    private static func limitReachedDetail(reset: Date?, now: Date) -> String {
        guard let reset else { return "Reset date unavailable" }
        return "Resets \(weekdayComma(reset)) (\(durationLeft(from: now, until: reset)))"
    }
}
