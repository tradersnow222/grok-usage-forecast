import Foundation

// User rule: pure chart formatting and placement stay testable and out of the view.

public enum SparklineCurveSide: String, Equatable, Sendable {
    case onTrack
    case atRisk
}

public struct SparklinePlotPoint: Equatable, Sendable {
    public let x: Double
    public let y: Double

    public init(x: Double, y: Double) {
        self.x = x
        self.y = y
    }
}

public struct SparklineSafeLimitPlacement: Equatable, Sendable {
    public let t: Double
    public let anchor: SparklinePlotPoint
    public let label: SparklinePlotPoint
    public let rotationRadians: Double
    public let side: SparklineCurveSide
}

public struct SparklineRunOutAxisLabel: Equatable, Sendable {
    public let weekday: String
    public let t: Double
    public let xShift: Double
    public let isHidden: Bool
}

public struct SparklineTodayAxisLabel: Equatable, Sendable {
    public let x: Double
    public let isHidden: Bool
}
public enum SparklineChartLayout {
    public static let defaultCycleDays = 7.0
    public static let defaultCycleHours = 168.0
    public static let safeLimitOffset = 13.0
    public static let onTrackLabelT = 0.68
    public static let atRiskLabelT = 0.56
    public static let usedLegend = "Used"
    public static let projectedLegend = "Projected"
    public static let todayLabel = "Today"
    public static let axisCollisionGap = 36.0
    /// `Resets Dec 24` is about 65pt, plus half of `Tue` and padding.
    public static let resetLabelGap = 82.0
    /// Left start date plus half the run-out weekday and padding.
    public static let startLabelGap = 52.0
    public static let todayStartGap = 48.0
    public static let todayResetGap = 88.0

    /// Active cycle length in days. Missing, reversed, or non-finite windows use 7 days.
    public static func cycleDays(start: Date?, reset: Date?) -> Double {
        guard let start, let reset else { return defaultCycleDays }
        let days = reset.timeIntervalSince(start) / 86_400
        guard days.isFinite, days > 0 else { return defaultCycleDays }
        return days
    }

    public static func cycleHours(start: Date?, reset: Date?) -> Double {
        cycleDays(start: start, reset: reset) * 24
    }

    /// Even-budget rate for the active Burn Rate mode. Run-out falls back to `/day`.
    public static func safeLimitRate(
        mode: BurnRateDisplayMode,
        cycleStart: Date?,
        cycleReset: Date?
    ) -> Double {
        switch mode {
        case .perHour:
            return 100 / cycleHours(start: cycleStart, reset: cycleReset)
        case .perDay, .runOut:
            return 100 / cycleDays(start: cycleStart, reset: cycleReset)
        }
    }

    /// `Safe limit · 14.3%/day` or `Safe limit · 0.6%/hr`. Always one decimal place.
    public static func safeLimitLabel(
        mode: BurnRateDisplayMode,
        cycleStart: Date?,
        cycleReset: Date?
    ) -> String {
        let rate = safeLimitRate(mode: mode, cycleStart: cycleStart, cycleReset: cycleReset)
        let unit = mode == .perHour ? "/hr" : "/day"
        return String(format: "Safe limit · %.1f%%%@", rate, unit)
    }

    public static func cycleFraction(date: Date, start: Date, reset: Date) -> Double {
        let span = reset.timeIntervalSince(start)
        guard span > 0, span.isFinite else { return 0 }
        let fraction = date.timeIntervalSince(start) / span
        guard fraction.isFinite else { return 0 }
        return min(1, max(0, fraction))
    }

    public static func evenBudgetPercent(at date: Date, start: Date, reset: Date) -> Double {
        cycleFraction(date: date, start: start, reset: reset) * 100
    }

    /// At Risk when any used or forecast point sits above the even-budget diagonal.
    public static func curveSide(
        samples: [(date: Date, percent: Double)],
        forecast: SparklineProjectionSegment?,
        cycleStart: Date?,
        cycleReset: Date?
    ) -> SparklineCurveSide {
        guard let cycleStart, let cycleReset, cycleReset > cycleStart else { return .onTrack }
        for sample in samples where sample.percent.isFinite {
            if sample.percent > evenBudgetPercent(at: sample.date, start: cycleStart, reset: cycleReset) + 0.05 {
                return .atRisk
            }
        }
        if let forecast {
            if forecast.hitsLimit { return .atRisk }
            let points = [forecast.start, forecast.end]
            for point in points where point.percent.isFinite {
                if point.percent > evenBudgetPercent(at: point.date, start: cycleStart, reset: cycleReset) + 0.05 {
                    return .atRisk
                }
            }
        }
        return .onTrack
    }

    /// Screen Y grows downward. `atan2(plotHeight, plotWidth)` is the diagonal rise;
    /// SwiftUI rotation is clockwise-positive, so the label uses the negated angle
    /// and reads uphill from bottom-left to top-right.
    public static func safeLimitRotationRadians(plotWidth: Double, plotHeight: Double) -> Double {
        -atan2(max(plotHeight, 0), max(plotWidth, 0.0001))
    }

