import XCTest
import GrokUsageForecast

final class SparklineChartPlacementTests: XCTestCase {
    func testOnTrackLabelSitsAboveLeftAroundTwoThirds() {
        let placement = SparklineChartLayout.safeLimitPlacement(
            plotWidth: 280,
            plotHeight: 108,
            side: .onTrack
        )
        XCTAssertEqual(placement.t, 0.68, accuracy: 0.0001)
        XCTAssertEqual(placement.side, .onTrack)
        XCTAssertLessThan(placement.label.x, placement.anchor.x)
        XCTAssertLessThan(placement.label.y, placement.anchor.y)
        let distance = hypot(placement.label.x - placement.anchor.x, placement.label.y - placement.anchor.y)
        XCTAssertGreaterThanOrEqual(distance, 12)
        XCTAssertLessThanOrEqual(distance, 14)
        XCTAssertLessThan(placement.rotationRadians, 0)
        XCTAssertEqual(
            placement.rotationRadians,
            -atan2(108.0, 280.0),
            accuracy: 0.0001
        )
    }

    func testAtRiskLabelSitsBelowRightAroundMidCycle() {
        let placement = SparklineChartLayout.safeLimitPlacement(
            plotWidth: 280,
            plotHeight: 108,
            side: .atRisk
        )
        XCTAssertEqual(placement.t, 0.56, accuracy: 0.0001)
        XCTAssertEqual(placement.side, .atRisk)
        XCTAssertGreaterThan(placement.label.x, placement.anchor.x)
        XCTAssertGreaterThan(placement.label.y, placement.anchor.y)
        let distance = hypot(placement.label.x - placement.anchor.x, placement.label.y - placement.anchor.y)
        XCTAssertGreaterThanOrEqual(distance, 12)
        XCTAssertLessThanOrEqual(distance, 14)
        XCTAssertEqual(
            SparklineChartLayout.safeLimitRotationRadians(plotWidth: 280, plotHeight: 108),
            -atan2(108.0, 280.0),
            accuracy: 0.0001
        )
    }

    func testOnTrackPillTextUsesResetDay() {
        XCTAssertEqual(
            SparklineChartLayout.onTrackPillText(percent: 72, reset: localReset),
            "Est. 72% by Dec 24"
        )
        XCTAssertEqual(
            SparklineChartLayout.onTrackPillText(percent: 72.4, reset: localReset),
            "Est. 72.4% by Dec 24"
        )
        XCTAssertEqual(
            SparklineChartLayout.onTrackPillText(percent: 140, reset: localReset),
            "Est. 100% by Dec 24"
        )
    }

    func testRunOutPillTextAndWeekday() {
        XCTAssertEqual(SparklineChartLayout.runOutPillText(localRunOut), "Runs out Tue 10 AM")
        XCTAssertEqual(SparklineChartLayout.runOutWeekday(localRunOut), "Tue")
        XCTAssertEqual(SparklineChartLayout.startAxisLabel(localStart), "Dec 17")
        XCTAssertEqual(SparklineChartLayout.resetAxisLabel(localReset), "Resets Dec 24")
        XCTAssertEqual(SparklineChartLayout.todayLabel, "Today")
    }

    func testRunOutWeekdayShiftsAwayFromToday() {
        let label = SparklineChartLayout.runOutAxisLabel(
            weekday: "Tue",
            runOutT: 0.52,
            todayT: 0.50,
            plotWidth: 280
        )
        XCTAssertFalse(label.isHidden)
        XCTAssertNotEqual(label.xShift, 0)
        let runOutX = 0.52 * 280 + label.xShift
        XCTAssertGreaterThanOrEqual(abs(runOutX - 0.50 * 280), SparklineChartLayout.axisCollisionGap * 0.7)
    }

    func testRunOutWeekdayHidesWhenCrowdedByReset() {
        let label = SparklineChartLayout.runOutAxisLabel(
            weekday: "Thu",
            runOutT: 0.98,
            todayT: 0.40,
            plotWidth: 280
        )
        XCTAssertTrue(label.isHidden)
    }

    func testTuesdayNearResetHidesWhenInsideResetLabelClearance() {
        let plotWidth = 280.0
        let distanceFromRight = 59.0
        let runOutT = (plotWidth - distanceFromRight) / plotWidth
        XCTAssertLessThan(distanceFromRight, SparklineChartLayout.resetLabelGap)
        XCTAssertGreaterThanOrEqual(SparklineChartLayout.resetLabelGap, 82)
        let label = SparklineChartLayout.runOutAxisLabel(
            weekday: "Tue",
            runOutT: runOutT,
            todayT: 0.40,
            plotWidth: plotWidth
        )
        XCTAssertTrue(label.isHidden)
        XCTAssertEqual(label.weekday, "Tue")
    }

