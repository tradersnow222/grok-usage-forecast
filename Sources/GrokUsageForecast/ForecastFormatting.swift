import Foundation

enum ForecastFormatting {
    static func roundedPercent(_ value: Double) -> Int {
        Int(value.rounded())
    }

    static func compactPercent(_ value: Double) -> String {
        "\(roundedPercent(value))%"
    }

    /// Local weekday and hour. Minutes appear only when the clock is not at :00.
    static func shortDayTime(_ date: Date) -> String {
        dayTime(date, includesMinutes: minute(of: date) != 0)
    }

    static func dayTimeWithMinutes(_ date: Date) -> String {
        dayTime(date, includesMinutes: true)
    }

    static func countdown(from now: Date, until reset: Date) -> String {
        let seconds = reset.timeIntervalSince(now)
        let minutesTotal = max(0, Int((seconds / 60).rounded()))
        let hours = minutesTotal / 60
        let minutes = minutesTotal % 60
        if hours > 0 {
            return "\(hours)h \(minutes)m before reset"
        }
        return "\(minutes)m before reset"
    }

    private static func minute(of date: Date) -> Int {
        calendar.component(.minute, from: date)
    }

    private static func dayTime(_ date: Date, includesMinutes: Bool) -> String {
        let parts = calendar.dateComponents([.weekday, .hour, .minute], from: date)
        let weekday = weekdayName(parts.weekday ?? 1)
        let hour24 = parts.hour ?? 0
        let minute = parts.minute ?? 0
        let hour12 = hour24 % 12 == 0 ? 12 : hour24 % 12
        let suffix = hour24 >= 12 ? "PM" : "AM"
        if includesMinutes {
            return String(format: "%@ %d:%02d %@", weekday, hour12, minute, suffix)
        }
        return String(format: "%@ %d %@", weekday, hour12, suffix)
    }

    private static func weekdayName(_ weekday: Int) -> String {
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
}
