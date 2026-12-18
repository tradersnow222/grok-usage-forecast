import XCTest
import GrokUsageForecast

final class WidgetSnapshotTests: XCTestCase {
    func testDisplayNameMatchesTheXcconfigValue() {
        XCTAssertEqual(AppBranding.displayName, "Grok Usage Forecast")
    }

    func testPercentLeftAndSafePace() {
        XCTAssertEqual(ForecastDisplay.percentLeft(usagePercent: 14), 86)
        XCTAssertEqual(ForecastDisplay.percentLeft(usagePercent: -4), 100)
        XCTAssertEqual(ForecastDisplay.percentLeft(usagePercent: 130), 0)
        XCTAssertEqual(ForecastDisplay.percentLeftText(86), "86% left")
        XCTAssertEqual(ForecastDisplay.safePaceText(14.3), "Safe pace 14.3%/day")

        let now = Date(timeIntervalSince1970: 1_700_000_000)
        let reset = now.addingTimeInterval(6 * 86_400)
        let pace = ForecastDisplay.safeDailyPacePercent(percentLeft: 86, now: now, reset: reset)
        XCTAssertEqual(pace, 86.0 / 6.0, accuracy: 0.000_001)
    }

    func testSafePaceClampsWhenUnderOneDayRemains() {
        let now = Date(timeIntervalSince1970: 1_700_000_000)
        let reset = now.addingTimeInterval(3 * 3_600)
        let pace = ForecastDisplay.safeDailyPacePercent(percentLeft: 12, now: now, reset: reset)
        XCTAssertEqual(pace, 12, accuracy: 0.000_001)
    }

    func testSnapshotRoundTripUsesISO8601() throws {
        let updated = Date(timeIntervalSince1970: 1_700_000_000)
        let snapshot = WidgetForecastSnapshot(
            state: "ready",
            percentLeft: 86,
            safeDailyPacePercent: 14.3,
            projectedEndPercent: 62,
            confidence: "high",
            lowerBoundPercent: 48,
            upperBoundPercent: 76,
            runOutText: nil,
            resetText: "12d before reset",
            cycleKnown: true,
            paceBand: "safe",
            sparkline: [4, 8, 11],
            updatedAt: updated
        )
        let data = try WidgetForecastSnapshot.encode(snapshot)
        let text = String(decoding: data, as: UTF8.self)
        XCTAssertTrue(text.contains("2023-11-14T22:13:20Z"))
        let decoded = try WidgetForecastSnapshot.decode(data)
        XCTAssertEqual(decoded, snapshot)

        let fractional = text.replacingOccurrences(of: "2023-11-14T22:13:20Z", with: "2023-11-14T22:13:20.000Z")
        let fromFractional = try WidgetForecastSnapshot.decode(Data(fractional.utf8))
        XCTAssertEqual(fromFractional.updatedAt, updated)
    }

    func testUnknownCycleOmitsCountdown() {
        let now = Date(timeIntervalSince1970: 1_700_000_000)
        let snapshot = WidgetForecastSnapshot.assembled(
            isSignedIn: true,
            usagePercent: 20,
            projectedEndPercent: 40,
            band: .onTrack,
            runOutText: "Wed 9 PM",
            resetText: "10d before reset",
            cycleKnown: false,
            sparkline: [20],
            updatedAt: now,
            now: now,
            reset: now.addingTimeInterval(86_400)
        )
        XCTAssertEqual(snapshot.state, "syncing")
        XCTAssertEqual(snapshot.percentLeft, 80)
        XCTAssertNil(snapshot.resetText)
        XCTAssertNil(snapshot.runOutText)
        XCTAssertNil(snapshot.projectedEndPercent)
        XCTAssertFalse(snapshot.cycleKnown)
    }

    func testReadySnapshotDerivesPaceFromUsage() {
        let now = Date(timeIntervalSince1970: 1_700_000_000)
        let snapshot = WidgetForecastSnapshot.assembled(
            isSignedIn: true,
            usagePercent: 14,
            projectedEndPercent: 30,
            band: .tightPace,
            runOutText: nil,
            resetText: "10d before reset",
            cycleKnown: true,
            sparkline: [14],
            updatedAt: now,
            now: now,
            reset: now.addingTimeInterval(10 * 86_400)
        )
        XCTAssertEqual(snapshot.state, "ready")
        XCTAssertEqual(snapshot.percentLeft, 86)
        XCTAssertEqual(snapshot.safeDailyPacePercent ?? 0, 8.6, accuracy: 0.000_001)
        XCTAssertEqual(snapshot.paceBand, "watch")
        XCTAssertEqual(snapshot.resetText, "10d before reset")
    }

