import XCTest
import GrokUsageForecast

final class ForecastEngineTests: XCTestCase {
    func testCycleAverageFromOneSnapshot() {
        let forecast = midpointForecast(usagePercent: 42.45)
        XCTAssertEqual(forecast.basis, .cycleAverage)
        XCTAssertEqual(forecast.usagePercent, 42.45)
        XCTAssertEqual(forecast.percentLeft, 57.55, accuracy: 0.000_001)
        XCTAssertEqual(forecast.safeDailyPacePercent, 5.755, accuracy: 0.000_001)
        XCTAssertEqual(forecast.projectedPercentAtReset, 88.008824, accuracy: 0.001)
        XCTAssertEqual(forecast.band, .tightPace)
        XCTAssertNil(forecast.runOutAt)
    }

    func testRollingWindowSetsBasisWithoutRawExtrapolation() {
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
        XCTAssertEqual(forecast.projectedPercentAtReset, 69.274, accuracy: 0.01)
        XCTAssertEqual(forecast.band, .onTrack)
        XCTAssertNil(forecast.runOutAt)
        XCTAssertLessThanOrEqual(forecast.projectedPercentAtReset, ForecastEngine.maxProjectedPercent)
    }

    func testBandUnder85StaysOnTrack() {
        let forecast = midpointForecast(usagePercent: 40)
        XCTAssertEqual(forecast.projectedPercentAtReset, 84.117647, accuracy: 0.001)
        XCTAssertEqual(forecast.band, .onTrack)
        XCTAssertNil(forecast.runOutAt)
    }

    func testBandAt85IsTightPace() {
        let forecast = midpointForecast(usagePercent: 1_095.0 / 27.0)
        XCTAssertEqual(forecast.projectedPercentAtReset, 85, accuracy: 0.001)
        XCTAssertEqual(forecast.band, .tightPace)
    }

    func testBandUnder100StaysTightPace() {
        let usage = (99.9 * 17 - 350) / 27
        let forecast = midpointForecast(usagePercent: usage)
        XCTAssertEqual(forecast.projectedPercentAtReset, 99.9, accuracy: 0.001)
        XCTAssertEqual(forecast.band, .tightPace)
        XCTAssertNil(forecast.runOutAt)
    }

    func testBandAt100IsLikelyToRunOut() {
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
        XCTAssertEqual(forecast.compactLabel, "88%")
        XCTAssertEqual(forecast.menuLabel, "88% left · Safe")
        XCTAssertEqual(forecast.heroTitle, "On Track")
        XCTAssertFalse(forecast.menuLabel.contains("—"))
        XCTAssertFalse(forecast.menuLabel.contains("–"))
    }

    func testMenuLabelRunOutOnTheHour() {
        let forecast = runOutForecast(hour: 21, minute: 51, second: 44)
        XCTAssertNotNil(forecast.runOutAt)
        XCTAssertEqual(forecast.compactLabel, "16%")
        XCTAssertEqual(forecast.menuLabel, "16% left · Runs out today")
        XCTAssertFalse(forecast.heroTitle.isEmpty)
        XCTAssertFalse(forecast.menuLabel.contains("—"))
        XCTAssertFalse(forecast.menuLabel.contains("–"))
    }

    func testMenuLabelRunOutWithMinutes() {
        let forecast = runOutForecast(hour: 21, minute: 0, second: 0)
        XCTAssertNotNil(forecast.runOutAt)
        XCTAssertEqual(forecast.compactLabel, "16%")
        XCTAssertEqual(forecast.menuLabel, "16% left · Runs out today")
        XCTAssertFalse(forecast.menuLabel.contains("—"))
        XCTAssertFalse(forecast.menuLabel.contains("–"))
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
        XCTAssertEqual(forecast.resetCountdownText, "6h 49m")
        XCTAssertFalse(forecast.resetCountdownText.contains("before reset"))
        XCTAssertEqual(
            forecast.projectedFinishText,
            "Projected \(Int(forecast.projectedPercentAtReset.rounded()))% by Thu 6:09 AM"
        )
    }

    func testPlateauAtFullUsageStaysCritical() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let cycle = CycleWindow(start: now.addingTimeInterval(-86_400), reset: now.addingTimeInterval(6 * 86_400))
        let snapshots = [
            UsageSnapshot(recordedAt: now.addingTimeInterval(-3600), usagePercent: 100),
            UsageSnapshot(recordedAt: now, usagePercent: 100)
        ]
        let forecast = ForecastEngine.forecast(snapshots: snapshots, cycle: cycle, now: now)
        XCTAssertEqual(forecast.percentLeft, 0, accuracy: 0.001)
        XCTAssertEqual(forecast.basis, .rollingWindow)
        XCTAssertEqual(forecast.band, .likelyToRunOut)
        XCTAssertEqual(forecast.projectedPercentAtReset, 100, accuracy: 0.001)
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
        XCTAssertEqual(forecast.menuLabel, "70% left · Safe")
        XCTAssertEqual(forecast.compactLabel, "70%")
        XCTAssertNil(forecast.runOutAt)
    }

    func testFastWeeklyBurnIsAtRiskBeforeReset() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let day: TimeInterval = 86_400
        let cycle = CycleWindow(
            start: now.addingTimeInterval(-1.25 * day),
            reset: now.addingTimeInterval(5.75 * day)
        )
        let snapshots = [
            UsageSnapshot(recordedAt: now.addingTimeInterval(-1.25 * day), usagePercent: 0),
            UsageSnapshot(recordedAt: now, usagePercent: 23.3)
        ]
        let forecast = ForecastEngine.forecast(snapshots: snapshots, cycle: cycle, now: now)
        XCTAssertEqual(forecast.band, .likelyToRunOut)
        XCTAssertNotNil(forecast.runOutAt)
        XCTAssertEqual(PopoverCopy.statusLabel(for: forecast.band), "At Risk")
        XCTAssertLessThan(forecast.runOutAt ?? .distantFuture, cycle.reset)
    }

    func testPlateauMenuDoesNotSayOnTrack() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let cycle = CycleWindow(start: now.addingTimeInterval(-86_400), reset: now.addingTimeInterval(6 * 86_400))
        let snapshots = [
            UsageSnapshot(recordedAt: now.addingTimeInterval(-3600), usagePercent: 100),
            UsageSnapshot(recordedAt: now, usagePercent: 100)
        ]
        let forecast = ForecastEngine.forecast(snapshots: snapshots, cycle: cycle, now: now)
        XCTAssertEqual(forecast.menuLabel, "0% left · Out")
        XCTAssertEqual(forecast.compactLabel, "0%")
        XCTAssertEqual(
            PopoverCopy.insightLine(runOutAt: nil, band: forecast.band, percentLeft: forecast.percentLeft),
            "Usage is at the limit"
        )
        XCTAssertFalse(forecast.menuLabel.contains("On track"))
    }

    private func midpointForecast(usagePercent: Double) -> Forecast {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let day: TimeInterval = 86_400
        let cycle = CycleWindow(start: now.addingTimeInterval(-10 * day), reset: now.addingTimeInterval(10 * day))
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
