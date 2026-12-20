import Foundation

// User rule: simplicity first. One formatter for the menu bar, popover, and widget.
/// Menu bar burn unit. `/day` is the default.
public enum BurnRateDisplayMode: String, CaseIterable, Codable, Sendable {
    case perDay
    case perHour
    case runOut

    public var segmentTitle: String {
        switch self {
        case .perDay:
            return "/day"
        case .perHour:
            return "/hr"
        case .runOut:
            return "Run-out"
        }
    }
}

/// Display math for percent used, percent left, and burn rate.
/// The widget target compiles this file, so menu and widget copy share it.
public enum ForecastDisplay {
    public static func percentLeft(usagePercent: Double) -> Double {
        min(100, max(0, 100 - usagePercent))
    }

    /// Remaining percent divided by remaining days.
    /// Under one day left, the pace is the remaining percent so it does not explode.
    public static func safeDailyPacePercent(percentLeft: Double, now: Date, reset: Date) -> Double {
        let remaining = max(0, percentLeft)
        let days = reset.timeIntervalSince(now) / 86_400
        if days <= 1 {
            return remaining
        }
        let pace = remaining / days
        return pace.isFinite && pace > 0 ? pace : 0
    }

    /// Hero, menu bar, and widget reading for the current cycle.
    /// Nil when the reset window has rolled over or the new cycle has no forecast yet,
    /// so last cycle's final percent cannot appear under a Syncing pill.
    public static func visibleUsagePercent(
        forecastPercent: Double?,
        cycleReset: Date?,
        now: Date
    ) -> Double? {
        guard let cycleReset, cycleReset > now else { return nil }
        guard let forecastPercent, forecastPercent.isFinite else { return nil }
        return forecastPercent
    }

    public static func percentString(_ value: Double) -> String {
        let rounded = value.rounded()
        if abs(value - rounded) < 0.05 {
            return String(Int(rounded))
        }
        return String(format: "%.1f", value)
    }

    public static func percentLeftText(_ percentLeft: Double) -> String {
        "\(percentString(percentLeft))% left"
    }

    /// Hero and widget reading, for example `28% used` or `28.2% used`.
    public static func percentUsedText(_ usagePercent: Double) -> String {
        "\(percentString(usagePercent))% used"
    }

    public static func wholeUsedText(_ usagePercent: Double) -> String {
        "\(wholeNumber(usagePercent))% used"
    }

    /// Used percent when the snapshot stored it, otherwise the complement of percent left.
    public static func usedPercent(usagePercent: Double?, percentLeft: Double?) -> Double? {
        if let usagePercent, usagePercent.isFinite {
            return min(100, max(0, usagePercent))
        }
        guard let percentLeft, percentLeft.isFinite else { return nil }
        return min(100, max(0, 100 - percentLeft))
    }

    public static func safePaceText(_ pace: Double) -> String {
        String(format: "Pace %.1f%%/day", pace)
    }

    public static func wholeNumber(_ value: Double) -> Int {
        Int(value.rounded())
    }

    /// Whole percent at 10 or more. One decimal under 10, for example `4.2` or `0.8`.
    public static func rateNumber(_ value: Double) -> String {
        guard value.isFinite else { return "0" }
        if abs(value) >= 10 {
            return String(wholeNumber(value))
        }
        let text = String(format: "%.1f", value)
        if let number = Double(text), abs(number) >= 10 {
            return String(wholeNumber(value))
        }
        return text
    }

    /// `Burning 18%/day` or `Burning 0.8%/hr`. Nil for run-out mode and a missing rate.
    public static func burningPhrase(burnPerDay: Double, mode: BurnRateDisplayMode) -> String? {
        guard burnPerDay.isFinite, burnPerDay > 0 else { return nil }
        switch mode {
        case .perDay:
            return "Burning \(rateNumber(burnPerDay))%/day"
        case .perHour:
            return "Burning \(rateNumber(burnPerDay / 24))%/hr"
        case .runOut:
            return nil
        }
    }

    public static func compactMenuLabel(_ usagePercent: Double) -> String {
        "\(wholeNumber(usagePercent))%"
    }

    /// Widget pace label. `safe` stays as a stored token and reads as On Track.
    public static func paceBandTitle(_ token: String?) -> String {
        switch token {
        case "safe", "onTrack":
            return "On Track"
        case "watch", "tightPace":
            return "Watch"
        case "hot", "atRisk", "likelyToRunOut":
            return "At Risk"
        default:
            return "Pace"
        }
    }

    /// `Runs out Mon`, or `Runs out today` / `Runs out tomorrow` when exhaustion is within 24 hours.
    public static func runOutPhrase(_ date: Date, now: Date) -> String {
        let delta = date.timeIntervalSince(now)
        if delta >= 0, delta <= 86_400 {
            if calendar.isDate(date, inSameDayAs: now) {
                return "Runs out today"
            }
            if let tomorrow = calendar.date(byAdding: .day, value: 1, to: now),
               calendar.isDate(date, inSameDayAs: tomorrow) {
                return "Runs out tomorrow"
            }
        }
        return "Runs out \(shortWeekday(date))"
    }

    public static func shortWeekday(_ date: Date) -> String {
        let weekday = calendar.component(.weekday, from: date)
        let names = ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"]
        let index = min(max(weekday, 1), 7) - 1
        return names[index]
    }

    private static var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        calendar.locale = Locale(identifier: "en_US_POSIX")
        return calendar
    }

    public static func confidenceText(_ confidence: String) -> String {
        switch confidence.lowercased() {
        case "low":
            return "Low"
        case "medium":
            return "Medium"
        case "high":
            return "High"
        default:
            return confidence
        }
    }
}
