import XCTest
import GrokUsageForecast

final class SparklineScrubTests: XCTestCase {
    func testPastScrubShowsUsedAndSafeLimit() {
        let hover = start.addingTimeInterval(2.5 * 86_400)
        let reading = SparklineScrub.reading(
            at: hover,
            now: now,
            samples: samples,
            projection: onTrackProjection,
            cycleStart: start,
            cycleReset: reset
        )
        XCTAssertEqual(reading?.kind, .used)
        XCTAssertEqual(reading?.percent ?? -1, 25, accuracy: 0.001)
        XCTAssertEqual(reading?.safeLimitPercent ?? -1, 2.5 / 7 * 100, accuracy: 0.001)
        XCTAssertEqual(
            SparklineScrub.detailText(reading!),
            "Used 25% · Safe limit 36%"
        )
    }

    func testFutureScrubShowsProjectedAndSafeLimit() {
        let hover = start.addingTimeInterval(5 * 86_400)
        let reading = SparklineScrub.reading(
            at: hover,
            now: now,
            samples: samples,
            projection: onTrackProjection,
            cycleStart: start,
            cycleReset: reset
        )
        XCTAssertEqual(reading?.kind, .projected)
        XCTAssertEqual(reading?.percent ?? -1, 56, accuracy: 0.001)
        XCTAssertEqual(reading?.safeLimitPercent ?? -1, 5.0 / 7.0 * 100, accuracy: 0.001)
        XCTAssertEqual(
            SparklineScrub.detailText(reading!),
            "Projected 56% · Safe limit 71%"
        )
    }

    func testProjectedPercentClampsAtOneHundredPastRunOut() {
        let hover = start.addingTimeInterval(6 * 86_400)
        let reading = SparklineScrub.reading(
            at: hover,
            now: now,
            samples: samples,
            projection: atRiskProjection,
            cycleStart: start,
            cycleReset: reset
        )
        XCTAssertEqual(reading?.kind, .projected)
        XCTAssertEqual(reading?.percent ?? -1, 100, accuracy: 0.001)
        XCTAssertEqual(
            SparklineScrub.detailText(reading!),
            "Projected 100% · Safe limit 86%"
        )
    }

    func testBoundaryTimestampsCycleStartNowAndReset() {
        let atStart = SparklineScrub.reading(
            at: start,
            now: now,
            samples: samples,
            projection: onTrackProjection,
            cycleStart: start,
            cycleReset: reset
        )
        XCTAssertEqual(atStart?.kind, .used)
        XCTAssertEqual(atStart?.date, start)
        XCTAssertEqual(atStart?.percent ?? -1, 0, accuracy: 0.001)
        XCTAssertEqual(atStart?.safeLimitPercent ?? -1, 0, accuracy: 0.001)

        let atNow = SparklineScrub.reading(
            at: now,
            now: now,
            samples: samples,
            projection: onTrackProjection,
            cycleStart: start,
            cycleReset: reset
        )
        XCTAssertEqual(atNow?.kind, .used)
        XCTAssertEqual(atNow?.date, now)
        XCTAssertEqual(atNow?.percent ?? -1, 40, accuracy: 0.001)

        let atReset = SparklineScrub.reading(
            at: reset,
            now: now,
            samples: samples,
            projection: onTrackProjection,
            cycleStart: start,
            cycleReset: reset
        )
        XCTAssertEqual(atReset?.kind, .projected)
        XCTAssertEqual(atReset?.date, reset)
        XCTAssertEqual(atReset?.percent ?? -1, 72, accuracy: 0.001)
        XCTAssertEqual(atReset?.safeLimitPercent ?? -1, 100, accuracy: 0.001)
    }

    func testStationaryLabelsHideWhileScrubbing() {
        XCTAssertTrue(SparklineScrub.stationaryLabelsVisible(isScrubbing: false))
        XCTAssertFalse(SparklineScrub.stationaryLabelsVisible(isScrubbing: true))
    }

    func testTimestampCopyForPastAndFuture() {
        let zone = TimeZone(secondsFromGMT: 0)!
        XCTAssertEqual(
            SparklineScrub.timestampText(pastStamp, kind: .used, timeZone: zone),
            "Dec 20, 2:11 PM"
        )
        XCTAssertEqual(
            SparklineScrub.timestampText(futureStamp, kind: .projected, timeZone: zone),
            "Tue Dec 22, 10:00 AM"
        )
        let copy = [
            SparklineScrub.timestampText(pastStamp, kind: .used, timeZone: zone),
            SparklineScrub.timestampText(futureStamp, kind: .projected, timeZone: zone),
            SparklineScrub.detailText(
                SparklineScrubReading(date: pastStamp, kind: .used, percent: 1, safeLimitPercent: 48)
            )
        ]
        for text in copy {
            XCTAssertFalse(text.contains("\u{2014}"), text)
            XCTAssertFalse(text.contains("\u{2013}"), text)
        }
        XCTAssertEqual(
            SparklineScrub.detailText(
                SparklineScrubReading(date: pastStamp, kind: .used, percent: 1, safeLimitPercent: 48)
            ),
            "Used 1% · Safe limit 48%"
        )
    }

    func testHoverOutsideCycleClampsToBounds() {
        let before = SparklineScrub.reading(
            at: start.addingTimeInterval(-3_600),
            now: now,
            samples: samples,
            projection: onTrackProjection,
            cycleStart: start,
            cycleReset: reset
        )
        XCTAssertEqual(before?.date, start)
        let after = SparklineScrub.reading(
            at: reset.addingTimeInterval(3_600),
            now: now,
            samples: samples,
            projection: onTrackProjection,
            cycleStart: start,
            cycleReset: reset
        )
        XCTAssertEqual(after?.date, reset)
    }

    private let start = Date(timeIntervalSince1970: 1_766_188_800)
    private var reset: Date { start.addingTimeInterval(7 * 86_400) }
    private var now: Date { start.addingTimeInterval(3 * 86_400) }
    private var pastStamp: Date { Date(timeIntervalSince1970: 1_797_775_860) }
    private var futureStamp: Date { Date(timeIntervalSince1970: 1_797_933_600) }

    private var samples: [SparklineScrubPoint] {
        [
            SparklineScrubPoint(date: start, percent: 0),
            SparklineScrubPoint(date: start.addingTimeInterval(2 * 86_400), percent: 10),
            SparklineScrubPoint(date: now, percent: 40)
        ]
    }

    private var onTrackProjection: SparklineProjectionSegment {
        SparklineProjectionSegment(
            start: SparklineProjectionPoint(date: now, percent: 40),
            end: SparklineProjectionPoint(date: reset, percent: 72),
            hitsLimit: false
        )
    }

    private var atRiskProjection: SparklineProjectionSegment {
        SparklineProjectionSegment(
            start: SparklineProjectionPoint(date: now, percent: 40),
            end: SparklineProjectionPoint(date: start.addingTimeInterval(5 * 86_400), percent: 100),
            hitsLimit: true
        )
    }
}
