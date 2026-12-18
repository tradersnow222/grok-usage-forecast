import XCTest
import GrokUsageForecast

final class WidgetSnapshotTests: XCTestCase {
    func testPercentLeftIsClampedFromPercentUsed() {
        XCTAssertEqual(WidgetForecastSnapshot.percentLeft(fromUsed: 14), 86)
        XCTAssertEqual(WidgetForecastSnapshot.percentLeft(fromUsed: 0), 100)
        XCTAssertEqual(WidgetForecastSnapshot.percentLeft(fromUsed: 100), 0)
        XCTAssertEqual(WidgetForecastSnapshot.percentLeft(fromUsed: 114), 0)
        XCTAssertEqual(WidgetForecastSnapshot.percentLeft(fromUsed: -3), 100)
        XCTAssertEqual(WidgetForecastSnapshot.percentLeft(fromUsed: .nan), 0)

        let derived = WidgetForecastSnapshot.make(
            isSignedIn: true,
            percentUsed: 14,
            projectedEndPercent: 40,
            cycleKnown: true,
            paceBand: WidgetForecastSnapshot.paceBandToken(.onTrack),
            sparkline: [10, 14],
            updatedAt: Date(timeIntervalSince1970: 1_700_000_000)
        )
        XCTAssertEqual(derived.state, "ready")
        XCTAssertEqual(derived.percentLeft, 86)
        XCTAssertEqual(derived.paceBand, "safe")
        XCTAssertNil(derived.safeDailyPacePercent)
        XCTAssertNil(derived.confidence)

        let supplied = WidgetForecastSnapshot.make(
            isSignedIn: true,
            percentUsed: 14,
            percentLeft: 86.4,
            safeDailyPacePercent: 14.3,
            projectedEndPercent: 40,
            confidence: "medium",
            lowerBoundPercent: 30,
            upperBoundPercent: 55,
            cycleKnown: true
        )
        XCTAssertEqual(supplied.percentLeft, 86.4)
        XCTAssertEqual(supplied.safeDailyPacePercent, 14.3)
        XCTAssertEqual(supplied.confidence, "medium")
        XCTAssertEqual(supplied.lowerBoundPercent, 30)
        XCTAssertEqual(supplied.upperBoundPercent, 55)
    }

    func testUnknownCycleDropsResetTextAndSignedOutClearsReadings() {
        let syncing = WidgetForecastSnapshot.make(
            isSignedIn: true,
            percentUsed: nil,
            resetText: "3h 0m before reset",
            cycleKnown: false
        )
        XCTAssertEqual(syncing.state, "syncing")
        XCTAssertNil(syncing.percentLeft)
        XCTAssertNil(syncing.resetText)
        XCTAssertFalse(syncing.cycleKnown)

        let signedOut = WidgetForecastSnapshot.make(
            isSignedIn: false,
            percentUsed: 14,
            percentLeft: 86,
            resetText: "3h 0m before reset",
            cycleKnown: true,
            paceBand: "hot",
            sparkline: [1, 2]
        )
        XCTAssertEqual(signedOut.state, "signedOut")
        XCTAssertNil(signedOut.percentLeft)
        XCTAssertNil(signedOut.resetText)
        XCTAssertFalse(signedOut.cycleKnown)
        XCTAssertTrue(signedOut.sparkline.isEmpty)
    }

    func testSnapshotRoundTripAndNilContainerFallback() throws {
        let updatedAt = Date(timeIntervalSince1970: 1_700_000_000)
        let snapshot = WidgetForecastSnapshot.make(
            isSignedIn: true,
            percentUsed: 14,
            safeDailyPacePercent: 14.3,
            projectedEndPercent: 48,
            runOutText: nil,
            resetText: "2h 5m before reset",
            cycleKnown: true,
            paceBand: "watch",
            sparkline: [10, 12, 14],
            updatedAt: updatedAt
        )

        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("widget-snapshot-\(UUID().uuidString)", isDirectory: true)
        let support = root.appendingPathComponent("Application Support", isDirectory: true)
        let container = root.appendingPathComponent("AppGroup", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }

        let fallback = WidgetSnapshotFile.directoryURL(
            groupIdentifier: "group.local.grok-usage-forecast",
            containerURL: { _ in nil },
            applicationSupportURL: support
        )
        XCTAssertEqual(fallback, support)
        let written = try WidgetSnapshotFile.write(snapshot, to: fallback)
        XCTAssertEqual(written.lastPathComponent, WidgetSnapshotFile.fileName)
        XCTAssertTrue(FileManager.default.fileExists(atPath: written.path))
        let loaded = try XCTUnwrap(WidgetSnapshotFile.read(from: support))
        XCTAssertEqual(loaded, snapshot)

        let raw = try String(contentsOf: written, encoding: .utf8)
        XCTAssertTrue(raw.contains("2023-11-14T22:13:20Z"))
        XCTAssertFalse(raw.contains("1700000000"))

        let preferred = WidgetSnapshotFile.directoryURL(
            groupIdentifier: "group.local.grok-usage-forecast",
            containerURL: { _ in container },
            applicationSupportURL: support
        )
        XCTAssertEqual(preferred, container)
        let groupFile = try WidgetSnapshotFile.write(snapshot, to: preferred)
        XCTAssertTrue(groupFile.path.hasPrefix(container.path))
    }

    func testAppGroupIdentifierPrefersPlistThenBundleFallback() {
        let fromPlist = WidgetSnapshotFile.appGroupIdentifier(
            infoDictionary: [WidgetSnapshotFile.appGroupInfoKey: "group.local.grok-usage-forecast"],
            bundleIdentifier: "other.bundle"
        )
        XCTAssertEqual(fromPlist, "group.local.grok-usage-forecast")

        let unresolved = WidgetSnapshotFile.appGroupIdentifier(
            infoDictionary: [WidgetSnapshotFile.appGroupInfoKey: "$(APP_GROUP_ID)"],
            bundleIdentifier: "local.grok-usage-forecast"
        )
        XCTAssertEqual(unresolved, "group.local.grok-usage-forecast")

        let missing = WidgetSnapshotFile.appGroupIdentifier(
            infoDictionary: [:],
            bundleIdentifier: "local.grok-usage-forecast"
        )
        XCTAssertEqual(missing, "group.local.grok-usage-forecast")
        XCTAssertNil(WidgetSnapshotFile.lastResortAppGroupIdentifier(bundleIdentifier: "  "))
    }
}
