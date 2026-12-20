import XCTest
import GrokUsageForecast

final class UpdateCheckCadenceTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_700_000_000)
    private let hour: TimeInterval = 3600

    func testFirstLaunchWithNilLastCheckIsDue() {
        XCTAssertTrue(
            UpdateCheckCadence.isBackgroundCheckDue(
                lastCheckDate: nil,
                now: now,
                interval: hour,
                isEnabled: true
            )
        )
    }

    func testLessThanOneHourElapsedIsNotDue() {
        XCTAssertFalse(
            UpdateCheckCadence.isBackgroundCheckDue(
                lastCheckDate: now.addingTimeInterval(-(hour - 1)),
                now: now,
                interval: hour,
                isEnabled: true
            )
        )
    }

    func testOneHourOrMoreElapsedIsDue() {
        XCTAssertTrue(
            UpdateCheckCadence.isBackgroundCheckDue(
                lastCheckDate: now.addingTimeInterval(-hour),
                now: now,
                interval: hour,
                isEnabled: true
            )
        )
        XCTAssertTrue(
            UpdateCheckCadence.isBackgroundCheckDue(
                lastCheckDate: now.addingTimeInterval(-(hour + 30)),
                now: now,
                interval: hour,
                isEnabled: true
            )
        )
    }

    func testDisabledUpdaterIsNotDue() {
        XCTAssertFalse(
            UpdateCheckCadence.isBackgroundCheckDue(
                lastCheckDate: nil,
                now: now,
                interval: hour,
                isEnabled: false
            )
        )
        XCTAssertFalse(
            UpdateCheckCadence.isBackgroundCheckDue(
                lastCheckDate: now.addingTimeInterval(-(hour + 10)),
                now: now,
                interval: hour,
                isEnabled: false
            )
        )
    }

    func testFutureLastCheckFromClockSkewIsDue() {
        XCTAssertTrue(
            UpdateCheckCadence.isBackgroundCheckDue(
                lastCheckDate: now.addingTimeInterval(120),
                now: now,
                interval: hour,
                isEnabled: true
            )
        )
    }

    func testHourlyIntervalConstant() {
        XCTAssertEqual(UpdateCheckCadence.hourlyInterval, 3600)
    }
}
