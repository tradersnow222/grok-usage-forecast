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

    func testPlanUsedAndLimitBeatsUnrelatedRequestBucket() throws {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let json = """
        {
          "gpt-4": { "numRequests": 10, "maxRequestUsage": 500 },
          "billingCycleStart": "2026-12-01T00:00:00Z",
          "billingCycleEnd": "2027-01-01T00:00:00Z",
          "individualUsage": { "plan": { "used": 800, "limit": 1000 } }
        }
        """
        let parsed = try XCTUnwrap(UsageParser.parseJSON(Data(json.utf8), now: now))
        XCTAssertEqual(parsed.usagePercent, 80, accuracy: 0.001)
        XCTAssertNotNil(parsed.cycleStart)
        XCTAssertNotNil(parsed.cycleReset)
    }

    func testUsedPercentAndResetAt() throws {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let json = """
        { "weeklyUsage": { "usedPercent": 42, "resetAt": "2026-12-24T00:00:00Z" } }
        """
        let parsed = try XCTUnwrap(UsageParser.parseJSON(Data(json.utf8), now: now))
        XCTAssertEqual(parsed.usagePercent, 42, accuracy: 0.001)
        XCTAssertEqual(parsed.cycleReset, ISO8601DateFormatter().date(from: "2026-12-24T00:00:00Z"))
    }

    func testBareUsedAndLimitIsIgnored() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let json = "{ \"used\": 1, \"limit\": 2 }"
        XCTAssertNil(UsageParser.parseJSON(Data(json.utf8), now: now))
    }

    func testVisibleUsageSentenceAndResetDate() throws {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let html = "<div>You've used 42% of your included Grok usage. Resets on February 2, 2027.</div>"
        let parsed = try XCTUnwrap(UsageParser.parseHTML(html, now: now))
        XCTAssertEqual(parsed.usagePercent, 42, accuracy: 0.001)
        XCTAssertEqual(parsed.cycleReset, UsageParserTests.human("February 2, 2027"))
    }

    func testSplitSpanPercent() throws {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let html = "<p>Included usage <span>7</span> <span>9</span> <span>% of plan</span></p>"
        let parsed = try XCTUnwrap(UsageParser.parseHTML(html, now: now))
        XCTAssertEqual(parsed.usagePercent, 79, accuracy: 0.001)
    }

    func testIncludedRatio() throws {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let text = "Included usage 1,200 of 2,000 this cycle."
        let parsed = try XCTUnwrap(UsageParser.parseHTML(text, now: now))
        XCTAssertEqual(parsed.usagePercent, 60, accuracy: 0.001)
    }

    func testResetInDays() throws {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let text = "Grok usage 15%. Resets in 12 days."
        let parsed = try XCTUnwrap(UsageParser.parseHTML(text, now: now))
        XCTAssertEqual(parsed.usagePercent, 15, accuracy: 0.001)
        XCTAssertEqual(parsed.cycleReset, now.addingTimeInterval(12 * 86_400))
    }

    func testEmbeddedNextData() throws {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let html = """
        <html><script id="__NEXT_DATA__" type="application/json">{"usagePercent":55,"billingCycleStart":"2026-12-01T00:00:00Z","billingCycleEnd":"2027-01-01T00:00:00Z"}</script></html>
        """
        let parsed = try XCTUnwrap(UsageParser.parseHTML(html, now: now))
        XCTAssertEqual(parsed.usagePercent, 55, accuracy: 0.001)
        XCTAssertNotNil(parsed.cycleStart)
    }

    func testUnrelatedPercentIsIgnored() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        XCTAssertNil(UsageParser.parseHTML("<p>Save 100% today</p>", now: now))
    }

    private static func human(_ text: String) -> Date? {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        formatter.dateFormat = "MMMM d, yyyy"
        return formatter.date(from: text)
    }
}
