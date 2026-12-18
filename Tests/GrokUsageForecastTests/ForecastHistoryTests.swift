import XCTest
import GrokUsageForecast

final class ForecastHistoryTests: XCTestCase {
    func testPercentLeftAndSafeDailyPace() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let day: TimeInterval = 86_400
        let cycle = CycleWindow(start: now.addingTimeInterval(-24 * day), reset: now.addingTimeInterval(6 * day))
        let forecast = ForecastEngine.forecast(
            snapshots: [UsageSnapshot(recordedAt: now, usagePercent: 14)],
            cycle: cycle,
            now: now
        )
        XCTAssertEqual(forecast.percentLeft, 86, accuracy: 0.001)
        XCTAssertEqual(forecast.safeDailyPacePercent, 86.0 / 6.0, accuracy: 0.001)
        XCTAssertGreaterThan(forecast.projectedPercentAtReset, 0)
        XCTAssertLessThanOrEqual(forecast.lowerBoundPercent, forecast.projectedPercentAtReset)
        XCTAssertGreaterThanOrEqual(forecast.upperBoundPercent, forecast.projectedPercentAtReset)
    }

    func testSafePaceClampsWhenUnderOneDayRemains() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let cycle = CycleWindow(
            start: now.addingTimeInterval(-10 * 86_400),
            reset: now.addingTimeInterval(12 * 3_600)
        )
        let forecast = ForecastEngine.forecast(
            snapshots: [UsageSnapshot(recordedAt: now, usagePercent: 14)],
            cycle: cycle,
            now: now
        )
        XCTAssertEqual(forecast.percentLeft, 86, accuracy: 0.001)
        XCTAssertEqual(forecast.safeDailyPacePercent, 86, accuracy: 0.001)
    }

    func testAbsentDatesDoNotInventAMonth() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0) ?? .current
        let now = calendar.date(from: DateComponents(year: 2026, month: 12, day: 18, hour: 15))!
        XCTAssertNil(CycleWindow.resolve(start: nil, reset: nil, now: now))

        let startOnly = now.addingTimeInterval(-86_400)
        XCTAssertNil(CycleWindow.resolve(start: startOnly, reset: nil, now: now))

        let beyondARollingMonth = now.addingTimeInterval(40 * 86_400)
        XCTAssertNil(CycleWindow.resolve(start: nil, reset: beyondARollingMonth, now: now))
    }

    func testRollingMonthUsesTheParsedReset() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0) ?? .current
        let now = calendar.date(from: DateComponents(year: 2026, month: 12, day: 18, hour: 15))!
        let reset = now.addingTimeInterval(12 * 86_400)
        let window = CycleWindow.resolve(start: nil, reset: reset, now: now)
        XCTAssertEqual(window, CycleWindow(start: reset.addingTimeInterval(-31 * 86_400), reset: reset))
    }

    func testWeeklyResetWithinSevenDays() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let reset = now.addingTimeInterval(3 * 86_400)
        let window = CycleWindow.resolve(start: nil, reset: reset, now: now)
        XCTAssertEqual(window, CycleWindow(start: reset.addingTimeInterval(-7 * 86_400), reset: reset))
    }

    func testBillingWindowIsUsedAsGiven() {
        let start = Date(timeIntervalSince1970: 1_800_000_000)
        let reset = start.addingTimeInterval(30 * 86_400)
        let window = CycleWindow.resolve(start: start, reset: reset, now: start.addingTimeInterval(86_400))
        XCTAssertEqual(window, CycleWindow(start: start, reset: reset))
    }

    func testEarlyCycleBurstDoesNotProjectTo441() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let day: TimeInterval = 86_400
        let cycle = CycleWindow(start: now.addingTimeInterval(-day), reset: now.addingTimeInterval(29 * day))
        let forecast = ForecastEngine.forecast(
            snapshots: [UsageSnapshot(recordedAt: now, usagePercent: 14.7)],
            cycle: cycle,
            now: now
        )
        XCTAssertEqual(forecast.usagePercent, 14.7, accuracy: 0.001)
        XCTAssertEqual(forecast.dailyBurnPercent, 14.7, accuracy: 0.01)
        XCTAssertEqual(forecast.projectedPercentAtReset, ForecastEngine.maxProjectedPercent, accuracy: 0.001)
        XCTAssertLessThan(forecast.projectedPercentAtReset, 441)
        XCTAssertEqual(forecast.band, .likelyToRunOut)
        XCTAssertEqual(forecast.confidence, .low)
        XCTAssertEqual(forecast.lowerBoundPercent, 175, accuracy: 0.02)
        XCTAssertEqual(forecast.upperBoundPercent, ForecastEngine.maxProjectedPercent, accuracy: 0.02)
    }

    func testTwoHourSampleUsesCycleToDateAndStaysCapped() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let cycle = CycleWindow(
            start: now.addingTimeInterval(-2 * 3_600),
            reset: now.addingTimeInterval(30 * 86_400 - 2 * 3_600)
        )
        let forecast = ForecastEngine.forecast(
            snapshots: [UsageSnapshot(recordedAt: now, usagePercent: 30)],
            cycle: cycle,
            now: now
        )
        XCTAssertEqual(forecast.dailyBurnPercent, 360, accuracy: 0.01)
        XCTAssertEqual(forecast.projectedPercentAtReset, ForecastEngine.maxProjectedPercent, accuracy: 0.001)
        XCTAssertEqual(forecast.band, .likelyToRunOut)
        XCTAssertEqual(forecast.confidence, .low)
        XCTAssertLessThanOrEqual(forecast.projectedPercentAtReset, ForecastEngine.maxProjectedPercent)
    }

    func testProjectionStaysWithinRange() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let day: TimeInterval = 86_400
        let cycle = CycleWindow(start: now.addingTimeInterval(-day), reset: now.addingTimeInterval(29 * day))
        let forecast = ForecastEngine.forecast(
            snapshots: [UsageSnapshot(recordedAt: now, usagePercent: 80)],
            cycle: cycle,
            now: now
        )
        XCTAssertEqual(forecast.projectedPercentAtReset, ForecastEngine.maxProjectedPercent, accuracy: 0.001)
        XCTAssertLessThanOrEqual(forecast.upperBoundPercent, ForecastEngine.maxProjectedPercent)
        XCTAssertEqual(forecast.band, .likelyToRunOut)
    }

    func testHistoryShrinksBurstTowardPastBurn() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let day: TimeInterval = 86_400
        let cycle = CycleWindow(start: now.addingTimeInterval(-day), reset: now.addingTimeInterval(29 * day))
        let snapshots = [
            UsageSnapshot(recordedAt: cycle.start, usagePercent: 0),
            UsageSnapshot(recordedAt: now, usagePercent: 14.7)
        ]
        let open = ForecastEngine.forecast(snapshots: snapshots, cycle: cycle, now: now)
        let past = CycleArchive(
            start: cycle.start.addingTimeInterval(-30 * day),
            reset: cycle.start,
            finalUsagePercent: 60,
            dailyBurnPercent: 2
        )
        let shrunk = ForecastEngine.forecast(snapshots: snapshots, cycle: cycle, now: now, history: [past])
        XCTAssertEqual(shrunk.projectedPercentAtReset, 97.253333, accuracy: 0.02)
        XCTAssertLessThan(shrunk.projectedPercentAtReset, open.projectedPercentAtReset)
        XCTAssertEqual(shrunk.confidence, .medium)
    }

    func testMultiCycleHistorySurvivesReset() throws {
        let day: TimeInterval = 86_400
        let start = Date(timeIntervalSince1970: 1_800_000_000)
        let first = CycleWindow(start: start, reset: start.addingTimeInterval(30 * day))
        let second = CycleWindow(start: first.reset, reset: first.reset.addingTimeInterval(30 * day))
        let third = CycleWindow(start: second.reset, reset: second.reset.addingTimeInterval(30 * day))
        let firstSamples = [
            UsageSnapshot(recordedAt: first.start.addingTimeInterval(10 * day), usagePercent: 20),
            UsageSnapshot(recordedAt: first.reset.addingTimeInterval(-3_600), usagePercent: 60)
        ]
        let afterFirst = SnapshotHistory.transition(
            snapshots: firstSamples,
            archives: [],
            from: first,
            to: second,
            appending: UsageSnapshot(recordedAt: second.start.addingTimeInterval(3_600), usagePercent: 4)
        )
        XCTAssertEqual(afterFirst.archives.count, 1)
        XCTAssertEqual(afterFirst.archives[0].finalUsagePercent, 60, accuracy: 0.001)
        XCTAssertEqual(afterFirst.archives[0].dailyBurnPercent, 2, accuracy: 0.001)
        XCTAssertEqual(afterFirst.snapshots.map(\.usagePercent), [4])

        let afterSecond = SnapshotHistory.transition(
            snapshots: afterFirst.snapshots + [
                UsageSnapshot(recordedAt: second.reset.addingTimeInterval(-3_600), usagePercent: 90)
            ],
            archives: afterFirst.archives,
            from: second,
            to: third,
            appending: UsageSnapshot(recordedAt: third.start, usagePercent: 1)
        )
        XCTAssertEqual(afterSecond.archives.map(\.finalUsagePercent), [60, 90])
        XCTAssertEqual(afterSecond.archives.map(\.dailyBurnPercent), [2, 3])
        XCTAssertEqual(afterSecond.snapshots.map(\.usagePercent), [1])

        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("grok-usage-forecast-\(UUID().uuidString)", isDirectory: true)
        let store = SnapshotStore(directoryURL: directory)
        try store.saveSnapshots(afterSecond.snapshots)
        try store.saveCycleArchives(afterSecond.archives)
        XCTAssertEqual(try store.loadSnapshots().map(\.usagePercent), [1])
        XCTAssertEqual(try store.loadCycleArchives(), afterSecond.archives)

        let exported = try JSONSerialization.jsonObject(with: try store.exportJSON()) as? [String: Any]
        let exportedArchives = exported?["archives"] as? [[String: Any]]
        XCTAssertEqual(exportedArchives?.count, 2)

        let again = SnapshotHistory.transition(
            snapshots: afterSecond.snapshots,
            archives: afterSecond.archives,
            from: first,
            to: third,
            appending: UsageSnapshot(recordedAt: third.start.addingTimeInterval(10), usagePercent: 2)
        )
        XCTAssertEqual(again.archives.count, 2)
    }
}
