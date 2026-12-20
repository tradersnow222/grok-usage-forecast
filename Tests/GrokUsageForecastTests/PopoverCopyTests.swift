import XCTest
import GrokUsageForecast

final class PopoverCopyTests: XCTestCase {
    func testResetDurationFormatting() {
        let now = Date(timeIntervalSince1970: 1_700_000_000)
        XCTAssertEqual(duration(now, 13 * day + 4 * hour), "13d 4h")
        XCTAssertEqual(duration(now, 13 * day), "13d")
        XCTAssertEqual(duration(now, 316 * hour + 48 * minute), "13d 4h")
        XCTAssertEqual(duration(now, 5 * hour + 12 * minute), "5h 12m")
        XCTAssertEqual(duration(now, 5 * hour), "5h 0m")
        XCTAssertEqual(duration(now, 42 * minute), "42m")
        XCTAssertEqual(duration(now, 30), "<1m")
        XCTAssertEqual(duration(now, 0), "<1m")
        XCTAssertEqual(duration(now, -90), "<1m")
        let raw = duration(now, 316 * hour + 48 * minute)
        XCTAssertFalse(raw.contains("316h"))
        XCTAssertFalse(raw.contains("before reset"))
        XCTAssertEqual(PopoverCopy.durationLeft(from: now, until: now.addingTimeInterval(13 * day + 4 * hour)), "13d 4h left")
    }

    func testResetsMonthDayInLocalTimezone() {
        let date = localDate(year: 2026, month: 12, day: 31, hour: 16, minute: 0)
        XCTAssertEqual(PopoverCopy.resetDay(date), "Dec 31")
        XCTAssertEqual(PopoverCopy.resetsLabel(date), "Resets Dec 31")
    }

    func testStatusPillLabels() {
        XCTAssertEqual(PopoverCopy.statusLabel(for: .onTrack), "On Track")
        XCTAssertEqual(PopoverCopy.statusLabel(for: .tightPace), "Watch")
        XCTAssertEqual(PopoverCopy.statusLabel(for: .likelyToRunOut), "At Risk")
        XCTAssertEqual(PopoverCopy.statusLabel(for: nil), "Syncing")
        XCTAssertFalse(PopoverCopy.statusLabel(for: .onTrack).contains("Safe"))
        XCTAssertEqual(ForecastDisplay.paceBandTitle("safe"), "On Track")
        XCTAssertEqual(ForecastDisplay.paceBandTitle("watch"), "Watch")
        XCTAssertEqual(ForecastDisplay.paceBandTitle("hot"), "At Risk")
        XCTAssertFalse(ForecastDisplay.paceBandTitle("safe").contains("Safe"))
    }

    func testInsightLineOnTrackAndExhaustion() {
        XCTAssertEqual(PopoverCopy.insightLine(runOutAt: nil), "On track through reset")
        let runOut = localDate(year: 2026, month: 12, day: 28, hour: 16, minute: 0)
        XCTAssertEqual(
            PopoverCopy.insightLine(runOutAt: runOut),
            "Runs out Mon, Dec 28 at 4:00 PM"
        )
        let morning = localDate(year: 2026, month: 1, day: 2, hour: 0, minute: 5)
        XCTAssertEqual(PopoverCopy.exhaustionMoment(morning), "Jan 2 at 12:05 AM")
        let line = PopoverCopy.insightLine(runOutAt: runOut)
        XCTAssertFalse(line.contains("\u{2014}"))
        XCTAssertFalse(line.contains("\u{2013}"))
    }

    func testQuotaAndCycleFractionsClamp() {
        XCTAssertEqual(PopoverCopy.remainingFraction(percentLeft: 78.2), 0.782, accuracy: 0.000_001)
        XCTAssertEqual(PopoverCopy.remainingFraction(percentLeft: 140), 1, accuracy: 0.000_001)
        XCTAssertEqual(PopoverCopy.remainingFraction(percentLeft: -4), 0, accuracy: 0.000_001)
        XCTAssertEqual(PopoverCopy.remainingFraction(percentLeft: .nan), 0, accuracy: 0.000_001)

        let start = Date(timeIntervalSince1970: 1_700_000_000)
        let reset = start.addingTimeInterval(100)
        XCTAssertEqual(
            PopoverCopy.cycleRemainingFraction(now: start.addingTimeInterval(40), start: start, reset: reset),
            0.6,
            accuracy: 0.000_001
        )
        XCTAssertEqual(
            PopoverCopy.cycleRemainingFraction(now: start.addingTimeInterval(-10), start: start, reset: reset),
            1,
            accuracy: 0.000_001
        )
        XCTAssertEqual(
            PopoverCopy.cycleRemainingFraction(now: reset.addingTimeInterval(10), start: start, reset: reset),
            0,
            accuracy: 0.000_001
        )
        XCTAssertEqual(
            PopoverCopy.cycleRemainingFraction(now: start, start: start, reset: start),
            0,
            accuracy: 0.000_001
        )
        XCTAssertEqual(PopoverCopy.usedFraction(usagePercent: 28), 0.28, accuracy: 0.000_001)
        XCTAssertEqual(PopoverCopy.usedFraction(usagePercent: 140), 1, accuracy: 0.000_001)
        XCTAssertEqual(PopoverCopy.usedFraction(usagePercent: -4), 0, accuracy: 0.000_001)
        XCTAssertEqual(PopoverCopy.usedFraction(usagePercent: .nan), 0, accuracy: 0.000_001)
    }

