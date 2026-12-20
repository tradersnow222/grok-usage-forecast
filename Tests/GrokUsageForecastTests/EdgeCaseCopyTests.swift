import XCTest
import GrokUsageForecast

final class EdgeCaseCopyTests: XCTestCase {
    func testHourlyAtRiskAgreesWithDailyOnPace() {
        let burnPerDay = 0.7 * 24
        let safePerDay = 0.4 * 24
        let daily = PopoverCopy.paceDeltaLabel(
            burnPerDay: burnPerDay,
            safePerDay: safePerDay,
            burnReady: true,
            mode: .perDay
        )
        let hourly = PopoverCopy.paceDeltaLabel(
            burnPerDay: burnPerDay,
            safePerDay: safePerDay,
            burnReady: true,
            mode: .perHour
        )
        XCTAssertEqual(daily, "Try reducing to 9.6% per day")
        XCTAssertEqual(hourly, "Try reducing to 0.4% per hour")
        XCTAssertNotEqual(hourly, "On pace")
        XCTAssertEqual(
            PopoverCopy.paceDeltaLabel(
                burnPerDay: burnPerDay,
                safePerDay: safePerDay,
                burnReady: true,
                mode: .runOut
            ),
            daily
        )
        XCTAssertTrue(daily?.contains("%") == true)
        XCTAssertTrue(hourly?.contains("%") == true)
    }

    func testLastDayAmberBannerMatchesBurnPaceBudget() throws {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let reset = now.addingTimeInterval(12 * hour)
        let cycle = CycleWindow(start: now.addingTimeInterval(-6.5 * day), reset: reset)
        let snapshots = [
            UsageSnapshot(recordedAt: now.addingTimeInterval(-10 * 60), usagePercent: 90),
            UsageSnapshot(recordedAt: now, usagePercent: 90)
        ]
        let forecast = ForecastEngine.forecast(snapshots: snapshots, cycle: cycle, now: now)
        XCTAssertEqual(forecast.band, .tightPace)
        XCTAssertEqual(forecast.percentLeft, 10, accuracy: 0.001)
        XCTAssertEqual(forecast.safeDailyPacePercent, 10, accuracy: 0.001)
        XCTAssertTrue(forecast.burnReady)

        let dailyRate = try XCTUnwrap(
            PopoverCopy.allowanceRate(
                remainingPercent: forecast.percentLeft,
                now: now,
                reset: reset,
                mode: .perDay
            )
        )
        let hourlyRate = try XCTUnwrap(
            PopoverCopy.allowanceRate(
                remainingPercent: forecast.percentLeft,
                now: now,
                reset: reset,
                mode: .perHour
            )
        )
        XCTAssertEqual(dailyRate, forecast.safeDailyPacePercent, accuracy: 0.000_001)
        XCTAssertEqual(hourlyRate, forecast.safeDailyPacePercent / 24, accuracy: 0.000_001)
        XCTAssertLessThan(dailyRate, 40)

        let dailyCallout = PopoverCopy.forecastCallout(
            runOutAt: forecast.runOutAt,
            band: forecast.band,
            percentLeft: forecast.percentLeft,
            reset: reset,
            now: now,
            mode: .perDay
        )
        let hourlyCallout = PopoverCopy.forecastCallout(
            runOutAt: forecast.runOutAt,
            band: forecast.band,
            percentLeft: forecast.percentLeft,
            reset: reset,
            now: now,
            mode: .perHour
        )
        XCTAssertEqual(dailyCallout.headline, "On track through \(PopoverCopy.weekdayComma(reset))")
        XCTAssertEqual(dailyCallout.detail, "Stay under 10%/day to last until reset")
        XCTAssertEqual(hourlyCallout.detail, "Stay under 0.4%/hr to last until reset")
        XCTAssertEqual(
            PopoverCopy.burnRateValue(
                burnPerDay: forecast.dailyBurnPercent,
                burnReady: forecast.burnReady,
                mode: .perDay
            ),
            "14%/day"
        )
        XCTAssertEqual(
            PopoverCopy.burnRateValue(
                burnPerDay: forecast.dailyBurnPercent,
                burnReady: forecast.burnReady,
                mode: .perHour
            ),
            "0.6%/hr"
        )
        XCTAssertEqual(
            PopoverCopy.paceDeltaLabel(
                burnPerDay: forecast.dailyBurnPercent,
                safePerDay: forecast.safeDailyPacePercent,
                burnReady: forecast.burnReady,
                mode: .perDay
            ),
            "Try reducing to 10% per day"
        )
        XCTAssertEqual(
            PopoverCopy.paceDeltaLabel(
                burnPerDay: forecast.dailyBurnPercent,
                safePerDay: forecast.safeDailyPacePercent,
                burnReady: forecast.burnReady,
                mode: .perHour
            ),
            "Try reducing to 0.4% per hour"
        )
        XCTAssertEqual(PopoverCopy.statusLabel(for: forecast.band), "Watch")
        XCTAssertTrue(dailyCallout.detail?.contains("%/day") == true)
        XCTAssertTrue(hourlyCallout.detail?.contains("%/hr") == true)
    }

