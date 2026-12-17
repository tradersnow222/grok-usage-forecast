import XCTest
import GrokUsageForecast

final class UsageParserTests: XCTestCase {
    /// Fixture JSON lives only in this test target.
    private let fixtureJSON = """
    {
      "usagePercent": 64,
      "billingCycleStart": "2026-12-01T00:00:00Z",
      "billingCycleEnd": "2027-01-01T00:00:00Z"
    }
    """

    func testEmptyInputIsNil() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        XCTAssertNil(UsageParser.parseJSON(Data(), now: now))
        XCTAssertNil(UsageParser.parseJSON(Data("{}".utf8), now: now))
        XCTAssertNil(UsageParser.parseJSON(Data("[]".utf8), now: now))
        XCTAssertNil(UsageParser.parseHTML("", now: now))
        XCTAssertNil(UsageParser.parseHTML("   ", now: now))
        XCTAssertNil(UsageParser.parseHTML("<html><body>No usage yet</body></html>", now: now))
    }

    func testFixtureJSONParsesUsageAndCycle() throws {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let parsed = UsageParser.parseJSON(Data(fixtureJSON.utf8), now: now)
        let start = try XCTUnwrap(ISO8601DateFormatter().date(from: "2026-12-01T00:00:00Z"))
        let reset = try XCTUnwrap(ISO8601DateFormatter().date(from: "2027-01-01T00:00:00Z"))
        XCTAssertEqual(parsed?.usagePercent, 64)
        XCTAssertEqual(parsed?.cycleStart, start)
        XCTAssertEqual(parsed?.cycleReset, reset)
    }
}
