import XCTest
import GrokUsageForecast

final class LiveBurnPaceTests: XCTestCase {
    func testTrimDropsSamplesBeforeCycleStart() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let cycle = CycleWindow(start: now.addingTimeInterval(-2 * day), reset: now.addingTimeInterval(5 * day))
        let snapshots = [
            UsageSnapshot(recordedAt: cycle.start.addingTimeInterval(-3_600), usagePercent: 65),
            UsageSnapshot(recordedAt: cycle.start.addingTimeInterval(60), usagePercent: 3.7),
            UsageSnapshot(recordedAt: now, usagePercent: 3.7)
        ]
        let trimmed = CurrentCycleSamples.trimmed(snapshots, cycle: cycle, now: now)
        XCTAssertEqual(trimmed.map(\.usagePercent), [3.7, 3.7])
        XCTAssertTrue(trimmed.allSatisfy { $0.recordedAt >= cycle.start })
    }

    func testTrimDropsSamplesBeforeResetCliff() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let cycle = CycleWindow(start: now.addingTimeInterval(-4 * day), reset: now.addingTimeInterval(3 * day))
        let snapshots = [
            UsageSnapshot(recordedAt: now.addingTimeInterval(-2 * day), usagePercent: 62),
            UsageSnapshot(recordedAt: now.addingTimeInterval(-2 * day + 60), usagePercent: 65),
            UsageSnapshot(recordedAt: now.addingTimeInterval(-3_600), usagePercent: 3.7),
            UsageSnapshot(recordedAt: now, usagePercent: 3.7)
        ]
        let trimmed = CurrentCycleSamples.trimmed(snapshots, cycle: cycle, now: now)
        XCTAssertEqual(trimmed.map(\.usagePercent), [3.7, 3.7])
        XCTAssertEqual(
            CurrentCycleSamples.droppingResetCliff(snapshots).map(\.usagePercent),
            [3.7, 3.7]
        )
    }

    func testSmallInCycleDipIsNotAResetCliff() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let snapshots = [
            UsageSnapshot(recordedAt: now.addingTimeInterval(-3_600), usagePercent: 40),
            UsageSnapshot(recordedAt: now, usagePercent: 30)
        ]
        XCTAssertEqual(CurrentCycleSamples.droppingResetCliff(snapshots).map(\.usagePercent), [40, 30])
    }

    func testCliffDoesNotPoisonBurnPace() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let elapsed = 3.4 * day
        let cycle = CycleWindow(
            start: now.addingTimeInterval(-elapsed),
            reset: now.addingTimeInterval(3 * day + 14 * 3_600)
        )
        let snapshots = [
            UsageSnapshot(recordedAt: now.addingTimeInterval(-2 * day), usagePercent: 65),
            UsageSnapshot(recordedAt: now.addingTimeInterval(-60), usagePercent: 3.7),
            UsageSnapshot(recordedAt: now, usagePercent: 3.7)
        ]
        let forecast = ForecastEngine.forecast(snapshots: snapshots, cycle: cycle, now: now)
        XCTAssertEqual(forecast.usagePercent, 3.7, accuracy: 0.001)
        XCTAssertTrue(forecast.burnReady)
        XCTAssertGreaterThan(forecast.dailyBurnPercent, 0)
        XCTAssertEqual(forecast.dailyBurnPercent, 3.7 / 3.4, accuracy: 0.05)
        XCTAssertNotEqual(
            PopoverCopy.burnRateValue(
                burnPerDay: forecast.dailyBurnPercent,
                burnReady: forecast.burnReady
            ),
            "Syncing"
        )
    }

    func testWarmupAfterLaunchUsesCycleToDateBurn() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let cycle = CycleWindow(
            start: now.addingTimeInterval(-20 * 60),
            reset: now.addingTimeInterval(7 * day)
        )
        let forecast = ForecastEngine.forecast(
            snapshots: [UsageSnapshot(recordedAt: now, usagePercent: 3.7)],
            cycle: cycle,
            now: now
        )
        XCTAssertTrue(forecast.burnReady)
        XCTAssertEqual(forecast.dailyBurnPercent, 3.7 / (20.0 / 60.0 / 24.0), accuracy: 0.01)
        XCTAssertNotEqual(
            PopoverCopy.burnRateValue(
                burnPerDay: forecast.dailyBurnPercent,
                burnReady: forecast.burnReady
            ),
            "Syncing"
        )
    }

    func testWarmupAfterResetUsesCycleToDateBurn() {
        let reset = Date(timeIntervalSince1970: 1_800_000_000)
        let cycle = CycleWindow(start: reset, reset: reset.addingTimeInterval(7 * day))
        let now = reset.addingTimeInterval(15 * 60)
        let snapshots = [
            UsageSnapshot(recordedAt: reset.addingTimeInterval(-3_600), usagePercent: 65),
            UsageSnapshot(recordedAt: now, usagePercent: 3.7)
        ]
        let forecast = ForecastEngine.forecast(snapshots: snapshots, cycle: cycle, now: now)
        XCTAssertEqual(forecast.usagePercent, 3.7, accuracy: 0.001)
        XCTAssertTrue(forecast.burnReady)
        XCTAssertEqual(forecast.dailyBurnPercent, 3.7 / (15.0 / 60.0 / 24.0), accuracy: 0.01)
        XCTAssertEqual(
            PopoverCopy.burnRateValue(
                burnPerDay: forecast.dailyBurnPercent,
                burnReady: forecast.burnReady,
                mode: .perDay
            ).hasSuffix("%/day"),
            true
        )
    }

    func testTinyElapsedDoesNotExplodeCycleToDateBurn() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let cycle = CycleWindow(start: now.addingTimeInterval(-5), reset: now.addingTimeInterval(7 * day))
        let forecast = ForecastEngine.forecast(
            snapshots: [UsageSnapshot(recordedAt: now, usagePercent: 3.7)],
            cycle: cycle,
            now: now
        )
        XCTAssertTrue(forecast.burnReady)
        XCTAssertEqual(forecast.dailyBurnPercent, 3.7 / (60.0 / 86_400), accuracy: 0.01)
        XCTAssertTrue(forecast.dailyBurnPercent.isFinite)
        XCTAssertLessThan(forecast.dailyBurnPercent, 3.7 / (5.0 / 86_400))
    }

    func testFlatZeroUsageShowsZeroRateInsteadOfSyncing() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let cycle = CycleWindow(start: now.addingTimeInterval(-2 * day), reset: now.addingTimeInterval(5 * day))
        let forecast = ForecastEngine.forecast(
            snapshots: [
                UsageSnapshot(recordedAt: now.addingTimeInterval(-3_600), usagePercent: 0),
                UsageSnapshot(recordedAt: now, usagePercent: 0)
            ],
            cycle: cycle,
            now: now
        )
        XCTAssertEqual(forecast.usagePercent, 0, accuracy: 0.001)
        XCTAssertEqual(forecast.dailyBurnPercent, 0, accuracy: 0.001)
        XCTAssertTrue(forecast.burnReady)
        XCTAssertEqual(
            PopoverCopy.burnRateValue(
                burnPerDay: forecast.dailyBurnPercent,
                burnReady: forecast.burnReady,
                mode: .perDay
            ),
            "0%/day"
        )
        XCTAssertEqual(
            PopoverCopy.burnRateValue(
                burnPerDay: forecast.dailyBurnPercent,
                burnReady: forecast.burnReady,
                mode: .perHour
            ),
            "0%/hr"
        )
        XCTAssertEqual(
            PopoverCopy.burnRateValue(burnPerDay: 18, burnReady: false),
            "Syncing"
        )
    }

    func testNoSamplesStayUnready() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let cycle = CycleWindow(start: now.addingTimeInterval(-day), reset: now.addingTimeInterval(6 * day))
        let forecast = ForecastEngine.forecast(snapshots: [], cycle: cycle, now: now)
        XCTAssertFalse(forecast.burnReady)
        XCTAssertEqual(
            PopoverCopy.burnRateValue(
                burnPerDay: forecast.dailyBurnPercent,
                burnReady: forecast.burnReady
            ),
            "Syncing"
        )
    }

    func testMatureSamplesUseRecentWindowBurn() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let cycle = CycleWindow(start: now.addingTimeInterval(-2 * day), reset: now.addingTimeInterval(5 * day))
        let forecast = ForecastEngine.forecast(
            snapshots: [
                UsageSnapshot(recordedAt: now.addingTimeInterval(-2 * 3_600), usagePercent: 10),
                UsageSnapshot(recordedAt: now, usagePercent: 14)
            ],
            cycle: cycle,
            now: now
        )
        XCTAssertTrue(forecast.burnReady)
        XCTAssertEqual(forecast.dailyBurnPercent, 48, accuracy: 0.01)
        XCTAssertEqual(
            PopoverCopy.burnRateValue(
                burnPerDay: forecast.dailyBurnPercent,
                burnReady: forecast.burnReady
            ),
            "48%/day"
        )
    }

    private let day: TimeInterval = 86_400
}
