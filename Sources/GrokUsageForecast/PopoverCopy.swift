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

    public static func dailyPaceText(_ pace: Double) -> String {
        String(format: "%.1f%%/day", pace)
    }

    public static func statusLabel(for band: PaceBand?) -> String {
        switch band {
        case .onTrack:
            return "Safe"
        case .tightPace:
            return "Watch"
        case .likelyToRunOut:
            return "At Risk"
        case nil:
            return "Syncing"
        }
    }

    public static func insightLine(runOutAt: Date?) -> String {
        guard let runOutAt else { return "On track through reset" }
        return "At current pace, runs out \(exhaustionMoment(runOutAt))"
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

    /// Share of the billing cycle still ahead, clamped to 0...1.
    /// A tick at this fraction sits under the remaining-quota bar.
    public static func cycleRemainingFraction(now: Date, start: Date, reset: Date) -> Double {
        let total = reset.timeIntervalSince(start)
        guard total > 0 else { return 0 }
        let remaining = reset.timeIntervalSince(now)
        return min(1, max(0, remaining / total))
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

    private static let months = [
        "Jan", "Feb", "Mar", "Apr", "May", "Jun",
        "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"
    ]
}
