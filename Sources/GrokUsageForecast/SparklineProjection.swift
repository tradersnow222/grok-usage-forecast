import Foundation

// User rule: pure projection math stays testable and out of the SwiftUI view.

/// One point on the weekly usage chart.
public struct SparklineProjectionPoint: Equatable, Sendable {
    public let date: Date
    public let percent: Double

    public init(date: Date, percent: Double) {
        self.date = date
        self.percent = percent
    }
}

/// Dashed forecast from the latest sample to either run-out or the reset day.
public struct SparklineProjectionSegment: Equatable, Sendable {
    public let start: SparklineProjectionPoint
    public let end: SparklineProjectionPoint
    /// True when the line meets 100% at `end` on or before reset.
    public let hitsLimit: Bool

    public init(start: SparklineProjectionPoint, end: SparklineProjectionPoint, hitsLimit: Bool) {
        self.start = start
        self.end = end
        self.hitsLimit = hitsLimit
    }
}

public enum SparklineProjection {
    /// Forecast segment for the chart.
    /// Nil when there are fewer than two samples, the latest reading is unusable,
    /// the cycle bounds are missing or reversed, or there is nothing to project.
    /// A run-out on or before reset, and still ahead of the latest sample, ends at 100%.
    /// Otherwise the line ends at reset using the projected percent, clamped to 0...100
    /// and never below the latest reading. A reading already at 100% skips the run-out dot.
    public static func segment(
        sampleCount: Int,
        lastRecordedAt: Date?,
        lastPercent: Double?,
        cycleStart: Date?,
        cycleReset: Date?,
        runOutAt: Date?,
        projectedPercentAtReset: Double?
    ) -> SparklineProjectionSegment? {
        guard sampleCount >= 2 else { return nil }
        guard let lastRecordedAt, let lastPercent, lastPercent.isFinite else { return nil }
        guard let cycleStart, let cycleReset, cycleReset > cycleStart else { return nil }

        let start = SparklineProjectionPoint(date: lastRecordedAt, percent: lastPercent)
        if lastPercent < 100,
           let runOutAt,
           runOutAt > lastRecordedAt,
           runOutAt <= cycleReset {
            return SparklineProjectionSegment(
                start: start,
                end: SparklineProjectionPoint(date: runOutAt, percent: 100),
                hitsLimit: true
            )
        }

        guard let projectedPercentAtReset, projectedPercentAtReset.isFinite else { return nil }
        guard cycleReset > lastRecordedAt else { return nil }
        let endPercent = min(100, max(lastPercent, projectedPercentAtReset))
        return SparklineProjectionSegment(
            start: start,
            end: SparklineProjectionPoint(date: cycleReset, percent: endPercent),
            hitsLimit: false
        )
    }

    /// Three dates on a short cycle, four on a cycle of three days or more.
    /// The first tick is `start` and the last tick is `reset`.
    public static func cycleAxisTicks(start: Date, reset: Date) -> [Date] {
        guard reset > start else { return [] }
        let span = reset.timeIntervalSince(start)
        let fractions = span >= 3 * 86_400 ? [0.0, 1.0 / 3.0, 2.0 / 3.0, 1.0] : [0.0, 0.5, 1.0]
        return fractions.map { start.addingTimeInterval(span * $0) }
    }
}
