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

    /// `16%/day`, `4.2%/day`, or `0.8%/hr`. One decimal under 10, a whole number at 10 or more.
    /// Run-out mode keeps the daily rate. The callout already states the run-out time.
    public static func burnRateValue(
        burnPerDay: Double,
        burnReady: Bool,
        mode: BurnRateDisplayMode = .perDay
    ) -> String {
        let hourly = mode == .perHour
        guard burnReady, burnPerDay.isFinite, burnPerDay > 0 else { return "Syncing" }
        return paceRate(hourly ? burnPerDay / 24 : burnPerDay, hourly: hourly)
    }

    /// `Budget 14%/day` or `Budget 0.6%/hr`.
    public static func budgetRateLabel(perDay: Double, mode: BurnRateDisplayMode = .perDay) -> String {
        let hourly = mode == .perHour
        let value = perDay.isFinite ? perDay : 0
        return "Budget \(paceRate(hourly ? value / 24 : value, hourly: hourly))"
    }

    private static func paceRate(_ value: Double, hourly: Bool) -> String {
        let unit = hourly ? "/hr" : "/day"
        return "\(ForecastDisplay.rateNumber(value))%\(unit)"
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

    /// Centerpiece callout. The run-out time appears here once.
    /// `At current pace, runs out Wed Dec 23 at 1:37 AM`
    /// `On track through Thu Dec 24`
    /// `Weekly limit reached`
    public static func insightLine(
        runOutAt: Date?,
        band: PaceBand = .onTrack,
        percentLeft: Double = 100,
        reset: Date? = nil
    ) -> String {
        if percentLeft.isFinite, ForecastDisplay.wholeNumber(percentLeft) <= 0 {
            return "Weekly limit reached"
        }
        if let runOutAt {
            return "At current pace, runs out \(resetWeekday(runOutAt)) at \(clockTime(runOutAt))"
        }
        if band == .onTrack, let reset {
            return "On track through \(resetWeekday(reset))"
        }
        switch band {
        case .onTrack:
            return "On track through reset"
        case .tightPace:
            if let reset {
                return "Tight pace through \(resetWeekday(reset))"
            }
            return "Tight pace through reset"
        case .likelyToRunOut:
            return "At risk at this pace"
        }
    }

    public static func exhaustionMoment(_ date: Date) -> String {
        "\(resetDay(date)) at \(clockTime(date))"
    }

    /// `27% of week elapsed`, the caption beside the window dates.
    public static func weekElapsedCaption(elapsedFraction: Double) -> String {
        "\(elapsedPercent(elapsedFraction))% of week elapsed"
    }

    /// `27% of week elapsed vs 29.5% used`. Tooltip for the progress tick.
    public static func paceComparisonHelp(elapsedFraction: Double, usagePercent: Double) -> String {
        let used = usagePercent.isFinite ? ForecastDisplay.percentString(usagePercent) : "0"
        return "\(weekElapsedCaption(elapsedFraction: elapsedFraction)) vs \(used)% used"
    }

    private static func elapsedPercent(_ fraction: Double) -> Int {
        guard fraction.isFinite else { return 0 }
        let clamped = min(1, max(0, fraction))
        return ForecastDisplay.wholeNumber(clamped * 100)
    }

    private static func clockTime(_ date: Date) -> String {
        let parts = calendar.dateComponents([.hour, .minute], from: date)
        let hour24 = parts.hour ?? 0
        let minute = parts.minute ?? 0
        let hour12 = hour24 % 12 == 0 ? 12 : hour24 % 12
        let suffix = hour24 >= 12 ? "PM" : "AM"
        return String(format: "%d:%02d %@", hour12, minute, suffix)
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
