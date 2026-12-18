import Foundation

/// Display math for percent left and safe daily pace.
/// Slice A can pass its own values into `WidgetForecastSnapshot.assembled`.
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
        return remaining / days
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

    public static func safePaceText(_ pace: Double) -> String {
        String(format: "Safe pace %.1f%%/day", pace)
    }

    public static func wholeNumber(_ value: Double) -> Int {
        Int(value.rounded())
    }

    public static func compactMenuLabel(_ percentLeft: Double) -> String {
        "\(wholeNumber(percentLeft))%"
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
