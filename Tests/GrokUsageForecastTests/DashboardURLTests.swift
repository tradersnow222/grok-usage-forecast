import XCTest
import GrokUsageForecast

final class DashboardURLTests: XCTestCase {
    func testGrokAndCursorDashboardURLs() {
        XCTAssertTrue(DashboardURL.isDashboard(url("https://grok.com/dashboard/usage")))
        XCTAssertTrue(DashboardURL.isDashboard(url("https://www.grok.com/dashboard/usage")))
        XCTAssertTrue(DashboardURL.isDashboard(url("https://grok.com/dashboard")))
        XCTAssertTrue(DashboardURL.isDashboard(url("https://cursor.com/dashboard?tab=usage")))
        XCTAssertTrue(DashboardURL.isDashboard(url("https://cursor.com/dashboard")))
        XCTAssertTrue(DashboardURL.isDashboard(url("https://www.cursor.com/dashboard/usage")))
        XCTAssertTrue(DashboardURL.isDashboard(url("https://api.cursor.com/Dashboard")))
    }

    func testRejectsNonDashboardAndLookalikeHosts() {
        XCTAssertFalse(DashboardURL.isDashboard(url("https://grok.com/login")))
        XCTAssertFalse(DashboardURL.isDashboard(url("https://cursor.com/login")))
        XCTAssertFalse(DashboardURL.isDashboard(url("https://notgrok.com/dashboard")))
        XCTAssertFalse(DashboardURL.isDashboard(url("https://grok.com.evil.com/dashboard/usage")))
        XCTAssertFalse(DashboardURL.isDashboard(url("https://cursor.com.evil.com/dashboard")))
        XCTAssertFalse(DashboardURL.isDashboard(url("https://example.com/dashboard/usage")))
    }

    func testEntryURLStaysOnCursorDashboard() {
        XCTAssertEqual(DashboardURL.entryURL.absoluteString, "https://cursor.com/dashboard?tab=usage")
        XCTAssertTrue(DashboardURL.isDashboard(DashboardURL.entryURL))
    }

    func testUsageAPIPath() {
        XCTAssertTrue(DashboardURL.isUsageAPI("/dashboard/api/dashboard/get-current-period-usage"))
        XCTAssertFalse(DashboardURL.isUsageAPI("/dashboard/api/dashboard/list-cursor-session-account-collapse-candidates"))
        XCTAssertFalse(DashboardURL.isUsageAPI("/dashboard/billing"))
    }

    func testAlreadyOnDashboardSettlesImmediately() {
        let parsed = sample(76)
        let grok = url("https://grok.com/dashboard/usage")
        let cursor = url("https://cursor.com/dashboard?tab=usage")
        var held = HeldUsageParse()
        XCTAssertEqual(
            held.receive(
                parsed: parsed,
                pageURL: grok,
                payloadPath: "/dashboard/api/dashboard/get-current-period-usage"
            ),
            .settle(parsed)
        )
        XCTAssertNil(held.pending)

        held = HeldUsageParse()
        XCTAssertEqual(
            held.receive(parsed: parsed, pageURL: cursor, payloadPath: "/dashboard/api/dashboard/get-current-period-usage"),
            .settle(parsed)
        )
        XCTAssertNil(held.pending)
    }

    func testHeldParseReplaysWhenDashboardURLIsReached() {
        let parsed = sample(64)
        let early = url("https://authenticator.cursor.sh/login")
        var held = HeldUsageParse()
        XCTAssertEqual(
            held.receive(
                parsed: parsed,
                pageURL: early,
                payloadPath: "/dashboard/api/dashboard/get-current-period-usage"
            ),
            .hold
        )
        XCTAssertEqual(held.pending, parsed)
        XCTAssertNil(held.replayIfReady(pageURL: early))
        XCTAssertEqual(held.pending, parsed)

        let grok = url("https://grok.com/dashboard/usage")
        XCTAssertEqual(held.replayIfReady(pageURL: grok), parsed)
        XCTAssertNil(held.pending)
        XCTAssertNil(held.replayIfReady(pageURL: grok))
    }

    func testHeldParseReplaysOnCursorDashboardToo() {
        let parsed = sample(40)
        var held = HeldUsageParse()
        XCTAssertEqual(
            held.receive(parsed: parsed, pageURL: nil, payloadPath: "/dashboard/api/dashboard/get-current-period-usage"),
            .hold
        )
        let cursor = url("https://cursor.com/dashboard?tab=usage")
        XCTAssertEqual(held.replayIfReady(pageURL: cursor), parsed)
        XCTAssertNil(held.pending)
    }

    func testLaterUnparsedPayloadDoesNotDropHeldParse() {
        let parsed = sample(12)
        var held = HeldUsageParse()
        _ = held.receive(
            parsed: parsed,
            pageURL: url("https://accounts.google.com/o/oauth2"),
            payloadPath: "/dashboard/api/dashboard/get-current-period-usage"
        )
        XCTAssertEqual(
            held.receive(parsed: nil, pageURL: url("https://grok.com/login"), payloadPath: "/dashboard/billing"),
            .waiting
        )
        XCTAssertEqual(held.pending, parsed)
        XCTAssertEqual(held.replayIfReady(pageURL: url("https://grok.com/dashboard")), parsed)
    }

    private func url(_ string: String) -> URL {
        URL(string: string)!
    }

    private func sample(_ percent: Double) -> ParsedDashboard {
        ParsedDashboard(usagePercent: percent, cycleStart: nil, cycleReset: nil)
    }
}
