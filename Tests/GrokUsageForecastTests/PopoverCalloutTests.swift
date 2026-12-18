import XCTest
import GrokUsageForecast

final class PopoverCalloutTests: XCTestCase {
    func testAtRiskWatchAndOnTrackSubline() throws {
        let reset = localDate(year: 2026, month: 12, day: 24, hour: 6, minute: 9)
        let now = reset.addingTimeInterval(-5 * day)
        let runOut = localDate(year: 2026, month: 12, day: 23, hour: 1, minute: 37)

        let atRisk = callout(
            runOutAt: runOut,
            band: .likelyToRunOut,
            percentLeft: 65,
            reset: reset,
            now: now,
            mode: .perDay
        )
        XCTAssertEqual(atRisk.headline, "Runs out Wed, Dec 23 at 1:37 AM")
        XCTAssertEqual(atRisk.detail, "Stay under 13%/day to last until reset")
        let daily = try XCTUnwrap(
            PopoverCopy.allowanceRate(remainingPercent: 65, now: now, reset: reset, mode: .perDay)
        )
        XCTAssertEqual(daily, 13, accuracy: 0.000_001)

        let watch = callout(
            runOutAt: runOut,
            band: .tightPace,
            percentLeft: 65,
            reset: reset,
            now: now,
            mode: .perDay
        )
        XCTAssertEqual(watch.headline, "Runs out Wed, Dec 23 at 1:37 AM")
        XCTAssertEqual(watch.detail, "Stay under 13%/day to last until reset")

        let onTrack = callout(
            runOutAt: nil,
            band: .onTrack,
            percentLeft: 75,
            reset: reset,
            now: now,
            mode: .perDay
        )
        XCTAssertEqual(onTrack.headline, "On track through Thu, Dec 24")
        XCTAssertEqual(onTrack.detail, "Up to 15%/day available until reset")
        let oneDay = callout(
            runOutAt: nil,
            band: .onTrack,
            percentLeft: 4.2,
            reset: now.addingTimeInterval(day),
            now: now,
            mode: .perDay
        )
        XCTAssertEqual(oneDay.detail, "Up to 4.2%/day available until reset")
    }

    func testHourlyAndRunOutUnits() {
        let reset = localDate(year: 2026, month: 12, day: 24, hour: 6, minute: 9)
        let now = reset.addingTimeInterval(-day)

        let atRisk = callout(
            runOutAt: reset,
            band: .likelyToRunOut,
            percentLeft: 14.4,
            reset: reset,
            now: now,
            mode: .perHour
        )
        XCTAssertEqual(atRisk.detail, "Stay under 0.6%/hr to last until reset")

        let onTrack = callout(
            runOutAt: nil,
            band: .onTrack,
            percentLeft: 16.8,
            reset: reset,
            now: now,
            mode: .perHour
        )
        XCTAssertEqual(onTrack.detail, "Up to 0.7%/hr available until reset")

        let runOutMode = callout(
            runOutAt: reset,
            band: .tightPace,
            percentLeft: 65,
            reset: reset.addingTimeInterval(4 * day),
            now: now,
            mode: .runOut
        )
        XCTAssertEqual(runOutMode.detail, "Stay under 13%/day to last until reset")
    }

    func testLimitReachedAndMissingTime() {
        let reset = localDate(year: 2026, month: 12, day: 24, hour: 6, minute: 9)
        let now = reset.addingTimeInterval(-(5 * day + 2 * hour))
        let reached = callout(
            runOutAt: nil,
            band: .likelyToRunOut,
            percentLeft: 0,
            reset: reset,
            now: now,
            mode: .perDay
        )
        XCTAssertEqual(reached.headline, "Weekly limit reached")
        XCTAssertEqual(reached.detail, "Resets Thu, Dec 24 (5d 2h left)")

        let usedUp = callout(
            runOutAt: nil,
            band: .onTrack,
            percentLeft: -4,
            reset: nil,
            now: now,
            mode: .perHour
        )
        XCTAssertEqual(usedUp.headline, "Weekly limit reached")
        XCTAssertEqual(usedUp.detail, "Reset date unavailable")

        let noTime = callout(
            runOutAt: nil,
            band: .onTrack,
            percentLeft: 40,
            reset: now,
            now: now,
            mode: .perDay
        )
        XCTAssertNil(noTime.detail)
        XCTAssertNil(PopoverCopy.allowanceRate(remainingPercent: 40, now: now, reset: now, mode: .perHour))
        XCTAssertNil(
            PopoverCopy.allowanceRate(
                remainingPercent: 40,
                now: now,
                reset: now.addingTimeInterval(-hour),
                mode: .perDay
            )
        )
        XCTAssertNil(PopoverCopy.allowanceRate(remainingPercent: 40, now: now, reset: nil, mode: .perDay))
        XCTAssertNil(PopoverCopy.allowanceRate(remainingPercent: .nan, now: now, reset: reset, mode: .perDay))
        XCTAssertNil(PopoverCopy.allowanceRate(remainingPercent: .infinity, now: now, reset: reset, mode: .perHour))

        let lines = [reached.detail, usedUp.detail, atRiskLine(now: now, reset: reset)]
            .compactMap { $0 }
            .joined(separator: " ")
        XCTAssertFalse(lines.contains("nan"))
        XCTAssertFalse(lines.contains("inf"))
        XCTAssertFalse(lines.contains("—"))
        XCTAssertFalse(lines.contains("–"))
    }

    private func atRiskLine(now: Date, reset: Date) -> String? {
        callout(
            runOutAt: reset,
            band: .likelyToRunOut,
            percentLeft: 65,
            reset: reset,
            now: now,
            mode: .perDay
        ).detail
    }

    private func callout(
        runOutAt: Date?,
        band: PaceBand,
        percentLeft: Double,
        reset: Date?,
        now: Date,
        mode: BurnRateDisplayMode
    ) -> ForecastCallout {
        PopoverCopy.forecastCallout(
            runOutAt: runOutAt,
            band: band,
            percentLeft: percentLeft,
            reset: reset,
            now: now,
            mode: mode
        )
    }

    private func localDate(year: Int, month: Int, day: Int, hour: Int, minute: Int) -> Date {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        return calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute))!
    }

    private let day: TimeInterval = 86_400
    private let hour: TimeInterval = 3_600
}
