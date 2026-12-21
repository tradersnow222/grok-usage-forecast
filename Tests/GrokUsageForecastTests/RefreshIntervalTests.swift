import XCTest
import GrokUsageForecast

final class RefreshIntervalTests: XCTestCase {
    func testAutomaticCadenceIsThirtySeconds() {
        XCTAssertEqual(RefreshInterval.thirtySeconds.rawValue, 30)
        XCTAssertEqual(RefreshInterval.thirtySeconds.seconds, 30)
        XCTAssertEqual(RefreshInterval.default, .thirtySeconds)
        XCTAssertEqual(RefreshInterval.default.rawValue, 30)
        XCTAssertEqual(RefreshInterval(rawValue: 30), .thirtySeconds)
    }

    func testLegacyStoredIntervalsAreIgnored() {
        XCTAssertEqual(RefreshInterval.automaticCadence(storedRawValue: nil), .thirtySeconds)
        XCTAssertEqual(RefreshInterval.automaticCadence(storedRawValue: 60), .thirtySeconds)
        XCTAssertEqual(RefreshInterval.automaticCadence(storedRawValue: 120), .thirtySeconds)
        XCTAssertEqual(RefreshInterval.automaticCadence(storedRawValue: 300), .thirtySeconds)
        XCTAssertEqual(RefreshInterval.automaticCadence(storedRawValue: 900), .thirtySeconds)
        XCTAssertNil(RefreshInterval(rawValue: 60))
    }

    func testThirtySecondMachineUsesTheAutomaticCadence() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let machine = RefreshMachine(now: now, interval: .default, unit: 0.5)
        guard case .scheduled(let fire) = machine.phase else {
            return XCTFail("expected a scheduled refresh")
        }
        XCTAssertEqual(fire.timeIntervalSince(now), 30, accuracy: 0.001)
        XCTAssertEqual(RefreshMachine.scheduledDelay(interval: 30, unit: 0), 30 * 0.85, accuracy: 0.001)
    }
}