    public static func safeLimitPlacement(
        plotWidth: Double,
        plotHeight: Double,
        side: SparklineCurveSide
    ) -> SparklineSafeLimitPlacement {
        let width = max(plotWidth, 1)
        let height = max(plotHeight, 1)
        let t = side == .atRisk ? atRiskLabelT : onTrackLabelT
        let anchor = SparklinePlotPoint(x: t * width, y: (1 - t) * height)
        let length = hypot(width, height)
        let offset = safeLimitOffset
        let unitX: Double
        let unitY: Double
        if side == .onTrack {
            unitX = -height / length
            unitY = -width / length
        } else {
            unitX = height / length
            unitY = width / length
        }
        let label = SparklinePlotPoint(
            x: anchor.x + unitX * offset,
            y: anchor.y + unitY * offset
        )
        return SparklineSafeLimitPlacement(
            t: t,
            anchor: anchor,
            label: label,
            rotationRadians: safeLimitRotationRadians(plotWidth: width, plotHeight: height),
            side: side
        )
    }

    /// `Est. 72% by Dec 24`.
    public static func onTrackPillText(percent: Double, reset: Date) -> String {
        let value = percent.isFinite ? min(100, max(0, percent)) : 0
        return "Est. \(ForecastDisplay.percentString(value))% by \(PopoverCopy.resetDay(reset))"
    }

    /// `Runs out Tue 10 AM`.
    public static func runOutPillText(_ date: Date) -> String {
        "Runs out \(PopoverCopy.weekdayHour(date))"
    }

    public static func runOutWeekday(_ date: Date) -> String {
        ForecastDisplay.shortWeekday(date)
    }

    public static func startAxisLabel(_ date: Date) -> String {
        PopoverCopy.resetDay(date)
    }

    public static func resetAxisLabel(_ date: Date) -> String {
        PopoverCopy.resetsLabel(date)
    }

    public static func axisX(t: Double, plotWidth: Double) -> Double {
        min(1, max(0, t)) * max(plotWidth, 1)
    }

    public static func todayAxisLabel(todayT: Double, plotWidth: Double) -> SparklineTodayAxisLabel {
        let width = max(plotWidth, 1)
        let x = axisX(t: todayT, plotWidth: width)
        let hidden = x < todayStartGap || width - x < todayResetGap
        return SparklineTodayAxisLabel(x: min(max(x, 18), width - 18), isHidden: hidden)
    }

    public static func estimatedPillWidth(_ text: String) -> Double {
        max(72, Double(text.count) * 6.2 + 18)
    }

    /// Hide or shift the coral weekday when it would collide with Today or Resets.
    public static func runOutAxisLabel(
        weekday: String,
        runOutT: Double,
        todayT: Double,
        plotWidth: Double
    ) -> SparklineRunOutAxisLabel {
        let width = max(plotWidth, 1)
        let runOutX = min(1, max(0, runOutT)) * width
        let todayX = min(1, max(0, todayT)) * width
        let resetX = width
        if resetX - runOutX < resetLabelGap || runOutX < startLabelGap {
            return SparklineRunOutAxisLabel(weekday: weekday, t: min(1, max(0, runOutT)), xShift: 0, isHidden: true)
        }
        var shift = 0.0
        if abs(runOutX - todayX) < axisCollisionGap {
            shift = runOutX >= todayX ? axisCollisionGap : -axisCollisionGap
        }
        let finalX = runOutX + shift
        let hitsToday = abs(finalX - todayX) < axisCollisionGap
        let hitsReset = resetX - finalX < resetLabelGap
        let hitsStart = finalX < startLabelGap
        let hidden = hitsToday || hitsReset || hitsStart || finalX < 8 || finalX > width - 8
        return SparklineRunOutAxisLabel(
            weekday: weekday,
            t: min(1, max(0, runOutT)),
            xShift: hidden ? 0 : shift,
            isHidden: hidden
        )
    }

    /// Keep a pill fully inside the plot. `x` and `y` are the pill center.
    public static func clampedPillCenter(
        preferredX: Double,
        preferredY: Double,
        pillWidth: Double,
        pillHeight: Double,
        plotWidth: Double,
        plotHeight: Double
    ) -> SparklinePlotPoint {
        let halfW = max(pillWidth, 0) / 2
        let halfH = max(pillHeight, 0) / 2
        let minX = halfW
        let maxX = max(halfW, plotWidth - halfW)
        let minY = halfH
        let maxY = max(halfH, plotHeight - halfH)
        return SparklinePlotPoint(
            x: min(max(preferredX, minX), maxX),
            y: min(max(preferredY, minY), maxY)
        )
    }

    /// On Track pill sits above the forecast endpoint, 6pt left of the reset rule.
    public static func onTrackPillCenter(
        endpointY: Double,
        pillWidth: Double,
        pillHeight: Double,
        plotWidth: Double,
        plotHeight: Double
    ) -> SparklinePlotPoint {
        let preferredX = plotWidth - 6 - pillWidth / 2
        let preferredY = endpointY - pillHeight / 2 - 8
        return clampedPillCenter(
            preferredX: preferredX,
            preferredY: preferredY,
            pillWidth: pillWidth,
            pillHeight: pillHeight,
            plotWidth: plotWidth,
            plotHeight: plotHeight
        )
    }

    /// At Risk pill sits above and left of the run-out drop rule.
    public static func runOutPillCenter(
        beaconX: Double,
        pillWidth: Double,
        pillHeight: Double,
        plotWidth: Double,
        plotHeight: Double
    ) -> SparklinePlotPoint {
        let preferredX = beaconX - pillWidth / 2 - 10
        let preferredY = pillHeight / 2 + 6
        return clampedPillCenter(
            preferredX: preferredX,
            preferredY: preferredY,
            pillWidth: pillWidth,
            pillHeight: pillHeight,
            plotWidth: plotWidth,
            plotHeight: plotHeight
        )
    }
}
