import Foundation

/// Menu bar copy. Kept beside `ForecastDisplay` so the widget can share the rate formatter.
public enum MenuBarCopy {
    /// SF Symbol shown beside the signed-out menu bar label.
    public static let signedOutSymbol = "gauge.with.dots.needle.33percent"

    public static func menuLabel(
        usagePercent: Double,
        band: PaceBand,
        runOutAt: Date?,
        now: Date,
        burnPerDay: Double = 0,
        burnReady: Bool = false,
        mode: BurnRateDisplayMode = .perDay
    ) -> String {
        let used = ForecastDisplay.wholeUsedText(usagePercent)
        if ForecastDisplay.wholeNumber(usagePercent) >= 100 {
            return "\(used) · Out"
        }
        let detail = menuDetail(
            band: band,
            runOutAt: runOutAt,
            now: now,
            burnPerDay: burnPerDay,
            burnReady: burnReady,
            mode: mode
        )
        return "\(used) · \(detail)"
    }

    public static func menuDetail(
        band: PaceBand,
        runOutAt: Date?,
        now: Date,
        burnPerDay: Double = 0,
        burnReady: Bool = false,
        mode: BurnRateDisplayMode = .perDay
    ) -> String {
        switch mode {
        case .runOut:
            if let runOutAt {
                return ForecastDisplay.runOutPhrase(runOutAt, now: now)
            }
            return idleStatus(band)
        case .perDay, .perHour:
            if burnReady, let phrase = ForecastDisplay.burningPhrase(burnPerDay: burnPerDay, mode: mode) {
                return phrase
            }
            return idleStatus(band)
        }
    }

    /// Sentence case for the menu bar. The status pill uses `On Track`.
    public static func idleStatus(_ band: PaceBand) -> String {
        switch band {
        case .onTrack:
            return "On track"
        case .tightPace:
            return "Watch"
        case .likelyToRunOut:
            return "At Risk"
        }
    }
}
