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

    /// `Thu, Dec 24`.
    public static func weekdayComma(_ date: Date) -> String {
        "\(weekdayName(date)), \(resetDay(date))"
    }

    /// Dashboard card title. `Weekly` only when the parsed window is a weekly usage cycle.
    public static func usageHeading(isWeekly: Bool) -> String {
        isWeekly ? "Weekly" : "Usage"
    }

    /// Chart card header. Same role as the stat column labels.
    public static let chartTitle = "WEEKLY USAGE"

    /// Chart card subtitle. Legend now uses Used and Projected swatches.
    public static let chartSubtitle = "Used · Projected"

    /// `Dec 17 - Dec 24`. Uses a hyphen, matching the usage page window.
    public static func windowRange(start: Date, reset: Date) -> String {
        "\(resetDay(start)) - \(resetDay(reset))"
    }

    /// `Runs out Mon 10 PM` when usage ends before reset, otherwise `On track`.
    public static func forecastHeadline(runOutAt: Date?, band: PaceBand, percentLeft: Double) -> String {
        if percentLeft.isFinite, percentLeft <= 0 {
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
        guard burnReady, burnPerDay.isFinite else { return "Syncing" }
        return paceRate(hourly ? max(0, burnPerDay) / 24 : max(0, burnPerDay), hourly: hourly)
    }

    /// `14%/day budget` or `0.6%/hr budget`.
    public static func budgetRateLabel(perDay: Double, mode: BurnRateDisplayMode = .perDay) -> String {
        let hourly = mode == .perHour
        let value = perDay.isFinite ? perDay : 0
        return "\(paceRate(hourly ? value / 24 : value, hourly: hourly)) budget"
    }

    /// Burn versus the safe pace. Nil while the burn rate is still settling.
    /// `On pace` within half a percent per day, including `/hr` mode, so both units
    /// agree. Over pace uses the same safe budget number as the banner, for example
    /// `Try reducing to 13% per day`. Under pace stays `-3%/day under pace`.
    public static func paceDeltaLabel(
        burnPerDay: Double,
        safePerDay: Double,
        burnReady: Bool,
        mode: BurnRateDisplayMode
    ) -> String? {
        guard burnReady, burnPerDay.isFinite, safePerDay.isFinite else { return nil }
        let hourly = mode == .perHour
        let dailyDelta = burnPerDay - safePerDay
        if abs(dailyDelta) < 0.5 { return "On pace" }
        if dailyDelta > 0 {
            let budget = hourly ? safePerDay / 24 : safePerDay
            let unit = hourly ? "per hour" : "per day"
            return "Try reducing to \(ForecastDisplay.rateNumber(budget))% \(unit)"
        }
        let delta = hourly ? dailyDelta / 24 : dailyDelta
        let unit = hourly ? "/hr" : "/day"
        let number = paceDeltaNumber(abs(delta))
        return "-\(number)%\(unit) under pace"
    }

    /// Whole number when the delta is within 0.05 of an integer, matching `+4%/day`.
    /// Otherwise the same one-decimal or whole-number precision as the burn rate.
    private static func paceDeltaNumber(_ value: Double) -> String {
        let rounded = value.rounded()
        if abs(value - rounded) < 0.05 {
            return String(Int(rounded))
        }
        return ForecastDisplay.rateNumber(value)
    }

    static func paceRate(_ value: Double, hourly: Bool) -> String {
        let unit = hourly ? "/hr" : "/day"
        if value == 0 { return "0%\(unit)" }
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

    /// One forecast line. `Runs out Wed, Dec 23 at 1:37 AM`, `On track through Thu, Dec 24`,
    /// or `Weekly limit reached`.
    public static func insightLine(
        runOutAt: Date?,
        band: PaceBand = .onTrack,
        percentLeft: Double = 100,
        reset: Date? = nil
    ) -> String {
        if percentLeft.isFinite, percentLeft <= 0 {
            return "Weekly limit reached"
        }
        if let runOutAt {
            return "Runs out \(weekdayComma(runOutAt)) at \(clockTime(runOutAt))"
        }
        if let reset {
            return "On track through \(weekdayComma(reset))"
        }
        switch band {
        case .onTrack, .tightPace:
            return "On track through reset"
        case .likelyToRunOut:
            return "At risk at this pace"
        }
    }

    public static func exhaustionMoment(_ date: Date) -> String {
        "\(resetDay(date)) at \(clockTime(date))"
    }

    /// One start-of-day tick per local calendar day, oldest first.
    public static func chartDayTicks(_ dates: [Date], calendar: Calendar = .current) -> [Date] {
        var ticks: [Date] = []
        for date in dates.sorted() {
            let day = calendar.startOfDay(for: date)
            if ticks.last != day {
                ticks.append(day)
            }
        }
        return ticks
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

    /// Elapsed share of the cycle for the progress-bar tick, clamped to 0.02...0.98.
    /// Nil when the window is missing or not forward in time.
    public static func expectedPaceFraction(now: Date, start: Date?, reset: Date?) -> Double? {
        guard let start, let reset else { return nil }
        let total = reset.timeIntervalSince(start)
        guard total > 0, total.isFinite else { return nil }
        let elapsed = now.timeIntervalSince(start) / total
        guard elapsed.isFinite else { return nil }
        return min(0.98, max(0.02, elapsed))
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
