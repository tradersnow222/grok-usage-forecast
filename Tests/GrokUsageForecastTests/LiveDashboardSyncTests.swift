import XCTest
import GrokUsageForecast

final class LiveDashboardSyncTests: XCTestCase {
    /// Live grok.com `/v2/usage-status` shape from the v1.3.0 diagnostic.
    private let usageStatusJSON = """
    {
      "availability": "available",
      "monthlyUsage": {
        "usedCents": 120,
        "limitCents": 5000,
        "resetsAt": "2027-01-01T00:00:00Z"
      },
      "weeklyIncludedStatus": { "status": "metered" },
      "weeklyIncludedUsage": {
        "budgetCents": 2000,
        "usedCents": 560,
        "periodStart": "2026-12-17T14:09:00Z",
        "resetsAt": "2026-12-24T14:09:00Z"
      },
      "weeklyIncludedUsageByProduct": [
        { "product": "grok-bot", "cents": 400 },
        { "product": "cursor", "cents": 160 }
      ]
    }
    """

    /// Live `/get-sand-usage-status` keys named in the diagnostic, plus the weekly reset fields.
    private let sandUsageJSON = """
    {
      "additionalUsageLimit": 0,
      "billingBrand": "xai",
      "currentPeriodStart": "2026-12-17T14:09:00.000Z",
      "cursorPlanName": "Pro",
      "grokBotModes": [],
      "grokPlanLabel": "Grok Bot Plan",
      "nextResetTimestampUtc": "2026-12-24T14:09:00.000Z",
      "usagePercent": 28
    }
    """

    func testUsageStatusWeeklyPoolParsesPercentAndReset() throws {
        let now = try XCTUnwrap(ISO8601DateFormatter().date(from: "2026-12-20T22:00:00Z"))
        let parsed = try XCTUnwrap(UsageParser.parseJSON(Data(usageStatusJSON.utf8), now: now))
        XCTAssertEqual(parsed.usagePercent, 28, accuracy: 0.001)
        XCTAssertEqual(parsed.resetRank, .weekly)
        XCTAssertEqual(parsed.cycleStart, ISO8601DateFormatter().date(from: "2026-12-17T14:09:00Z"))
        XCTAssertEqual(parsed.cycleReset, ISO8601DateFormatter().date(from: "2026-12-24T14:09:00Z"))
        XCTAssertNotEqual(parsed.cycleReset, ISO8601DateFormatter().date(from: "2027-01-01T00:00:00Z"))
        try assertPopoverAndWidgetRecover(parsed: parsed, now: now, expectedPercent: 28)
    }

    func testSandUsageStatusParsesPercentAndWeeklyReset() throws {
        let now = try XCTUnwrap(ISO8601DateFormatter().date(from: "2026-12-20T22:00:00Z"))
        let parsed = try XCTUnwrap(UsageParser.parseJSON(Data(sandUsageJSON.utf8), now: now))
        XCTAssertEqual(parsed.usagePercent, 28, accuracy: 0.001)
        XCTAssertEqual(parsed.resetRank, .weekly)
        XCTAssertEqual(
            parsed.cycleStart,
            ISO8601DateFormatter().date(from: "2026-12-17T14:09:00Z")
        )
        XCTAssertEqual(
            parsed.cycleReset,
            ISO8601DateFormatter().date(from: "2026-12-24T14:09:00Z")
        )
        try assertPopoverAndWidgetRecover(parsed: parsed, now: now, expectedPercent: 28)
    }

    func testMergedLivePayloadsRecoverPopoverAndWidget() throws {
        let now = try XCTUnwrap(ISO8601DateFormatter().date(from: "2026-12-20T22:00:00Z"))
        let sand = try XCTUnwrap(UsageParser.parseJSON(Data(sandUsageJSON.utf8), now: now))
        let weekly = try XCTUnwrap(UsageParser.parseJSON(Data(usageStatusJSON.utf8), now: now))
        let merged = sand.merging(latest: weekly)
        XCTAssertEqual(merged.usagePercent, 28, accuracy: 0.001)
        XCTAssertNotNil(merged.cycleReset)
        try assertPopoverAndWidgetRecover(parsed: merged, now: now, expectedPercent: 28)
    }

    func testOmittedUsedCentsMeansZeroPercent() throws {
        let now = try XCTUnwrap(ISO8601DateFormatter().date(from: "2026-12-20T22:00:00Z"))
        let json = """
        {
          "weeklyIncludedUsage": {
            "budgetCents": 2000,
            "periodStart": "2026-12-17T14:09:00Z",
            "resetsAt": "2026-12-24T14:09:00Z"
          }
        }
        """
        let parsed = try XCTUnwrap(UsageParser.parseJSON(Data(json.utf8), now: now))
        XCTAssertEqual(parsed.usagePercent, 0, accuracy: 0.001)
        try assertPopoverAndWidgetRecover(parsed: parsed, now: now, expectedPercent: 0)
    }