    func testThirtyMinutesBeforeResetDoesNotExplodeDailyRate() throws {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let reset = now.addingTimeInterval(30 * 60)
        let cycle = CycleWindow(start: now.addingTimeInterval(-7 * day + 30 * 60), reset: reset)
        let forecast = ForecastEngine.forecast(
            snapshots: [
                UsageSnapshot(recordedAt: now.addingTimeInterval(-2 * hour), usagePercent: 70),
                UsageSnapshot(recordedAt: now, usagePercent: 72)
            ],
            cycle: cycle,
            now: now
        )
        XCTAssertEqual(forecast.percentLeft, 28, accuracy: 0.001)
        XCTAssertEqual(forecast.safeDailyPacePercent, 28, accuracy: 0.001)

        let dailyRate = try XCTUnwrap(
            PopoverCopy.allowanceRate(
                remainingPercent: forecast.percentLeft,
                now: now,
                reset: reset,
                mode: .perDay
            )
        )
        XCTAssertEqual(dailyRate, 28, accuracy: 0.000_001)
        XCTAssertLessThan(dailyRate, 100)

        let onTrack = PopoverCopy.forecastCallout(
            runOutAt: nil,
            band: .onTrack,
            percentLeft: forecast.percentLeft,
            reset: reset,
            now: now,
            mode: .perDay
        )
        XCTAssertEqual(onTrack.detail, "Up to 28%/day available until reset")
        XCTAssertFalse(onTrack.detail?.contains("780") == true)

        let hourly = PopoverCopy.forecastCallout(
            runOutAt: nil,
            band: .onTrack,
            percentLeft: forecast.percentLeft,
            reset: reset,
            now: now,
            mode: .perHour
        )
        XCTAssertEqual(hourly.detail, "Up to 1.2%/hr available until reset")
        XCTAssertEqual(
            PopoverCopy.budgetRateLabel(perDay: forecast.safeDailyPacePercent, mode: .perDay),
            "28%/day budget"
        )
        XCTAssertEqual(
            PopoverCopy.budgetRateLabel(perDay: forecast.safeDailyPacePercent, mode: .perHour),
            "1.2%/hr budget"
        )
    }

    func testNearlyFullFlatUsageDoesNotClaimLimitReached() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let reset = now.addingTimeInterval(2 * day)
        let cycle = CycleWindow(start: now.addingTimeInterval(-5 * day), reset: reset)
        let nearlyFull = ForecastEngine.forecast(
            snapshots: [
                UsageSnapshot(recordedAt: now.addingTimeInterval(-hour), usagePercent: 99.6),
                UsageSnapshot(recordedAt: now, usagePercent: 99.6)
            ],
            cycle: cycle,
            now: now
        )
        XCTAssertEqual(nearlyFull.usagePercent, 99.6, accuracy: 0.000_001)
        XCTAssertEqual(nearlyFull.percentLeft, 0.4, accuracy: 0.000_001)
        XCTAssertEqual(nearlyFull.band, .onTrack)
        XCTAssertEqual(PopoverCopy.statusLabel(for: nearlyFull.band), "On Track")
        XCTAssertEqual(
            PopoverCopy.insightLine(
                runOutAt: nearlyFull.runOutAt,
                band: nearlyFull.band,
                percentLeft: nearlyFull.percentLeft,
                reset: reset
            ),
            "On track through \(PopoverCopy.weekdayComma(reset))"
        )
        XCTAssertNotEqual(
            PopoverCopy.insightLine(
                runOutAt: nil,
                band: nearlyFull.band,
                percentLeft: nearlyFull.percentLeft,
                reset: reset
            ),
            "Weekly limit reached"
        )
        let callout = PopoverCopy.forecastCallout(
            runOutAt: nearlyFull.runOutAt,
            band: nearlyFull.band,
            percentLeft: nearlyFull.percentLeft,
            reset: reset,
            now: now,
            mode: .perDay
        )
        XCTAssertEqual(callout.headline, "On track through \(PopoverCopy.weekdayComma(reset))")
        XCTAssertEqual(callout.detail, "Up to 0.2%/day available until reset")
        XCTAssertEqual(ForecastDisplay.percentLeftText(nearlyFull.percentLeft), "0.4% left")
        XCTAssertEqual(ForecastDisplay.percentUsedText(nearlyFull.usagePercent), "99.6% used")
        XCTAssertEqual(
            PopoverCopy.forecastHeadline(
                runOutAt: nearlyFull.runOutAt,
                band: nearlyFull.band,
                percentLeft: nearlyFull.percentLeft
            ),
            "On track"
        )
        XCTAssertFalse(nearlyFull.menuLabel.contains("Out"))

