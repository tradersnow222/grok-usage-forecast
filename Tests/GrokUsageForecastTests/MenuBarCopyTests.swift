import XCTest
import GrokUsageForecast

final class MenuBarCopyTests: XCTestCase {
    func testDayHourAndRunOutModes() {
        let friday = localDate(year: 2026, month: 12, day: 18, hour: 9, minute: 0)
        let monday = localDate(year: 2026, month: 12, day: 21, hour: 22, minute: 0)
        XCTAssertEqual(
            label(usage: 28, burn: 18, ready: true, mode: .perDay, band: .likelyToRunOut, runOut: monday, now: friday),
            "28% used · Burning 18%/day"
        )
        XCTAssertEqual(
            label(usage: 28, burn: 4.2, ready: true, mode: .perDay, band: .onTrack, runOut: nil, now: friday),
            "28% used · Burning 4.2%/day"
        )
        XCTAssertEqual(
            label(usage: 28, burn: 18, ready: true, mode: .perHour, band: .likelyToRunOut, runOut: monday, now: friday),
            "28% used · Burning 0.8%/hr"
        )
        XCTAssertEqual(
            label(usage: 28, burn: 240, ready: true, mode: .perHour, band: .onTrack, runOut: nil, now: friday),
            "28% used · Burning 10%/hr"
        )
        XCTAssertEqual(
            label(usage: 28, burn: 18, ready: true, mode: .runOut, band: .likelyToRunOut, runOut: monday, now: friday),
            "28% used · Runs out Mon"
        )
        XCTAssertEqual(
            label(usage: 28, burn: 18, ready: true, mode: .runOut, band: .onTrack, runOut: nil, now: friday),
            "28% used · On track"
        )
        XCTAssertEqual(
            label(usage: 28, burn: 0, ready: false, mode: .perDay, band: .onTrack, runOut: nil, now: friday),
            "28% used · On track"
        )
        XCTAssertEqual(
            label(usage: 28, burn: 0, ready: false, mode: .perDay, band: .tightPace, runOut: nil, now: friday),
            "28% used · Watch"
        )
        XCTAssertEqual(
            label(usage: 100, burn: 0, ready: false, mode: .perDay, band: .likelyToRunOut, runOut: nil, now: friday),
            "100% used · Out"
        )
        XCTAssertEqual(
            label(usage: 99.6, burn: 0, ready: false, mode: .perDay, band: .onTrack, runOut: nil, now: friday),
            "100% used · On track"
        )
        XCTAssertEqual(ForecastDisplay.compactMenuLabel(28), "28%")
        XCTAssertEqual(ForecastDisplay.percentUsedText(28), "28% used")
        XCTAssertEqual(ForecastDisplay.percentUsedText(28.24), "28.2% used")
        XCTAssertEqual(ForecastDisplay.wholeUsedText(28.2), "28% used")
        XCTAssertEqual(ForecastDisplay.runOutPhrase(friday.addingTimeInterval(3 * 3_600), now: friday), "Runs out today")
        XCTAssertEqual(ForecastDisplay.runOutPhrase(friday.addingTimeInterval(20 * 3_600), now: friday), "Runs out tomorrow")
        let plain = label(usage: 28, burn: 0, ready: false, mode: .perDay, band: .onTrack, runOut: nil, now: friday)
        XCTAssertFalse(plain.contains("\u{2014}"))
        XCTAssertFalse(plain.contains("\u{2013}"))
        XCTAssertFalse(plain.contains("Safe"))
        XCTAssertEqual(BurnRateDisplayMode.allCases.map(\.segmentTitle), ["/day", "/hr", "Run-out"])
    }

    func testPopoverBurnAgreesWithMenuUnit() {
        XCTAssertEqual(
            PopoverCopy.burnRateValue(burnPerDay: 18, burnReady: true, mode: .perDay),
            "18%/day"
        )
        XCTAssertEqual(PopoverCopy.budgetRateLabel(perDay: 13, mode: .perDay), "13%/day budget")
        XCTAssertEqual(
            PopoverCopy.burnRateValue(burnPerDay: 18, burnReady: true, mode: .runOut),
            "18%/day"
        )
        XCTAssertEqual(
            PopoverCopy.burnRateValue(burnPerDay: 18, burnReady: true, mode: .perHour),
            "0.8%/hr"
        )
        XCTAssertEqual(PopoverCopy.budgetRateLabel(perDay: 12, mode: .perHour), "0.5%/hr budget")
        XCTAssertEqual(ForecastDisplay.paceBandTitle("safe"), "On Track")
        XCTAssertEqual(ForecastDisplay.paceBandTitle("watch"), "Watch")
        XCTAssertEqual(ForecastDisplay.paceBandTitle("hot"), "At Risk")
    }

    private func label(
        usage: Double,
        burn: Double,
        ready: Bool,
        mode: BurnRateDisplayMode,
        band: PaceBand,
        runOut: Date?,
        now: Date
    ) -> String {
        MenuBarCopy.menuLabel(
            usagePercent: usage,
            band: band,
            runOutAt: runOut,
            now: now,
            burnPerDay: burn,
            burnReady: ready,
            mode: mode
        )
    }

    private func localDate(year: Int, month: Int, day: Int, hour: Int, minute: Int) -> Date {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        return calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute))!
    }
}
