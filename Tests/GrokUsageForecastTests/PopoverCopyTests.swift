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
