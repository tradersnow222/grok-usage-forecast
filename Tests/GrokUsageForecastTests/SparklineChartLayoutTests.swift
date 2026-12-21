import XCTest
import GrokUsageForecast

final class SparklineChartLayoutTests: XCTestCase {
    func testDefaultWeeklySafeLimitRates() {
        XCTAssertEqual(
            SparklineChartLayout.safeLimitLabel(mode: .perDay, cycleStart: start, cycleReset: reset),
            "Safe limit · 14.3%/day"
        )
        XCTAssertEqual(
            SparklineChartLayout.safeLimitLabel(mode: .perHour, cycleStart: start, cycleReset: reset),
            "Safe limit · 0.6%/hr"
        )
        XCTAssertEqual(
            SparklineChartLayout.safeLimitLabel(mode: .runOut, cycleStart: start, cycleReset: reset),
            "Safe limit · 14.3%/day"
        )
        XCTAssertEqual(SparklineChartLayout.cycleDays(start: start, reset: reset), 7, accuracy: 0.0001)
        XCTAssertEqual(SparklineChartLayout.cycleHours(start: start, reset: reset), 168, accuracy: 0.0001)
    }

    func testMissingOrInvalidCycleUsesSevenDayDefault() {
        XCTAssertEqual(SparklineChartLayout.cycleDays(start: nil, reset: reset), 7)
        XCTAssertEqual(SparklineChartLayout.cycleDays(start: start, reset: nil), 7)
        XCTAssertEqual(SparklineChartLayout.cycleDays(start: reset, reset: start), 7)
        XCTAssertEqual(SparklineChartLayout.cycleDays(start: start, reset: start), 7)
        XCTAssertEqual(SparklineChartLayout.cycleHours(start: nil, reset: nil), 168)
        XCTAssertEqual(
            SparklineChartLayout.safeLimitLabel(mode: .perDay, cycleStart: nil, cycleReset: nil),
            "Safe limit · 14.3%/day"
        )
        XCTAssertEqual(
            SparklineChartLayout.safeLimitLabel(mode: .perHour, cycleStart: start, cycleReset: start),
            "Safe limit · 0.6%/hr"
        )
        XCTAssertEqual(
            SparklineChartLayout.safeLimitLabel(mode: .runOut, cycleStart: nil, cycleReset: reset),
            "Safe limit · 14.3%/day"
        )
    }

    func testCustomCycleDurationsFormatToOneDecimal() {
        let fiveDay = start.addingTimeInterval(5 * 86_400)
        XCTAssertEqual(
            SparklineChartLayout.safeLimitLabel(mode: .perDay, cycleStart: start, cycleReset: fiveDay),
            "Safe limit · 20.0%/day"
        )
        XCTAssertEqual(
            SparklineChartLayout.safeLimitLabel(mode: .perHour, cycleStart: start, cycleReset: fiveDay),
            "Safe limit · 0.8%/hr"
        )
        let tenDay = start.addingTimeInterval(10 * 86_400)
        XCTAssertEqual(
            SparklineChartLayout.safeLimitLabel(mode: .perDay, cycleStart: start, cycleReset: tenDay),
            "Safe limit · 10.0%/day"
        )
        XCTAssertEqual(
            SparklineChartLayout.safeLimitLabel(mode: .perHour, cycleStart: start, cycleReset: tenDay),
            "Safe limit · 0.4%/hr"
        )
        XCTAssertEqual(
            SparklineChartLayout.safeLimitLabel(mode: .runOut, cycleStart: start, cycleReset: tenDay),
            "Safe limit · 10.0%/day"
        )
    }

    func testSafeLimitCopyHasNoDashes() {
        let labels = [
            SparklineChartLayout.safeLimitLabel(mode: .perDay, cycleStart: start, cycleReset: reset),
            SparklineChartLayout.safeLimitLabel(mode: .perHour, cycleStart: start, cycleReset: reset),
            SparklineChartLayout.safeLimitLabel(mode: .runOut, cycleStart: start, cycleReset: reset),
            SparklineChartLayout.onTrackPillText(percent: 72, reset: reset),
            SparklineChartLayout.runOutPillText(runOut),
            SparklineChartLayout.usedLegend,
            SparklineChartLayout.projectedLegend
        ]
        for label in labels {
            XCTAssertFalse(label.contains("\u{2014}"), label)
            XCTAssertFalse(label.contains("\u{2013}"), label)
        }
        XCTAssertEqual(SparklineChartLayout.usedLegend, "Used")
        XCTAssertEqual(SparklineChartLayout.projectedLegend, "Projected")
    }

    func testCurveBelowDiagonalIsOnTrack() {
        let samples = [
            (date: start, percent: 0.0),
            (date: start.addingTimeInterval(2 * 86_400), percent: 18.0),
            (date: start.addingTimeInterval(3.5 * 86_400), percent: 34.0)
        ]
        let forecast = SparklineProjectionSegment(
            start: SparklineProjectionPoint(date: samples[2].date, percent: 34),
            end: SparklineProjectionPoint(date: reset, percent: 72),
            hitsLimit: false
        )
        XCTAssertEqual(
            SparklineChartLayout.curveSide(
                samples: samples,
                forecast: forecast,
                cycleStart: start,
                cycleReset: reset
            ),
            .onTrack
        )
    }

    func testCurveAboveDiagonalIsAtRisk() {
        let samples = [
            (date: start, percent: 0.0),
            (date: start.addingTimeInterval(86_400), percent: 28.0)
        ]
        XCTAssertEqual(
            SparklineChartLayout.curveSide(
                samples: samples,
                forecast: nil,
                cycleStart: start,
                cycleReset: reset
            ),
            .atRisk
        )
    }

    func testForecastHittingLimitIsAtRisk() {
        let last = start.addingTimeInterval(3 * 86_400)
        let forecast = SparklineProjectionSegment(
            start: SparklineProjectionPoint(date: last, percent: 70),
            end: SparklineProjectionPoint(date: runOut, percent: 100),
            hitsLimit: true
        )
        XCTAssertEqual(
            SparklineChartLayout.curveSide(
                samples: [(date: last, percent: 40)],
                forecast: forecast,
                cycleStart: start,
                cycleReset: reset
            ),
            .atRisk
        )
    }

    func testMissingCycleBoundsStayOnTrack() {
        XCTAssertEqual(
            SparklineChartLayout.curveSide(
                samples: [(date: start, percent: 90)],
                forecast: nil,
                cycleStart: nil,
                cycleReset: reset
            ),
            .onTrack
        )
    }

    func testCycleFractionClampsToWindow() {
        XCTAssertEqual(SparklineChartLayout.cycleFraction(date: start, start: start, reset: reset), 0)
        XCTAssertEqual(SparklineChartLayout.cycleFraction(date: reset, start: start, reset: reset), 1)
        XCTAssertEqual(
            SparklineChartLayout.cycleFraction(
                date: start.addingTimeInterval(3.5 * 86_400),
                start: start,
                reset: reset
            ),
            0.5,
            accuracy: 0.0001
        )
        XCTAssertEqual(
            SparklineChartLayout.evenBudgetPercent(
                at: start.addingTimeInterval(3.5 * 86_400),
                start: start,
                reset: reset
            ),
            50,
            accuracy: 0.0001
        )
    }

    private let start = Date(timeIntervalSince1970: 1_766_000_000)
    private var reset: Date { start.addingTimeInterval(7 * 86_400) }
    private var runOut: Date { start.addingTimeInterval(5 * 86_400) }
}
