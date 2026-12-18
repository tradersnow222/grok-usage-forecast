import Foundation

// User rule: pure display helpers stay out of the view. Files stay under 300 lines.
public enum PopoverNotice: Equatable, Sendable {
    case signIn
    case stalled
    case failed
}

public enum PopoverCopy {
    /// `13d 4h`, `13d` when the hour part is zero, `5h 12m`, `42m`, or `<1m`.
    public static func resetDuration(from now: Date, until reset: Date) -> String {
        let seconds = reset.timeIntervalSince(now)
        guard seconds >= 60 else { return "<1m" }
        let totalMinutes = Int(seconds / 60)
        let totalHours = totalMinutes / 60
        let minutes = totalMinutes % 60
        if totalHours >= 24 {
            let days = totalHours / 24
            let hours = totalHours % 24
            if hours == 0 { return "\(days)d" }
            return "\(days)d \(hours)h"
        }
        if totalHours >= 1 {
            return "\(totalHours)h \(minutes)m"
        }
        return "\(minutes)m"
    }

    public static func durationLeft(from now: Date, until reset: Date) -> String {
        "\(resetDuration(from: now, until: reset)) left"
    }

    /// Short month and day in the user's local timezone, for example `Dec 31`.
    public static func resetDay(_ date: Date) -> String {
        let parts = calendar.dateComponents([.month, .day], from: date)
        let index = min(max((parts.month ?? 1) - 1, 0), months.count - 1)
        return "\(months[index]) \(parts.day ?? 1)"
    }

    public static func resetsLabel(_ date: Date) -> String {
        "Resets \(resetDay(date))"
    }

    /// `Thu Dec 24`.
    public static func resetWeekday(_ date: Date) -> String {
        "\(weekdayName(date)) \(resetDay(date))"
    }

    /// Dashboard card title. `Weekly` only when the parsed window is a weekly usage cycle.
    public static func usageHeading(isWeekly: Bool) -> String {
        isWeekly ? "Weekly" : "Usage"
    }

    /// `Dec 17 - Dec 24`. Uses a hyphen, matching the usage page window.
    public static func windowRange(start: Date, reset: Date) -> String {
        "\(resetDay(start)) - \(resetDay(reset))"
    }

    /// `Runs out Mon 10 PM` when usage ends before reset, otherwise `On track`.
    public static func forecastHeadline(runOutAt: Date?, band: PaceBand, percentLeft: Double) -> String {
        if ForecastDisplay.wholeNumber(percentLeft) <= 0 {
            return "Out"
        }
        if let runOutAt {
            return "Runs out \(weekdayHour(runOutAt))"
        }
        if band == .likelyToRunOut {
            return "At risk"
        }
        return "On track"
    }

    /// `Mon 10 PM`, or `Mon 10:30 PM` when the minute is not zero.
    public static func weekdayHour(_ date: Date) -> String {
        let parts = calendar.dateComponents([.weekday, .hour, .minute], from: date)
        let weekday = weekdayName(parts.weekday ?? 1)
        let hour24 = parts.hour ?? 0
        let minute = parts.minute ?? 0
        let hour12 = hour24 % 12 == 0 ? 12 : hour24 % 12
        let suffix = hour24 >= 12 ? "PM" : "AM"
        if minute == 0 {
            return "\(weekday) \(hour12) \(suffix)"
        }
        return String(format: "%@ %d:%02d %@", weekday, hour12, minute, suffix)
    }

    /// `/day` and run-out: `Burn ~18%/d · Budget 13%/d`.
    /// `/hr`: `Burn ~0.8%/hr · Budget 0.5%/hr`.
    /// Budget only, while burn is still warming up.
    public static func burnBudgetLine(
        burnPerDay: Double,
        budgetPerDay: Double,
        burnReady: Bool,
        mode: BurnRateDisplayMode = .perDay
    ) -> String {
        let hourly = mode == .perHour
        let unit = hourly ? "/hr" : "/d"
        let burn = hourly ? burnPerDay / 24 : burnPerDay
        let budgetValue = hourly ? budgetPerDay / 24 : budgetPerDay
        let budget = "Budget \(rateText(budgetValue, hourly: hourly))%\(unit)"
        guard burnReady, burn.isFinite, burn > 0 else { return budget }
        return "Burn ~\(rateText(burn, hourly: hourly))%\(unit) · \(budget)"
    }