    func testPastResetDoesNotResolveALiveWindow() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let start = now.addingTimeInterval(-8 * 86_400)
        let reset = now.addingTimeInterval(-60)
        XCTAssertNil(CycleWindow.resolve(start: start, reset: reset, now: now))
        XCTAssertNil(
            ForecastDisplay.visibleUsagePercent(
                forecastPercent: 87,
                cycleReset: reset,
                now: now
            )
        )
        let snapshot = WidgetForecastSnapshot.hostSnapshot(
            isSignedIn: true,
            forecast: nil,
            cycleReset: reset,
            sparkline: [87],
            updatedAt: now,
            now: now,
            burnRateMode: BurnRateDisplayMode.perDay.rawValue
        )
        XCTAssertEqual(snapshot.state, WidgetForecastSnapshot.stateSyncing)
        XCTAssertNil(snapshot.percentUsed)
    }

    func testFutureResetReplacesPastResetOfTheSameRank() throws {
        let now = try XCTUnwrap(ISO8601DateFormatter().date(from: "2026-12-20T22:00:00Z"))
        let json = """
        {
          "usagePercent": 28,
          "weeklyResetAt": "2026-12-10T14:09:00Z",
          "quota": { "usageResetAt": "2026-12-24T14:09:00Z" }
        }
        """
        let parsed = try XCTUnwrap(UsageParser.parseJSON(Data(json.utf8), now: now))
        XCTAssertEqual(parsed.cycleReset, ISO8601DateFormatter().date(from: "2026-12-24T14:09:00Z"))
        try assertPopoverAndWidgetRecover(parsed: parsed, now: now, expectedPercent: 28)
    }

    func testPostResetEmptyCycleStillHidesPriorPercent() throws {
        let reset = try XCTUnwrap(ISO8601DateFormatter().date(from: "2026-12-24T14:09:00Z"))
        let afterReset = reset.addingTimeInterval(60)
        XCTAssertNil(
            ForecastDisplay.visibleUsagePercent(
                forecastPercent: 87,
                cycleReset: reset,
                now: afterReset
            )
        )
        XCTAssertNil(CycleWindow.resolve(start: reset.addingTimeInterval(-7 * 86_400), reset: reset, now: afterReset))
        let snapshot = WidgetForecastSnapshot.hostSnapshot(
            isSignedIn: true,
            forecast: nil,
            cycleReset: reset,
            sparkline: [87],
            updatedAt: afterReset,
            now: afterReset,
            burnRateMode: BurnRateDisplayMode.perDay.rawValue
        )
        XCTAssertEqual(snapshot.state, WidgetForecastSnapshot.stateSyncing)
        XCTAssertEqual(PopoverCopy.statusLabel(for: nil), "Syncing")
        XCTAssertNil(snapshot.percentUsed)
    }

    func testLiveParseWithoutResetStillLeavesTheWindowUnknown() throws {
        let now = try XCTUnwrap(ISO8601DateFormatter().date(from: "2026-12-20T22:00:00Z"))
        let json = """
        { "usagePercent": 28, "grokPlanLabel": "Grok Bot Plan" }
        """
        let parsed = try XCTUnwrap(UsageParser.parseJSON(Data(json.utf8), now: now))
        XCTAssertEqual(parsed.usagePercent, 28, accuracy: 0.001)
        XCTAssertNil(parsed.cycleReset)
        XCTAssertNil(CycleWindow.resolve(start: parsed.cycleStart, reset: parsed.cycleReset, now: now))
        XCTAssertNil(
            ForecastDisplay.visibleUsagePercent(
                forecastPercent: parsed.usagePercent,
                cycleReset: parsed.cycleReset,
                now: now
            )
        )
    }

    private func assertPopoverAndWidgetRecover(
        parsed: ParsedDashboard,
        now: Date,
        expectedPercent: Double
    ) throws {
        let window = try XCTUnwrap(
            CycleWindow.resolve(start: parsed.cycleStart, reset: parsed.cycleReset, now: now)
        )
        XCTAssertGreaterThan(window.reset, now)
        let forecast = ForecastEngine.forecast(
            snapshots: [UsageSnapshot(recordedAt: now, usagePercent: parsed.usagePercent)],
            cycle: window,
            now: now
        )
        XCTAssertEqual(forecast.usagePercent, expectedPercent, accuracy: 0.001)
        XCTAssertEqual(
            ForecastDisplay.visibleUsagePercent(
                forecastPercent: forecast.usagePercent,
                cycleReset: window.reset,
                now: now
            ) ?? -1,
            expectedPercent,
            accuracy: 0.001
        )
        XCTAssertNotEqual(PopoverCopy.statusLabel(for: forecast.band), "Syncing")

        let snapshot = WidgetForecastSnapshot.hostSnapshot(
            isSignedIn: true,
            forecast: forecast,
            cycleReset: window.reset,
            sparkline: [parsed.usagePercent],
            updatedAt: now,
            now: now,
            burnRateMode: BurnRateDisplayMode.perDay.rawValue
        )
        XCTAssertEqual(snapshot.state, WidgetForecastSnapshot.stateReady)
        XCTAssertEqual(snapshot.percentUsed ?? -1, expectedPercent, accuracy: 0.001)
        XCTAssertTrue(snapshot.cycleKnown)
        XCTAssertNotNil(snapshot.resetText)
        XCTAssertFalse((snapshot.resetText ?? "").isEmpty)
    }
}
