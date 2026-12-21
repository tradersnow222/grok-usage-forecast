import XCTest
import GrokUsageForecast

final class UpdateCheckCadenceTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_700_000_000)
    private let fifteenMinutes: TimeInterval = 900

    func testFifteenMinuteCadenceConstant() {
        XCTAssertEqual(UpdateCheckCadence.fifteenMinuteInterval, 900)
        XCTAssertEqual(UpdateCheckCadence.sparkleMinimumScheduledInterval, 3600)
    }

    func testFirstLaunchWithNilLastCheckIsDue() {
        XCTAssertTrue(
            UpdateCheckCadence.isBackgroundCheckDue(
                lastCheckDate: nil,
                now: now,
                interval: fifteenMinutes,
                isEnabled: true
            )
        )
    }

    func testLessThanFifteenMinutesElapsedIsNotDue() {
        XCTAssertFalse(
            UpdateCheckCadence.isBackgroundCheckDue(
                lastCheckDate: now.addingTimeInterval(-(fifteenMinutes - 1)),
                now: now,
                interval: fifteenMinutes,
                isEnabled: true
            )
        )
    }

    func testFifteenMinutesOrMoreElapsedIsDue() {
        XCTAssertTrue(
            UpdateCheckCadence.isBackgroundCheckDue(
                lastCheckDate: now.addingTimeInterval(-fifteenMinutes),
                now: now,
                interval: fifteenMinutes,
                isEnabled: true
            )
        )
        XCTAssertTrue(
            UpdateCheckCadence.isBackgroundCheckDue(
                lastCheckDate: now.addingTimeInterval(-(fifteenMinutes + 30)),
                now: now,
                interval: fifteenMinutes,
                isEnabled: true
            )
        )
    }

    func testDisabledUpdaterIsNotDue() {
        XCTAssertFalse(
            UpdateCheckCadence.isBackgroundCheckDue(
                lastCheckDate: nil,
                now: now,
                interval: fifteenMinutes,
                isEnabled: false
            )
        )
        XCTAssertFalse(
            UpdateCheckCadence.isBackgroundCheckDue(
                lastCheckDate: now.addingTimeInterval(-(fifteenMinutes + 10)),
                now: now,
                interval: fifteenMinutes,
                isEnabled: false
            )
        )
    }

    func testFutureLastCheckFromClockSkewIsDue() {
        XCTAssertTrue(
            UpdateCheckCadence.isBackgroundCheckDue(
                lastCheckDate: now.addingTimeInterval(120),
                now: now,
                interval: fifteenMinutes,
                isEnabled: true
            )
        )
    }

    func testFiresWhenAutoCheckIsEnabledAndIdle() {
        XCTAssertTrue(
            UpdateCheckCadence.shouldStartBackgroundCheck(
                automaticallyChecksForUpdates: true,
                canCheckForUpdates: true,
                sessionInProgress: false,
                checkInFlight: false,
                lastCheckDate: now.addingTimeInterval(-fifteenMinutes),
                now: now
            )
        )
        XCTAssertTrue(
            UpdateCheckCadence.shouldStartBackgroundCheck(
                automaticallyChecksForUpdates: true,
                canCheckForUpdates: true,
                sessionInProgress: false,
                checkInFlight: false,
                lastCheckDate: nil,
                now: now
            )
        )
    }

    func testSkipsWhenAutoCheckIsDisabled() {
        XCTAssertFalse(
            UpdateCheckCadence.shouldStartBackgroundCheck(
                automaticallyChecksForUpdates: false,
                canCheckForUpdates: true,
                sessionInProgress: false,
                checkInFlight: false,
                lastCheckDate: nil,
                now: now
            )
        )
    }

    func testSkipsWhenACheckOrSessionIsAlreadyInProgress() {
        XCTAssertFalse(
            UpdateCheckCadence.shouldStartBackgroundCheck(
                automaticallyChecksForUpdates: true,
                canCheckForUpdates: true,
                sessionInProgress: true,
                checkInFlight: false,
                lastCheckDate: nil,
                now: now
            )
        )
        XCTAssertFalse(
            UpdateCheckCadence.shouldStartBackgroundCheck(
                automaticallyChecksForUpdates: true,
                canCheckForUpdates: true,
                sessionInProgress: false,
                checkInFlight: true,
                lastCheckDate: nil,
                now: now
            )
        )
        XCTAssertFalse(
            UpdateCheckCadence.shouldStartBackgroundCheck(
                automaticallyChecksForUpdates: true,
                canCheckForUpdates: false,
                sessionInProgress: false,
                checkInFlight: false,
                lastCheckDate: nil,
                now: now
            )
        )
    }

    func testHonorsMinimumIntervalAndAvoidsBackToBackTriggers() {
        XCTAssertFalse(
            UpdateCheckCadence.shouldStartBackgroundCheck(
                automaticallyChecksForUpdates: true,
                canCheckForUpdates: true,
                sessionInProgress: false,
                checkInFlight: false,
                lastCheckDate: now.addingTimeInterval(-60),
                now: now
            )
        )
        let lastSparkleCheck = now.addingTimeInterval(-1200)
        let lastAttempt = now.addingTimeInterval(-30)
        let latest = UpdateCheckCadence.latestCheckDate(lastSparkleCheck, lastAttempt)
        XCTAssertEqual(latest, lastAttempt)
        XCTAssertFalse(
            UpdateCheckCadence.shouldStartBackgroundCheck(
                automaticallyChecksForUpdates: true,
                canCheckForUpdates: true,
                sessionInProgress: false,
                checkInFlight: false,
                lastCheckDate: latest,
                now: now
            )
        )
    }
}