    func testRunOutWeekdayHidesWhenCrowdedByStartDate() {
        let label = SparklineChartLayout.runOutAxisLabel(
            weekday: "Thu",
            runOutT: 0.08,
            todayT: 0.40,
            plotWidth: 280
        )
        XCTAssertTrue(label.isHidden)
    }

    func testRunOutWeekdayHidesWhenTodayAndResetCrowdIt() {
        let label = SparklineChartLayout.runOutAxisLabel(
            weekday: "Thu",
            runOutT: 0.97,
            todayT: 0.95,
            plotWidth: 280
        )
        XCTAssertTrue(label.isHidden)
    }

    func testAxisXUsesFullPlotWidth() {
        XCTAssertEqual(SparklineChartLayout.axisX(t: 0, plotWidth: 280), 0, accuracy: 0.001)
        XCTAssertEqual(SparklineChartLayout.axisX(t: 0.5, plotWidth: 280), 140, accuracy: 0.001)
        XCTAssertEqual(SparklineChartLayout.axisX(t: 1, plotWidth: 280), 280, accuracy: 0.001)
    }

    func testTodayHidesAtCycleBoundaries() {
        let start = SparklineChartLayout.todayAxisLabel(todayT: 0.02, plotWidth: 280)
        XCTAssertTrue(start.isHidden)
        let reset = SparklineChartLayout.todayAxisLabel(todayT: 0.98, plotWidth: 280)
        XCTAssertTrue(reset.isHidden)
        let mid = SparklineChartLayout.todayAxisLabel(todayT: 0.5, plotWidth: 280)
        XCTAssertFalse(mid.isHidden)
        XCTAssertEqual(mid.x, 140, accuracy: 0.001)
    }

    func testEstimatedPillWidthFitsLongRunOutCopy() {
        let short = SparklineChartLayout.estimatedPillWidth("Est. 72% by Dec 24")
        let long = SparklineChartLayout.estimatedPillWidth("Runs out Wed 10:30 AM")
        XCTAssertGreaterThan(short, 108)
        XCTAssertGreaterThan(long, 124)
        let center = SparklineChartLayout.runOutPillCenter(
            beaconX: 40,
            pillWidth: long,
            pillHeight: 18,
            plotWidth: 280,
            plotHeight: 108
        )
        XCTAssertGreaterThanOrEqual(center.x - long / 2, 0)
        XCTAssertLessThanOrEqual(center.x + long / 2, 280)
    }

    func testRunOutWeekdayStaysPutWhenClear() {
        let label = SparklineChartLayout.runOutAxisLabel(
            weekday: "Tue",
            runOutT: 0.62,
            todayT: 0.30,
            plotWidth: 280
        )
        XCTAssertFalse(label.isHidden)
        XCTAssertEqual(label.xShift, 0, accuracy: 0.001)
        XCTAssertEqual(label.weekday, "Tue")
    }

    func testOnTrackPillClampsInsidePlot() {
        let center = SparklineChartLayout.onTrackPillCenter(
            endpointY: 18,
            pillWidth: 108,
            pillHeight: 18,
            plotWidth: 280,
            plotHeight: 108
        )
        XCTAssertLessThanOrEqual(center.x + 54, 280)
        XCTAssertGreaterThanOrEqual(center.x - 54, 0)
        XCTAssertGreaterThanOrEqual(center.y - 9, 0)
        XCTAssertLessThanOrEqual(center.y + 9, 108)
        XCTAssertEqual(center.x, 280 - 6 - 54, accuracy: 0.001)
    }

    func testRunOutPillClampsInsidePlot() {
        let center = SparklineChartLayout.runOutPillCenter(
            beaconX: 12,
            pillWidth: 120,
            pillHeight: 18,
            plotWidth: 280,
            plotHeight: 108
        )
        XCTAssertGreaterThanOrEqual(center.x - 60, 0)
        XCTAssertLessThanOrEqual(center.x + 60, 280)
        XCTAssertGreaterThanOrEqual(center.y - 9, 0)
        XCTAssertLessThanOrEqual(center.y + 9, 108)
    }

    private var localStart: Date { localDate(year: 2026, month: 12, day: 17, hour: 9) }
    private var localReset: Date { localDate(year: 2026, month: 12, day: 24, hour: 9) }
    private var localRunOut: Date { localDate(year: 2026, month: 12, day: 22, hour: 10) }

    private func localDate(year: Int, month: Int, day: Int, hour: Int) -> Date {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        calendar.locale = Locale(identifier: "en_US_POSIX")
        return calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour))!
    }
}
