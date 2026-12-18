import Foundation

enum ForecastFormatting {
    static func labeled(
        usagePercent: Double,
        percentLeft: Double,
        safeDailyPacePercent: Double,
        dailyBurnPercent: Double,
        burnReady: Bool,
        band: PaceBand,
        basis: VelocityBasis,
        projectedPercentAtReset: Double,
        confidence: ForecastConfidence,
        lowerBoundPercent: Double,
        upperBoundPercent: Double,
        runOutAt: Date?,
        reset: Date,
        now: Date
    ) -> Forecast {
        let menuLabel = MenuBarCopy.menuLabel(
            usagePercent: usagePercent,
            band: band,
            runOutAt: runOutAt,
            now: now,
            burnPerDay: dailyBurnPercent,
            burnReady: burnReady,
            mode: .perDay
        )
        let heroTitle = runOutAt.map(shortDayTime) ?? "On Track"
        let finishWhen = dayTimeWithMinutes(reset)
        let projectedFinishText = "Projected \(roundedPercent(projectedPercentAtReset))% by \(finishWhen)"
        let resetCountdownText = countdown(from: now, until: reset)
        return Forecast(
            usagePercent: usagePercent,
            percentLeft: percentLeft,
            safeDailyPacePercent: safeDailyPacePercent,
            dailyBurnPercent: dailyBurnPercent,
            burnReady: burnReady,
            band: band,
            basis: basis,
            projectedPercentAtReset: projectedPercentAtReset,
            confidence: confidence,
            lowerBoundPercent: lowerBoundPercent,
            upperBoundPercent: upperBoundPercent,
            runOutAt: runOutAt,
            menuLabel: menuLabel,
            compactLabel: ForecastDisplay.compactMenuLabel(usagePercent),
            heroTitle: heroTitle,
            projectedFinishText: projectedFinishText,
            resetCountdownText: resetCountdownText
        )
    }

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

    /// Shared reset duration. Days and hours replace a raw hour count such as `316h 48m`.
    static func countdown(from now: Date, until reset: Date) -> String {
        PopoverCopy.resetDuration(from: now, until: reset)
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
