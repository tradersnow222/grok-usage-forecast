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