    func testDailyPaceText() {
        XCTAssertEqual(PopoverCopy.dailyPaceText(5.9), "5.9%/day")
    }

    func testForecastMetricFormatting() {
        let mondayNight = localDate(year: 2026, month: 12, day: 21, hour: 22, minute: 0)
        XCTAssertEqual(
            PopoverCopy.forecastHeadline(runOutAt: mondayNight, band: .likelyToRunOut, percentLeft: 77),
            "Runs out Mon 10 PM"
        )
        XCTAssertEqual(
            PopoverCopy.forecastHeadline(runOutAt: nil, band: .onTrack, percentLeft: 77),
            "On track"
        )
        XCTAssertEqual(
            PopoverCopy.forecastHeadline(runOutAt: nil, band: .likelyToRunOut, percentLeft: 0),
            "Out"
        )
        XCTAssertEqual(PopoverCopy.burnRateValue(burnPerDay: 16, burnReady: true), "16%/day")
        XCTAssertEqual(PopoverCopy.burnRateValue(burnPerDay: 4.2, burnReady: true), "4.2%/day")
        XCTAssertEqual(PopoverCopy.budgetRateLabel(perDay: 14), "14%/day budget")
        XCTAssertEqual(PopoverCopy.burnRateValue(burnPerDay: 18.4, burnReady: true), "18%/day")
        XCTAssertEqual(
            PopoverCopy.burnRateValue(burnPerDay: 18, burnReady: false),
            "Syncing"
        )
        XCTAssertEqual(
            PopoverCopy.burnRateValue(burnPerDay: 18, burnReady: true, mode: .runOut),
            "18%/day"
        )
        XCTAssertEqual(
            PopoverCopy.burnRateValue(burnPerDay: 18, burnReady: true, mode: .perHour),
            "0.8%/hr"
        )
        XCTAssertEqual(PopoverCopy.budgetRateLabel(perDay: 14, mode: .perHour), "0.6%/hr budget")
        XCTAssertEqual(PopoverCopy.budgetRateLabel(perDay: 12, mode: .perHour), "0.5%/hr budget")
        let reset = localDate(year: 2026, month: 12, day: 24, hour: 6, minute: 9)
        XCTAssertEqual(PopoverCopy.resetWeekday(reset), "Thu Dec 24")
        XCTAssertEqual(PopoverCopy.weekdayComma(reset), "Thu, Dec 24")
        let line = PopoverCopy.burnRateValue(burnPerDay: 18, burnReady: true)
        XCTAssertFalse(line.contains("\u{2014}"))
        XCTAssertFalse(line.contains("\u{2013}"))
    }

    func testCenterpieceCallout() {
        let runOut = localDate(year: 2026, month: 12, day: 23, hour: 1, minute: 37)
        let line = PopoverCopy.insightLine(runOutAt: runOut, band: .likelyToRunOut, percentLeft: 70.5)
        XCTAssertEqual(line, "Runs out Wed, Dec 23 at 1:37 AM")
        let reset = localDate(year: 2026, month: 12, day: 24, hour: 6, minute: 9)
        XCTAssertEqual(
            PopoverCopy.insightLine(runOutAt: nil, band: .onTrack, percentLeft: 70, reset: reset),
            "On track through Thu, Dec 24"
        )
        XCTAssertEqual(
            PopoverCopy.insightLine(runOutAt: nil, band: .likelyToRunOut, percentLeft: 0, reset: reset),
            "Weekly limit reached"
        )
        XCTAssertEqual(
            PopoverCopy.insightLine(runOutAt: nil, band: .onTrack, percentLeft: 0.4, reset: reset),
            "On track through Thu, Dec 24"
        )
        XCTAssertFalse(line.contains("\u{2014}"))
        XCTAssertFalse(line.contains("\u{2013}"))
    }