    private static func rateText(_ value: Double, hourly: Bool) -> String {
        if hourly {
            return ForecastDisplay.rateNumber(value)
        }
        return String(ForecastDisplay.wholeNumber(value))
    }

    public static func dailyPaceText(_ pace: Double) -> String {
        String(format: "%.1f%%/day", pace)
    }

    public static func statusLabel(for band: PaceBand?) -> String {
        switch band {
        case .onTrack:
            return "On Track"
        case .tightPace:
            return "Watch"
        case .likelyToRunOut:
            return "At Risk"
        case nil:
            return "Syncing"
        }
    }

    public static func insightLine(
        runOutAt: Date?,
        band: PaceBand = .onTrack,
        percentLeft: Double = 100
    ) -> String {
        if percentLeft <= 0 {
            return "Usage is at the limit"
        }
        if let runOutAt {
            return "At current pace, runs out \(exhaustionMoment(runOutAt))"
        }
        switch band {
        case .onTrack:
            return "On track through reset"
        case .tightPace:
            return "Tight pace through reset"
        case .likelyToRunOut:
            return "At risk at this pace"
        }
    }

    public static func exhaustionMoment(_ date: Date) -> String {
        let parts = calendar.dateComponents([.hour, .minute], from: date)
        let hour24 = parts.hour ?? 0
        let minute = parts.minute ?? 0
        let hour12 = hour24 % 12 == 0 ? 12 : hour24 % 12
        let suffix = hour24 >= 12 ? "PM" : "AM"
        return String(format: "%@ at %d:%02d %@", resetDay(date), hour12, minute, suffix)
    }

    /// Remaining quota as a 0...1 fill. Values outside 0...100 clamp.
    public static func remainingFraction(percentLeft: Double) -> Double {
        guard percentLeft.isFinite else { return 0 }
        return min(1, max(0, percentLeft / 100))
    }

    /// Percent used as a 0...1 fill, left to right. Values outside 0...100 clamp.
    public static func usedFraction(usagePercent: Double) -> Double {
        guard usagePercent.isFinite else { return 0 }
        return min(1, max(0, usagePercent / 100))
    }

    /// Share of the billing cycle still ahead, clamped to 0...1.
    public static func cycleRemainingFraction(now: Date, start: Date, reset: Date) -> Double {
        let total = reset.timeIntervalSince(start)
        guard total > 0 else { return 0 }
        let remaining = reset.timeIntervalSince(now)
        return min(1, max(0, remaining / total))
    }

    /// Elapsed share of the billing cycle, clamped to 0...1.
    /// The progress tick sits at this fraction so cycle time also moves left to right.
    public static func cycleElapsedFraction(now: Date, start: Date, reset: Date) -> Double {
        let total = reset.timeIntervalSince(start)
        guard total > 0 else { return 0 }
        let elapsed = now.timeIntervalSince(start)
        return min(1, max(0, elapsed / total))
    }

    /// Main-view warning only when the user would otherwise be stuck.
    public static func notice(isSignedIn: Bool, outcome: String, httpStatus: Int?) -> PopoverNotice? {
        if !isSignedIn { return .signIn }
        let lowered = outcome.lowercased()
        if lowered.contains("stall") || lowered.contains("no usage percent in the dashboard") {
            return .stalled
        }
        if let httpStatus, httpStatus >= 400 {
            return .failed
        }
        if lowered.contains("error") || lowered.contains("fail") || lowered.contains("navigation") {
            return .failed
        }
        return nil
    }

    private static var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        calendar.locale = Locale(identifier: "en_US_POSIX")
        return calendar
    }

    private static func weekdayName(_ date: Date) -> String {
        weekdayName(calendar.component(.weekday, from: date))
    }

    private static func weekdayName(_ weekday: Int) -> String {
        let names = ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"]
        let index = min(max(weekday, 1), 7) - 1
        return names[index]
    }

    private static let months = [
        "Jan", "Feb", "Mar", "Apr", "May", "Jun",
        "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"
    ]
}
