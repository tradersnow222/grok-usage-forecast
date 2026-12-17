import XCTest
import GrokUsageForecast

final class ForecastEngineTests: XCTestCase {
    func testCycleAverageFromOneSnapshot() {
        let forecast = midpointForecast(usagePercent: 42.45)
        XCTAssertEqual(forecast.basis, .cycleAverage)
        XCTAssertEqual(forecast.usagePercent, 42.45)
        XCTAssertEqual(forecast.projectedPercentAtReset, 84.9, accuracy: 0.000_001)
        XCTAssertEqual(forecast.band, .onTrack)
        XCTAssertNil(forecast.runOutAt)
    }

    func testRollingWindowOverridesCycleAverage() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let cycle = CycleWindow(
            start: now.addingTimeInterval(-10 * 3600),
            reset: now.addingTimeInterval(10 * 3600)
        )
        let snapshots = [
            UsageSnapshot(recordedAt: now.addingTimeInterval(-3600), usagePercent: 10),
            UsageSnapshot(recordedAt: now, usagePercent: 20)
        ]
        let forecast = ForecastEngine.forecast(snapshots: snapshots, cycle: cycle, now: now)
        XCTAssertEqual(forecast.basis, .rollingWindow)
        XCTAssertEqual(forecast.projectedPercentAtReset, 120, accuracy: 0.001)
        XCTAssertEqual(forecast.band, .likelyToRunOut)
        XCTAssertNotNil(forecast.runOutAt)
    }

    func testBandCutoff84_9OnTrack() {
        let forecast = midpointForecast(usagePercent: 42.45)
        XCTAssertEqual(forecast.projectedPercentAtReset, 84.9, accuracy: 0.000_001)
        XCTAssertEqual(forecast.band, .onTrack)
    }

    func testBandCutoff85TightPace() {
        let forecast = midpointForecast(usagePercent: 42.5)
        XCTAssertEqual(forecast.projectedPercentAtReset, 85, accuracy: 0.000_001)
        XCTAssertEqual(forecast.band, .tightPace)
    }

    func testBandCutoff99_9TightPace() {
        let forecast = midpointForecast(usagePercent: 49.95)
        XCTAssertEqual(forecast.projectedPercentAtReset, 99.9, accuracy: 0.000_001)
        XCTAssertEqual(forecast.band, .tightPace)
        XCTAssertNil(forecast.runOutAt)
    }

    func testBandCutoff100LikelyToRunOut() {
        let forecast = midpointForecast(usagePercent: 50)
        XCTAssertEqual(forecast.projectedPercentAtReset, 100, accuracy: 0.000_001)
        XCTAssertEqual(forecast.band, .likelyToRunOut)
        XCTAssertNil(forecast.runOutAt)
    }

    func testMenuLabelOnTrack() {
        let now = localDate(year: 2026, month: 12, day: 16, hour: 23, minute: 20)
        let reset = localDate(year: 2026, month: 12, day: 17, hour: 6, minute: 9)
        let cycle = CycleWindow(start: now.addingTimeInterval(-86_400), reset: reset)
        let forecast = ForecastEngine.forecast(
            snapshots: [UsageSnapshot(recordedAt: now, usagePercent: 12)],
            cycle: cycle,
            now: now
        )
        XCTAssertEqual(forecast.compactLabel, "12%")
        XCTAssertEqual(forecast.menuLabel, "12% · On Track")
        XCTAssertEqual(forecast.heroTitle, "On Track")
        XCTAssertFalse(forecast.menuLabel.contains("—"))
        XCTAssertFalse(forecast.menuLabel.contains("–"))
    }

    func testMenuLabelRunOutOnTheHour() {
        let forecast = runOutForecast(hour: 21, minute: 51, second: 44)
        XCTAssertEqual(forecast.menuLabel, "84% · Out Wed 11 PM")
        XCTAssertEqual(forecast.heroTitle, "Wed 11 PM")
        XCTAssertEqual(forecast.compactLabel, "84%")
    }

    func testMenuLabelRunOutWithMinutes() {
        let forecast = runOutForecast(hour: 21, minute: 0, second: 0)
        XCTAssertEqual(forecast.menuLabel, "84% · Out Wed 10:08 PM")
        XCTAssertEqual(forecast.heroTitle, "Wed 10:08 PM")
    }

    func testProjectedFinishAndResetCountdown() {
        let now = localDate(year: 2026, month: 12, day: 16, hour: 23, minute: 20)
        let reset = localDate(year: 2026, month: 12, day: 17, hour: 6, minute: 9)
        let cycle = CycleWindow(start: now.addingTimeInterval(-3600), reset: reset)
        let forecast = ForecastEngine.forecast(
            snapshots: [UsageSnapshot(recordedAt: now, usagePercent: 12)],
            cycle: cycle,
            now: now
        )
        XCTAssertEqual(forecast.resetCountdownText, "6h 49m before reset")
        XCTAssertEqual(
            forecast.projectedFinishText,
            "Projected \(Int(forecast.projectedPercentAtReset.rounded()))% by Thu 6:09 AM"
        )
    }

    func testNonPositiveVelocityStaysOnTrack() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let cycle = CycleWindow(start: now.addingTimeInterval(-7200), reset: now.addingTimeInterval(7200))
        let snapshots = [
            UsageSnapshot(recordedAt: now.addingTimeInterval(-3600), usagePercent: 40),
            UsageSnapshot(recordedAt: now, usagePercent: 30)
        ]
        let forecast = ForecastEngine.forecast(snapshots: snapshots, cycle: cycle, now: now)
        XCTAssertEqual(forecast.basis, .rollingWindow)
        XCTAssertEqual(forecast.band, .onTrack)
        XCTAssertEqual(forecast.projectedPercentAtReset, 30, accuracy: 0.000_001)
        XCTAssertEqual(forecast.menuLabel, "30% · On Track")
        XCTAssertNil(forecast.runOutAt)
    }

    private func midpointForecast(usagePercent: Double) -> Forecast {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let cycle = CycleWindow(start: now.addingTimeInterval(-1024), reset: now.addingTimeInterval(1024))
        return ForecastEngine.forecast(
            snapshots: [UsageSnapshot(recordedAt: now, usagePercent: usagePercent)],
            cycle: cycle,
            now: now
        )
    }

    private func runOutForecast(hour: Int, minute: Int, second: Int) -> Forecast {
        let now = localDate(year: 2026, month: 12, day: 16, hour: hour, minute: minute, second: second)
        let cycle = CycleWindow(start: now.addingTimeInterval(-8192), reset: now.addingTimeInterval(20_000))
        let snapshots = [
            UsageSnapshot(recordedAt: now.addingTimeInterval(-4096), usagePercent: 68),
            UsageSnapshot(recordedAt: now, usagePercent: 84)
        ]
        return ForecastEngine.forecast(snapshots: snapshots, cycle: cycle, now: now)
    }

    private func localDate(year: Int, month: Int, day: Int, hour: Int, minute: Int, second: Int = 0) -> Date {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        let parts = DateComponents(
            year: year,
            month: month,
            day: day,
            hour: hour,
            minute: minute,
            second: second
        )
        return calendar.date(from: parts)!
    }
}
