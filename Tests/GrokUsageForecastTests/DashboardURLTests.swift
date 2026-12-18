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
        XCTAssertEqual(DashboardURL.preferredUsageURL.absoluteString, "https://grok.com/dashboard/usage")
    }

    func testPreferredDashboardURLAndSignOutFallback() {
        let grok = url("https://grok.com/dashboard/usage")
        XCTAssertEqual(DashboardURL.loadURL(remembered: grok), grok)
        XCTAssertEqual(
            DashboardURL.rememberableDashboardURL(url("https://grok.com/dashboard/usage?from=sso")),
            grok
        )
        XCTAssertEqual(DashboardURL.loadURL(remembered: nil), DashboardURL.entryURL)
        XCTAssertEqual(DashboardURL.loadURL(remembered: url("https://evil.example/dashboard/usage")), DashboardURL.entryURL)
        XCTAssertEqual(DashboardURL.loadURL(remembered: url("https://accounts.spacexsi.com/cookie-chain")), DashboardURL.entryURL)
        XCTAssertEqual(DashboardURL.urlAfterSignOut(), DashboardURL.entryURL)
        XCTAssertEqual(DashboardURL.loadURL(remembered: nil), DashboardURL.urlAfterSignOut())
    }

    func testCookieChainDetectionAndAllowedDest() {
        let hop = url("https://accounts.spacexsi.com/cookie-chain")
        let api = url("https://accounts.spacexsi.com/api/cookie-chain")
        XCTAssertTrue(DashboardURL.isCookieChainURL(hop))
        XCTAssertTrue(DashboardURL.isCookieChainURL(api))
        XCTAssertTrue(DashboardURL.isIntermediateHop(hop, domLength: 0))
        XCTAssertFalse(DashboardURL.isDashboard(hop))
        XCTAssertFalse(DashboardURL.isDashboard(api))

        let allowed = #"{"dest":"https://grok.com/dashboard/usage","hops":["https://accounts.spacexsi.com/cookie-chain"]}"#
        XCTAssertEqual(
            DashboardURL.cookieChainDestination(in: Data(allowed.utf8)),
            url("https://grok.com/dashboard/usage")
        )
        let nested = #"{"destination":{"url":"https://cursor.com/dashboard?tab=usage"}}"#
        XCTAssertEqual(
            DashboardURL.cookieChainDestination(in: Data(nested.utf8)),
            url("https://cursor.com/dashboard?tab=usage")
        )

        let evil = #"{"dest":"https://evil.example/dashboard/usage","hops":[]}"#
        XCTAssertNil(DashboardURL.cookieChainDestination(in: Data(evil.utf8)))
        let login = #"{"dest":"https://grok.com/login"}"#
        XCTAssertNil(DashboardURL.cookieChainDestination(in: Data(login.utf8)))
        let chainDest = #"{"dest":"https://accounts.spacexsi.com/cookie-chain"}"#
        XCTAssertNil(DashboardURL.cookieChainDestination(in: Data(chainDest.utf8)))

        let grok = url("https://grok.com/dashboard/usage")
        XCTAssertEqual(
            DashboardURL.navigationAfterCookieChain(pageURL: hop, domLength: 0, destination: grok),
            grok
        )
        XCTAssertEqual(
            DashboardURL.navigationAfterCookieChain(pageURL: api, domLength: 0, destination: url("https://evil.example/phish")),
            DashboardURL.preferredUsageURL
        )
        XCTAssertNil(DashboardURL.navigationAfterCookieChain(pageURL: hop, domLength: 40, destination: grok))
        XCTAssertNil(
            DashboardURL.navigationAfterCookieChain(
                pageURL: url("https://authenticator.cursor.sh/login"),
                domLength: 0,
                destination: nil
            )
        )
    }

    func testDirectLoadFallsBackToEntryOnSignIn() {
        let login = url("https://authenticator.cursor.sh/login")
        XCTAssertTrue(DashboardURL.isSignInURL(login))
        XCTAssertTrue(DashboardURL.shouldFallbackToEntry(pageURL: login, attemptedDirect: true, alreadyFellBack: false))
        XCTAssertFalse(DashboardURL.shouldFallbackToEntry(pageURL: login, attemptedDirect: true, alreadyFellBack: true))
        XCTAssertFalse(DashboardURL.shouldFallbackToEntry(pageURL: login, attemptedDirect: false, alreadyFellBack: false))
        XCTAssertFalse(
            DashboardURL.shouldFallbackToEntry(
                pageURL: url("https://grok.com/dashboard/usage"),
                attemptedDirect: true,
                alreadyFellBack: false
            )
        )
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
