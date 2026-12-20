import XCTest
import GrokUsageForecast

final class RefreshIntervalTests: XCTestCase {
    func testThirtySecondOptionIsAvailable() {
        XCTAssertEqual(RefreshInterval.thirtySeconds.rawValue, 30)
        XCTAssertEqual(RefreshInterval.thirtySeconds.seconds, 30)
        XCTAssertEqual(RefreshInterval.thirtySeconds.segmentTitle, "30s")
        XCTAssertTrue(RefreshInterval.allCases.contains(.thirtySeconds))
        XCTAssertEqual(
            RefreshInterval.allCases.map(\.segmentTitle),
            ["30s", "1m", "2m", "5m", "15m"]
        )
        XCTAssertEqual(RefreshInterval(rawValue: 30), .thirtySeconds)
    }

    func testOneMinuteRemainsTheDefault() {
        XCTAssertEqual(RefreshInterval.default, .oneMinute)
        XCTAssertEqual(RefreshInterval.default.rawValue, 60)
        XCTAssertEqual(RefreshInterval.oneMinute.segmentTitle, "1m")
        XCTAssertEqual(RefreshInterval(rawValue: 60), .oneMinute)
    }

    func testThirtySecondMachineUsesTheShorterCadence() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let machine = RefreshMachine(now: now, interval: .thirtySeconds, unit: 0.5)
        guard case .scheduled(let fire) = machine.phase else {
            return XCTFail("expected a scheduled refresh")
        }
        XCTAssertEqual(fire.timeIntervalSince(now), 30, accuracy: 0.001)
        XCTAssertEqual(RefreshMachine.scheduledDelay(interval: 30, unit: 0), 30 * 0.85, accuracy: 0.001)
    }
}