    func testChartHeaderCopy() {
        XCTAssertEqual(PopoverCopy.chartTitle, "WEEKLY USAGE")
        XCTAssertEqual(PopoverCopy.chartSubtitle, "Actual · Forecast")
        let line = "\(PopoverCopy.chartTitle) \(PopoverCopy.chartSubtitle)"
        XCTAssertFalse(line.contains("\u{2014}"))
        XCTAssertFalse(line.contains("\u{2013}"))
    }

    func testChartDayTicksNeverRepeatADay() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/Los_Angeles")!
        let early = calendar.date(from: DateComponents(year: 2026, month: 12, day: 17, hour: 1))!
        let late = calendar.date(from: DateComponents(year: 2026, month: 12, day: 17, hour: 22))!
        let next = calendar.date(from: DateComponents(year: 2026, month: 12, day: 18, hour: 9))!
        let ticks = PopoverCopy.chartDayTicks([next, late, early], calendar: calendar)
        XCTAssertEqual(ticks, [calendar.startOfDay(for: early), calendar.startOfDay(for: next)])
        let labels = ticks.map { calendar.component(.day, from: $0) }
        XCTAssertEqual(labels, [17, 18])
        XCTAssertEqual(Set(labels).count, ticks.count)
    }

    func testDashboardWindowCopy() {
        XCTAssertEqual(PopoverCopy.usageHeading(isWeekly: true), "Weekly")
        XCTAssertEqual(PopoverCopy.usageHeading(isWeekly: false), "Usage")
        let start = localDate(year: 2026, month: 12, day: 17, hour: 0, minute: 0)
        let reset = localDate(year: 2026, month: 12, day: 24, hour: 6, minute: 9)
        let range = PopoverCopy.windowRange(start: start, reset: reset)
        XCTAssertEqual(range, "Dec 17 - Dec 24")
        XCTAssertFalse(range.contains("\u{2014}"))
        XCTAssertFalse(range.contains("\u{2013}"))
        XCTAssertEqual(DashboardURL.preferredUsageURL.absoluteString, "https://grok.com/dashboard/usage")
    }

    func testInsightDoesNotClaimOnTrackWhenExhausted() {
        XCTAssertEqual(
            PopoverCopy.insightLine(runOutAt: nil, band: .likelyToRunOut, percentLeft: 0),
            "Weekly limit reached"
        )
        XCTAssertEqual(
            PopoverCopy.insightLine(runOutAt: nil, band: .tightPace, percentLeft: 40),
            "On track through reset"
        )
        let line = PopoverCopy.insightLine(runOutAt: nil, band: .likelyToRunOut, percentLeft: 0)
        XCTAssertFalse(line.contains("On track"))
    }

    func testPaceDeltaLabel() {
        XCTAssertNil(
            PopoverCopy.paceDeltaLabel(burnPerDay: 17, safePerDay: 13, burnReady: false, mode: .perDay)
        )
        XCTAssertEqual(
            PopoverCopy.paceDeltaLabel(burnPerDay: 13.2, safePerDay: 13, burnReady: true, mode: .perDay),
            "On pace"
        )
        XCTAssertEqual(
            PopoverCopy.paceDeltaLabel(burnPerDay: 13, safePerDay: 13.4, burnReady: true, mode: .perDay),
            "On pace"
        )
        XCTAssertEqual(
            PopoverCopy.paceDeltaLabel(burnPerDay: 17, safePerDay: 13, burnReady: true, mode: .perDay),
            "Try reducing to 13% per day"
        )
        XCTAssertEqual(
            PopoverCopy.paceDeltaLabel(burnPerDay: 10, safePerDay: 13, burnReady: true, mode: .perDay),
            "-3%/day under pace"
        )
        XCTAssertEqual(
            PopoverCopy.paceDeltaLabel(burnPerDay: 18.4, safePerDay: 4, burnReady: true, mode: .perDay),
            "Try reducing to 4.0% per day"
        )
        XCTAssertEqual(
            PopoverCopy.paceDeltaLabel(burnPerDay: 4.2, safePerDay: 1.1, burnReady: true, mode: .perDay),
            "Try reducing to 1.1% per day"
        )
        XCTAssertEqual(
            PopoverCopy.paceDeltaLabel(burnPerDay: 17, safePerDay: 13, burnReady: true, mode: .runOut),
            "Try reducing to 13% per day"
        )
        XCTAssertEqual(
            PopoverCopy.paceDeltaLabel(burnPerDay: 18, safePerDay: 12, burnReady: true, mode: .perHour),
            "Try reducing to 0.5% per hour"
        )
        XCTAssertEqual(
            PopoverCopy.paceDeltaLabel(burnPerDay: 13.2, safePerDay: 13, burnReady: true, mode: .perHour),
            "On pace"
        )
        XCTAssertEqual(
            PopoverCopy.paceDeltaLabel(burnPerDay: 48, safePerDay: 24, burnReady: true, mode: .perHour),
            "Try reducing to 1.0% per hour"
        )
        XCTAssertEqual(
            PopoverCopy.paceDeltaLabel(burnPerDay: 12, safePerDay: 36, burnReady: true, mode: .perHour),
            "-1%/hr under pace"
        )
        XCTAssertNil(
            PopoverCopy.paceDeltaLabel(burnPerDay: .nan, safePerDay: 13, burnReady: true, mode: .perDay)
        )
        XCTAssertNil(
            PopoverCopy.paceDeltaLabel(burnPerDay: 17, safePerDay: .infinity, burnReady: true, mode: .perDay)
        )
        let over = PopoverCopy.paceDeltaLabel(burnPerDay: 17, safePerDay: 13, burnReady: true, mode: .perDay) ?? ""
        let under = PopoverCopy.paceDeltaLabel(burnPerDay: 10, safePerDay: 13, burnReady: true, mode: .perDay) ?? ""
        XCTAssertFalse(over.contains("\u{2014}"))
        XCTAssertFalse(over.contains("\u{2013}"))
        XCTAssertFalse(under.contains("\u{2014}"))
        XCTAssertFalse(under.contains("\u{2013}"))
        XCTAssertTrue(under.hasPrefix("-"))
    }

    func testExpectedPaceFractionClampsInsideBar() {
        let start = Date(timeIntervalSince1970: 1_700_000_000)
        let reset = start.addingTimeInterval(100)
        XCTAssertEqual(
            PopoverCopy.expectedPaceFraction(now: start.addingTimeInterval(40), start: start, reset: reset) ?? -1,
            0.4,
            accuracy: 0.000_001
        )
        XCTAssertEqual(
            PopoverCopy.expectedPaceFraction(now: start, start: start, reset: reset) ?? -1,
            0.02,
            accuracy: 0.000_001
        )
        XCTAssertEqual(
            PopoverCopy.expectedPaceFraction(now: reset, start: start, reset: reset) ?? -1,
            0.98,
            accuracy: 0.000_001
        )
        XCTAssertEqual(
            PopoverCopy.expectedPaceFraction(now: start.addingTimeInterval(-10), start: start, reset: reset) ?? -1,
            0.02,
            accuracy: 0.000_001
        )
        XCTAssertNil(PopoverCopy.expectedPaceFraction(now: start, start: nil, reset: reset))
        XCTAssertNil(PopoverCopy.expectedPaceFraction(now: start, start: start, reset: nil))
        XCTAssertNil(PopoverCopy.expectedPaceFraction(now: start, start: start, reset: start))
        XCTAssertNil(PopoverCopy.expectedPaceFraction(now: start, start: reset, reset: start))
    }

    func testNoticeOnlyWhenStuck() {
        XCTAssertEqual(PopoverCopy.notice(isSignedIn: false, outcome: "", httpStatus: nil), .signIn)
        XCTAssertEqual(
            PopoverCopy.notice(
                isSignedIn: true,
                outcome: "No usage percent in the dashboard text",
                httpStatus: nil
            ),
            .stalled
        )
        XCTAssertEqual(
            PopoverCopy.notice(isSignedIn: true, outcome: "Parsed dashboard text", httpStatus: 500),
            .failed
        )
        XCTAssertEqual(
            PopoverCopy.notice(isSignedIn: true, outcome: "Navigation failed", httpStatus: nil),
            .failed
        )
        XCTAssertNil(PopoverCopy.notice(isSignedIn: true, outcome: "Parsed dashboard text", httpStatus: 200))
        XCTAssertNil(PopoverCopy.notice(isSignedIn: true, outcome: "No usage percent yet", httpStatus: nil))
    }

    private func duration(_ now: Date, _ seconds: TimeInterval) -> String {
        PopoverCopy.resetDuration(from: now, until: now.addingTimeInterval(seconds))
    }

    private func localDate(year: Int, month: Int, day: Int, hour: Int, minute: Int) -> Date {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        return calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute))!
    }

    private let day: TimeInterval = 86_400
    private let hour: TimeInterval = 3_600
    private let minute: TimeInterval = 60
}
