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
        XCTAssertEqual(PopoverCopy.statusLabel(for: .onTrack), "Safe")
        XCTAssertEqual(PopoverCopy.statusLabel(for: .tightPace), "Watch")
        XCTAssertEqual(PopoverCopy.statusLabel(for: .likelyToRunOut), "At Risk")
        XCTAssertEqual(PopoverCopy.statusLabel(for: nil), "Syncing")
    }

    func testInsightLineOnTrackAndExhaustion() {
        XCTAssertEqual(PopoverCopy.insightLine(runOutAt: nil), "On track through reset")
        let runOut = localDate(year: 2026, month: 12, day: 28, hour: 16, minute: 0)
        XCTAssertEqual(
            PopoverCopy.insightLine(runOutAt: runOut),
            "At current pace, runs out Dec 28 at 4:00 PM"
        )
        let morning = localDate(year: 2026, month: 1, day: 2, hour: 0, minute: 5)
        XCTAssertEqual(PopoverCopy.exhaustionMoment(morning), "Jan 2 at 12:05 AM")
        let line = PopoverCopy.insightLine(runOutAt: runOut)
        XCTAssertFalse(line.contains("—"))
        XCTAssertFalse(line.contains("–"))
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
    }

    func testDailyPaceText() {
        XCTAssertEqual(PopoverCopy.dailyPaceText(5.9), "5.9%/day")
    }

    func testMenuBarLabels() {
        let friday = localDate(year: 2026, month: 12, day: 18, hour: 9, minute: 0)
        let monday = localDate(year: 2026, month: 12, day: 21, hour: 22, minute: 0)
        XCTAssertEqual(
            MenuBarCopy.menuLabel(percentLeft: 76.7, band: .likelyToRunOut, runOutAt: monday, now: friday),
            "77% left · Runs out Mon"
        )
        XCTAssertEqual(
            MenuBarCopy.menuLabel(percentLeft: 76.6, band: .onTrack, runOutAt: nil, now: friday),
            "77% left · Safe"
        )
        XCTAssertEqual(
            MenuBarCopy.menuLabel(percentLeft: 76.6, band: .tightPace, runOutAt: nil, now: friday),
            "77% left · Watch"
        )
        XCTAssertEqual(
            MenuBarCopy.menuLabel(percentLeft: 0.2, band: .likelyToRunOut, runOutAt: nil, now: friday),
            "0% left · Out"
        )
        XCTAssertEqual(ForecastDisplay.compactMenuLabel(76.7), "77%")
        let soon = friday.addingTimeInterval(3 * 3_600)
        XCTAssertEqual(ForecastDisplay.runOutPhrase(soon, now: friday), "Runs out today")
        let tomorrow = friday.addingTimeInterval(20 * 3_600)
        XCTAssertEqual(ForecastDisplay.runOutPhrase(tomorrow, now: friday), "Runs out tomorrow")
        let label = MenuBarCopy.menuLabel(percentLeft: 77, band: .onTrack, runOutAt: nil, now: friday)
        XCTAssertFalse(label.contains("—"))
        XCTAssertFalse(label.contains("–"))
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
        XCTAssertEqual(
            PopoverCopy.burnBudgetLine(burnPerDay: 18.4, budgetPerDay: 13.2, burnReady: true),
            "Burn ~18%/d · Budget 13%/d"
        )
        XCTAssertEqual(
            PopoverCopy.burnBudgetLine(burnPerDay: 18, budgetPerDay: 13.3, burnReady: false),
            "Budget 13%/d"
        )
        let reset = localDate(year: 2026, month: 12, day: 24, hour: 6, minute: 9)
        XCTAssertEqual(PopoverCopy.resetWeekday(reset), "Thu Dec 24")
        let line = PopoverCopy.burnBudgetLine(burnPerDay: 18, budgetPerDay: 13, burnReady: true)
        XCTAssertFalse(line.contains("—"))
        XCTAssertFalse(line.contains("–"))
    }

    func testDashboardWindowCopy() {
        XCTAssertEqual(PopoverCopy.usageHeading(isWeekly: true), "Weekly")
        XCTAssertEqual(PopoverCopy.usageHeading(isWeekly: false), "Usage")
        let start = localDate(year: 2026, month: 12, day: 17, hour: 0, minute: 0)
        let reset = localDate(year: 2026, month: 12, day: 24, hour: 6, minute: 9)
        let range = PopoverCopy.windowRange(start: start, reset: reset)
        XCTAssertEqual(range, "Dec 17 - Dec 24")
        XCTAssertFalse(range.contains("—"))
        XCTAssertFalse(range.contains("–"))
        XCTAssertEqual(DashboardURL.preferredUsageURL.absoluteString, "https://grok.com/dashboard/usage")
    }

    func testInsightDoesNotClaimOnTrackWhenExhausted() {
        XCTAssertEqual(
            PopoverCopy.insightLine(runOutAt: nil, band: .likelyToRunOut, percentLeft: 0),
            "Usage is at the limit"
        )
        XCTAssertEqual(
            PopoverCopy.insightLine(runOutAt: nil, band: .tightPace, percentLeft: 40),
            "Tight pace through reset"
        )
        let line = PopoverCopy.insightLine(runOutAt: nil, band: .likelyToRunOut, percentLeft: 0)
        XCTAssertFalse(line.contains("On track"))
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