    func testEngineValuesOverrideDerivedPace() {
        let now = Date(timeIntervalSince1970: 1_700_000_000)
        let snapshot = WidgetForecastSnapshot.assembled(
            isSignedIn: true,
            usagePercent: 14,
            projectedEndPercent: 30,
            band: .onTrack,
            runOutText: nil,
            resetText: "10d before reset",
            cycleKnown: true,
            sparkline: [],
            updatedAt: now,
            now: now,
            reset: now.addingTimeInterval(10 * 86_400),
            percentLeft: 70,
            safeDailyPacePercent: 5
        )
        XCTAssertEqual(snapshot.percentLeft, 70)
        XCTAssertEqual(snapshot.safeDailyPacePercent, 5)
        XCTAssertEqual(snapshot.paceBand, "safe")
    }

    func testSignedOutClearsForecastFields() {
        let snapshot = WidgetForecastSnapshot.assembled(
            isSignedIn: false,
            usagePercent: 10,
            projectedEndPercent: 20,
            band: .likelyToRunOut,
            runOutText: "soon",
            resetText: "1d before reset",
            cycleKnown: true,
            sparkline: [10],
            updatedAt: Date(timeIntervalSince1970: 1_700_000_000),
            now: Date(timeIntervalSince1970: 1_700_000_000),
            reset: Date(timeIntervalSince1970: 1_700_086_400)
        )
        XCTAssertEqual(snapshot.state, "signedOut")
        XCTAssertNil(snapshot.percentLeft)
        XCTAssertNil(snapshot.safeDailyPacePercent)
        XCTAssertNil(snapshot.resetText)
        XCTAssertFalse(snapshot.cycleKnown)
        XCTAssertTrue(snapshot.sparkline.isEmpty)
    }

    func testFileURLFallsBackWhenAppGroupContainerIsNil() {
        let support = URL(fileURLWithPath: "/tmp/grok-support")
        let url = WidgetSnapshotStore.fileURL(
            groupIdentifier: "group.local.grok-usage-forecast",
            applicationSupportDirectory: support,
            containerLookup: { _ in nil }
        )
        XCTAssertEqual(url.lastPathComponent, "usage-forecast-snapshot.json")
        XCTAssertEqual(url.deletingLastPathComponent().path, support.path)
    }

    func testFileURLUsesAppGroupContainerWhenPresent() {
        let container = URL(fileURLWithPath: "/tmp/group-container")
        let support = URL(fileURLWithPath: "/tmp/grok-support")
        let url = WidgetSnapshotStore.fileURL(
            groupIdentifier: "group.example.grok-usage-forecast",
            applicationSupportDirectory: support,
            containerLookup: { identifier in
                XCTAssertEqual(identifier, "group.example.grok-usage-forecast")
                return container
            }
        )
        XCTAssertEqual(url.deletingLastPathComponent().path, container.path)
    }

    func testReadWriteRoundTrip() throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("widget-snapshot-\(UUID().uuidString)", isDirectory: true)
        let url = directory.appendingPathComponent(WidgetSnapshotStore.fileName)
        try WidgetSnapshotStore.write(.syncing, to: url)
        let decoded = try WidgetSnapshotStore.read(from: url)
        XCTAssertEqual(decoded, .syncing)
        try? FileManager.default.removeItem(at: directory)
    }

    func testAppGroupFallbackMatchesXcconfigPattern() {
        XCTAssertEqual(
            AppGroupIdentifier.fallback(bundleIdentifier: "local.grok-usage-forecast"),
            "group.local.grok-usage-forecast"
        )
        XCTAssertEqual(
            AppGroupIdentifier.fallback(bundleIdentifier: "local.grok-usage-forecast.widget"),
            "group.local.grok-usage-forecast"
        )
        XCTAssertEqual(
            AppGroupIdentifier.fallback(bundleIdentifier: nil),
            "group.local.grok-usage-forecast"
        )
        XCTAssertEqual(
            AppGroupIdentifier.resolve(infoValue: "group.team.grok-usage-forecast", bundleIdentifier: "local.grok-usage-forecast"),
            "group.team.grok-usage-forecast"
        )
        XCTAssertEqual(
            AppGroupIdentifier.resolve(infoValue: "$(APP_GROUP_ID)", bundleIdentifier: "acme.grok-usage-forecast"),
            "group.acme.grok-usage-forecast"
        )
        XCTAssertEqual(
            WidgetSnapshotStore.applicationSupportFolderName,
            SnapshotStore.applicationSupportDirectoryName
        )
    }
}
