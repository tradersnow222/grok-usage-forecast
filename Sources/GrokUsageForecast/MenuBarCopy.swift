import Foundation

/// Menu bar copy. Kept out of `ForecastDisplay` because the widget compiles that file alone.
public enum MenuBarCopy {
    public static func menuLabel(
        percentLeft: Double,
        band: PaceBand,
        runOutAt: Date?,
        now: Date
    ) -> String {
        let left = "\(ForecastDisplay.wholeNumber(percentLeft))% left"
        let status = menuStatus(percentLeft: percentLeft, band: band, runOutAt: runOutAt, now: now)
        return "\(left) · \(status)"
    }

    public static func menuStatus(
        percentLeft: Double,
        band: PaceBand,
        runOutAt: Date?,
        now: Date
    ) -> String {
        if ForecastDisplay.wholeNumber(percentLeft) <= 0 {
            return "Out"
        }
        if let runOutAt {
            return ForecastDisplay.runOutPhrase(runOutAt, now: now)
        }
        switch band {
        case .onTrack:
            return "Safe"
        case .tightPace:
            return "Watch"
        case .likelyToRunOut:
            return "At Risk"
        }
    }
}
