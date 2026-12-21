import Foundation

// User rule: full-cycle scrub lookup stays testable and out of the SwiftUI view.

public struct SparklineScrubPoint: Equatable, Sendable {
    public let date: Date
    public let percent: Double

    public init(date: Date, percent: Double) {
        self.date = date
        self.percent = percent
    }
}

public enum SparklineScrubKind: Equatable, Sendable {
    case used
    case projected
}

public struct SparklineScrubReading: Equatable, Sendable {
    public let date: Date
    public let kind: SparklineScrubKind
    public let percent: Double
    public let safeLimitPercent: Double

    public init(date: Date, kind: SparklineScrubKind, percent: Double, safeLimitPercent: Double) {
        self.date = date
        self.kind = kind
        self.percent = percent
        self.safeLimitPercent = safeLimitPercent
    }
}

public enum SparklineScrub {
    /// Stationary Safe limit label and callout pill stay visible only at rest.
    public static func stationaryLabelsVisible(isScrubbing: Bool) -> Bool {
        !isScrubbing
    }

    public static func clampedDate(_ date: Date, cycleStart: Date, cycleReset: Date) -> Date {
        min(max(date, cycleStart), cycleReset)
    }

    /// Past readings use actual samples. Future readings follow the projected line.
    public static func reading(
        at date: Date,
        now: Date,
        samples: [SparklineScrubPoint],
        projection: SparklineProjectionSegment?,
        cycleStart: Date,
        cycleReset: Date
    ) -> SparklineScrubReading? {
        guard cycleReset > cycleStart else { return nil }
        let clamped = clampedDate(date, cycleStart: cycleStart, cycleReset: cycleReset)
        let safeLimit = SparklineChartLayout.evenBudgetPercent(
            at: clamped,
            start: cycleStart,
            reset: cycleReset
        )
        if clamped > now {
            let percent = projectedPercent(at: clamped, now: now, samples: samples, projection: projection)
            return SparklineScrubReading(
                date: clamped,
                kind: .projected,
                percent: percent,
                safeLimitPercent: safeLimit
            )
        }
        guard let used = usedPercent(at: clamped, samples: samples) else { return nil }
        return SparklineScrubReading(
            date: clamped,
            kind: .used,
            percent: used,
            safeLimitPercent: safeLimit
        )
    }

    /// Linear interpolation across actual samples. Dates outside the sample span snap to the nearest end.
    public static func usedPercent(at date: Date, samples: [SparklineScrubPoint]) -> Double? {
        let ordered = samples
            .filter { $0.percent.isFinite }
            .sorted { $0.date < $1.date }
        guard let first = ordered.first, let last = ordered.last else { return nil }
        if date <= first.date { return clampPercent(first.percent) }
        if date >= last.date { return clampPercent(last.percent) }
        for index in 1..<ordered.count {
            let left = ordered[index - 1]
            let right = ordered[index]
            guard date <= right.date else { continue }
            let span = right.date.timeIntervalSince(left.date)
            if span <= 0 { return clampPercent(right.percent) }
            let t = date.timeIntervalSince(left.date) / span
            return clampPercent(left.percent + (right.percent - left.percent) * t)
        }
        return clampPercent(last.percent)
    }

    /// Forecast percent at `date`. After a run-out, the line stays clamped at 100%.
    public static func projectedPercent(
        at date: Date,
        now: Date,
        samples: [SparklineScrubPoint],
        projection: SparklineProjectionSegment?
    ) -> Double {
        if let projection {
            if date <= projection.start.date {
                return clampPercent(projection.start.percent)
            }
            if date >= projection.end.date {
                return clampPercent(projection.end.percent)
            }
            let span = projection.end.date.timeIntervalSince(projection.start.date)
            if span <= 0 { return clampPercent(projection.end.percent) }
            let t = date.timeIntervalSince(projection.start.date) / span
            let value = projection.start.percent
                + (projection.end.percent - projection.start.percent) * t
            return clampPercent(value)
        }
        if let used = usedPercent(at: min(date, now), samples: samples) {
            return used
        }
        return 0
    }

    /// Past: `Dec 20, 2:11 PM`. Future: `Tue Dec 22, 10:00 AM`.
    public static func timestampText(
        _ date: Date,
        kind: SparklineScrubKind,
        timeZone: TimeZone = .current
    ) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = timeZone
        formatter.dateFormat = kind == .projected ? "EEE MMM d, h:mm a" : "MMM d, h:mm a"
        return formatter.string(from: date)
    }

    /// `Used 1% · Safe limit 48%` or `Projected 72% · Safe limit 71%`.
    public static func detailText(_ reading: SparklineScrubReading) -> String {
        let label = reading.kind == .projected ? "Projected" : "Used"
        let value = ForecastDisplay.wholeNumber(reading.percent)
        let limit = ForecastDisplay.wholeNumber(reading.safeLimitPercent)
        return "\(label) \(value)% · Safe limit \(limit)%"
    }

    private static func clampPercent(_ value: Double) -> Double {
        guard value.isFinite else { return 0 }
        return min(100, max(0, value))
    }
}
