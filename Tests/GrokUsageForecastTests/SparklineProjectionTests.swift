import XCTest
import GrokUsageForecast

final class SparklineProjectionTests: XCTestCase {
    func testRunOutBeforeResetEndsAtLimit() {
        let segment = project(runOutAt: runOut, projected: 100)
        XCTAssertEqual(segment?.hitsLimit, true)
        XCTAssertEqual(segment?.start.date, lastAt)
        XCTAssertEqual(segment?.start.percent, 34)
        XCTAssertEqual(segment?.end.date, runOut)
        XCTAssertEqual(segment?.end.percent, 100)
    }

    func testRunOutOnResetStillHitsLimit() {
        let segment = project(runOutAt: reset, projected: 100)
        XCTAssertEqual(segment?.hitsLimit, true)
        XCTAssertEqual(segment?.end.date, reset)
        XCTAssertEqual(segment?.end.percent, 100)
    }

    func testNoRunOutProjectsToReset() {
        let segment = project(runOutAt: nil, projected: 72)
        XCTAssertEqual(segment?.hitsLimit, false)
        XCTAssertEqual(segment?.end.date, reset)
        XCTAssertEqual(segment?.end.percent, 72)
    }

    func testProjectedPercentNeverDropsBelowLatestReading() {
        let segment = project(runOutAt: nil, projected: 20)
        XCTAssertEqual(segment?.end.percent, 34)
        XCTAssertEqual(segment?.end.date, reset)
    }

    func testProjectedPercentClampsAtOneHundred() {
        let segment = project(runOutAt: nil, projected: 140)
        XCTAssertEqual(segment?.end.percent, 100)
        XCTAssertEqual(segment?.hitsLimit, false)
    }

    func testAlreadyAtOneHundredSkipsRunOutDot() {
        let segment = SparklineProjection.segment(
            sampleCount: 3,
            lastRecordedAt: lastAt,
            lastPercent: 100,
            cycleStart: start,
            cycleReset: reset,
            runOutAt: runOut,
            projectedPercentAtReset: 100
        )
        XCTAssertEqual(segment?.hitsLimit, false)
        XCTAssertEqual(segment?.end.date, reset)
        XCTAssertEqual(segment?.end.percent, 100)
    }

    func testFewerThanTwoSamplesReturnsNil() {
        XCTAssertNil(
            SparklineProjection.segment(
                sampleCount: 1,
                lastRecordedAt: lastAt,
                lastPercent: 34,
                cycleStart: start,
                cycleReset: reset,
                runOutAt: runOut,
                projectedPercentAtReset: 100
            )
        )
        XCTAssertNil(
            SparklineProjection.segment(
                sampleCount: 0,
                lastRecordedAt: nil,
                lastPercent: nil,
                cycleStart: start,
                cycleReset: reset,
                runOutAt: nil,
                projectedPercentAtReset: 50
            )
        )
    }

    func testMissingCycleBoundsReturnsNil() {
        XCTAssertNil(
            SparklineProjection.segment(
                sampleCount: 4,
                lastRecordedAt: lastAt,
                lastPercent: 34,
                cycleStart: nil,
                cycleReset: reset,
                runOutAt: runOut,
                projectedPercentAtReset: 90
            )
        )
        XCTAssertNil(
            SparklineProjection.segment(
                sampleCount: 4,
                lastRecordedAt: lastAt,
                lastPercent: 34,
                cycleStart: start,
                cycleReset: nil,
                runOutAt: runOut,
                projectedPercentAtReset: 90
            )
        )
        XCTAssertNil(
            SparklineProjection.segment(
                sampleCount: 4,
                lastRecordedAt: lastAt,
                lastPercent: 34,
                cycleStart: nil,
                cycleReset: nil,
                runOutAt: nil,
                projectedPercentAtReset: 90
            )
        )
    }

    func testInvalidCycleBoundsReturnsNil() {
        XCTAssertNil(project(cycleStart: reset, cycleReset: start, runOutAt: runOut, projected: 90))
        XCTAssertNil(project(cycleStart: start, cycleReset: start, runOutAt: nil, projected: 90))
    }

    func testRunOutAfterResetFallsBackToProjectedFinish() {
        let afterReset = reset.addingTimeInterval(3_600)
        let segment = project(runOutAt: afterReset, projected: 88)
        XCTAssertEqual(segment?.hitsLimit, false)
        XCTAssertEqual(segment?.end.date, reset)
        XCTAssertEqual(segment?.end.percent, 88)
    }

    func testRunOutAtOrBeforeLatestSampleFallsBack() {
        XCTAssertEqual(project(runOutAt: lastAt, projected: 80)?.hitsLimit, false)
        XCTAssertEqual(project(runOutAt: lastAt.addingTimeInterval(-60), projected: 80)?.end.date, reset)
    }

    func testNoRunOutAndNoProjectionReturnsNil() {
        XCTAssertNil(project(runOutAt: nil, projected: nil))
    }

    func testLastSampleAtOrAfterResetReturnsNilWithoutRunOut() {
        XCTAssertNil(
            SparklineProjection.segment(
                sampleCount: 2,
                lastRecordedAt: reset,
                lastPercent: 90,
                cycleStart: start,
                cycleReset: reset,
                runOutAt: nil,
                projectedPercentAtReset: 95
            )
        )
    }

    func testNonFiniteLatestReadingReturnsNil() {
        XCTAssertNil(
            SparklineProjection.segment(
                sampleCount: 2,
                lastRecordedAt: lastAt,
                lastPercent: .nan,
                cycleStart: start,
                cycleReset: reset,
                runOutAt: runOut,
                projectedPercentAtReset: 100
            )
        )
    }

    func testCycleAxisTicksCoverFullWindow() {
        let ticks = SparklineProjection.cycleAxisTicks(start: start, reset: reset)
        XCTAssertEqual(ticks.count, 4)
        XCTAssertEqual(ticks.first, start)
        XCTAssertEqual(ticks.last, reset)
        let span = reset.timeIntervalSince(start)
        XCTAssertEqual(ticks[1].timeIntervalSince(start), span / 3, accuracy: 0.001)
        XCTAssertEqual(ticks[2].timeIntervalSince(start), span * 2 / 3, accuracy: 0.001)
    }

    func testShortCycleUsesThreeTicks() {
        let shortReset = start.addingTimeInterval(2 * 86_400)
        let ticks = SparklineProjection.cycleAxisTicks(start: start, reset: shortReset)
        XCTAssertEqual(ticks.count, 3)
        XCTAssertEqual(ticks.first, start)
        XCTAssertEqual(ticks.last, shortReset)
        XCTAssertTrue(SparklineProjection.cycleAxisTicks(start: reset, reset: start).isEmpty)
    }

    private func project(
        cycleStart: Date? = nil,
        cycleReset: Date? = nil,
        runOutAt: Date?,
        projected: Double?
    ) -> SparklineProjectionSegment? {
        SparklineProjection.segment(
            sampleCount: 4,
            lastRecordedAt: lastAt,
            lastPercent: 34,
            cycleStart: cycleStart ?? start,
            cycleReset: cycleReset ?? reset,
            runOutAt: runOutAt,
            projectedPercentAtReset: projected
        )
    }

    private let start = Date(timeIntervalSince1970: 1_766_000_000)
    private var reset: Date { start.addingTimeInterval(7 * 86_400) }
    private var lastAt: Date { start.addingTimeInterval(2 * 86_400) }
    private var runOut: Date { start.addingTimeInterval(5 * 86_400) }
}