        let exhausted = ForecastEngine.forecast(
            snapshots: [
                UsageSnapshot(recordedAt: now.addingTimeInterval(-hour), usagePercent: 100),
                UsageSnapshot(recordedAt: now, usagePercent: 100)
            ],
            cycle: cycle,
            now: now
        )
        XCTAssertEqual(exhausted.percentLeft, 0, accuracy: 0.000_001)
        XCTAssertEqual(exhausted.band, .likelyToRunOut)
        XCTAssertEqual(
            PopoverCopy.insightLine(
                runOutAt: exhausted.runOutAt,
                band: exhausted.band,
                percentLeft: exhausted.percentLeft,
                reset: reset
            ),
            "Weekly limit reached"
        )
        let reached = PopoverCopy.forecastCallout(
            runOutAt: exhausted.runOutAt,
            band: exhausted.band,
            percentLeft: exhausted.percentLeft,
            reset: reset,
            now: now,
            mode: .perDay
        )
        XCTAssertEqual(reached.headline, "Weekly limit reached")
        XCTAssertEqual(PopoverCopy.statusLabel(for: exhausted.band), "At Risk")
    }

    func testPostResetEmptyCycleHidesPriorPercent() {
        let reset = Date(timeIntervalSince1970: 1_800_000_000)
        let priorCycle = CycleWindow(start: reset.addingTimeInterval(-7 * day), reset: reset)
        let nextCycle = CycleWindow(start: reset, reset: reset.addingTimeInterval(7 * day))
        let afterReset = reset.addingTimeInterval(60)
        let priorPercent = 87.0

        XCTAssertNil(
            ForecastDisplay.visibleUsagePercent(
                forecastPercent: priorPercent,
                cycleReset: priorCycle.reset,
                now: afterReset
            )
        )
        XCTAssertNil(
            ForecastDisplay.visibleUsagePercent(
                forecastPercent: nil,
                cycleReset: nextCycle.reset,
                now: afterReset
            )
        )
        XCTAssertNil(
            ForecastDisplay.visibleUsagePercent(
                forecastPercent: nil,
                cycleReset: nil,
                now: afterReset
            )
        )
        XCTAssertEqual(
            ForecastDisplay.visibleUsagePercent(
                forecastPercent: 4,
                cycleReset: nextCycle.reset,
                now: afterReset
            ),
            4
        )

        let snapshot = WidgetForecastSnapshot.assembled(
            isSignedIn: true,
            usagePercent: ForecastDisplay.visibleUsagePercent(
                forecastPercent: nil,
                cycleReset: nextCycle.reset,
                now: afterReset
            ),
            projectedEndPercent: nil,
            band: nil,
            runOutText: nil,
            resetText: nil,
            cycleKnown: false,
            sparkline: [],
            updatedAt: afterReset,
            now: afterReset,
            reset: nextCycle.reset
        )
        XCTAssertEqual(snapshot.state, "syncing")
        XCTAssertNil(snapshot.percentUsed)
        XCTAssertNil(snapshot.percentLeft)
        XCTAssertEqual(PopoverCopy.statusLabel(for: nil), "Syncing")
        XCTAssertNotEqual(snapshot.percentUsed, priorPercent)
    }

    func testPostResetSnapshotDropsPriorPercentLeft() {
        let reset = Date(timeIntervalSince1970: 1_800_000_000)
        let priorCycle = CycleWindow(start: reset.addingTimeInterval(-7 * day), reset: reset)
        let afterReset = reset.addingTimeInterval(60)
        let prior = ForecastEngine.forecast(
            snapshots: [UsageSnapshot(recordedAt: reset.addingTimeInterval(-3_600), usagePercent: 87)],
            cycle: priorCycle,
            now: reset.addingTimeInterval(-60)
        )
        XCTAssertEqual(prior.usagePercent, 87, accuracy: 0.000_001)
        XCTAssertEqual(prior.percentLeft, 13, accuracy: 0.000_001)

        let published = WidgetForecastSnapshot.hostSnapshot(
            isSignedIn: true,
            forecast: prior,
            cycleReset: priorCycle.reset,
            sparkline: [87],
            updatedAt: afterReset,
            now: afterReset,
            burnRateMode: BurnRateDisplayMode.perDay.rawValue
        )
        XCTAssertEqual(published.state, "syncing")
        XCTAssertNil(published.percentLeft)
        XCTAssertNil(published.percentUsed)
        XCTAssertTrue(published.sparkline.isEmpty)

        let assembled = WidgetForecastSnapshot.assembled(
            isSignedIn: true,
            usagePercent: nil,
            projectedEndPercent: prior.projectedPercentAtReset,
            band: prior.band,
            runOutText: nil,
            resetText: prior.resetCountdownText,
            cycleKnown: true,
            sparkline: [87],
            updatedAt: afterReset,
            now: afterReset,
            reset: priorCycle.reset,
            percentLeft: prior.percentLeft,
            safeDailyPacePercent: prior.safeDailyPacePercent,
            dailyBurnPercent: prior.dailyBurnPercent,
            burnReady: prior.burnReady
        )
        XCTAssertEqual(assembled.state, "syncing")
        XCTAssertNil(assembled.percentLeft)
        XCTAssertNil(assembled.percentUsed)
        XCTAssertNotEqual(assembled.percentUsed, 87)
    }

    func testPercentageRatesAlwaysIncludePercentSign() {
        let lines = [
            PopoverCopy.burnRateValue(burnPerDay: 18, burnReady: true, mode: .perDay),
            PopoverCopy.burnRateValue(burnPerDay: 18, burnReady: true, mode: .perHour),
            PopoverCopy.budgetRateLabel(perDay: 18, mode: .perDay),
            PopoverCopy.budgetRateLabel(perDay: 18, mode: .perHour),
            PopoverCopy.paceDeltaLabel(burnPerDay: 22, safePerDay: 18, burnReady: true, mode: .perDay) ?? "",
            PopoverCopy.paceDeltaLabel(burnPerDay: 22, safePerDay: 18, burnReady: true, mode: .perHour) ?? "",
            PopoverCopy.forecastCallout(
                runOutAt: Date(timeIntervalSince1970: 1_800_000_000),
                band: .tightPace,
                percentLeft: 18,
                reset: Date(timeIntervalSince1970: 1_800_000_000).addingTimeInterval(day),
                now: Date(timeIntervalSince1970: 1_800_000_000),
                mode: .perDay
            ).detail ?? "",
            PopoverCopy.forecastCallout(
                runOutAt: nil,
                band: .onTrack,
                percentLeft: 18,
                reset: Date(timeIntervalSince1970: 1_800_000_000).addingTimeInterval(day),
                now: Date(timeIntervalSince1970: 1_800_000_000),
                mode: .perDay
            ).detail ?? "",
            ForecastDisplay.burningPhrase(burnPerDay: 18, mode: .perDay) ?? "",
            ForecastDisplay.burningPhrase(burnPerDay: 18, mode: .perHour) ?? ""
        ]
        for line in lines {
            XCTAssertTrue(line.contains("%"), line)
            XCTAssertFalse(line.contains("/day") && !line.contains("%/day") && !line.contains("% per day"), line)
            XCTAssertFalse(line.contains("/hr") && !line.contains("%/hr"), line)
            XCTAssertFalse(line.contains("\u{2014}"), line)
            XCTAssertFalse(line.contains("\u{2013}"), line)
        }
        XCTAssertEqual(lines[6], "Stay under 18%/day to last until reset")
        XCTAssertEqual(lines[7], "Up to 18%/day available until reset")
    }

    private let day: TimeInterval = 86_400
    private let hour: TimeInterval = 3_600
}
