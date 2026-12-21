import XCTest
import GrokUsageForecast

final class RefreshPolicyTests: XCTestCase {
    func testSPAShellSendsNoConditionalHeaders() {
        let stored = RefreshPolicy.spaShellConditionalHeaders(
            eTag: "abc",
            lastModified: "Wed, 16 Dec 2026 00:00:00 GMT"
        )
        XCTAssertTrue(stored.isEmpty)
        XCTAssertNil(stored["If-None-Match"])
        XCTAssertNil(stored["If-Modified-Since"])
        XCTAssertNil(stored["ETag"])

        for forecastLoaded in [false, true] {
            for isManual in [false, true] {
                let validators = RefreshPolicy.conditionalValidators(
                    forecastLoaded: forecastLoaded,
                    isManual: isManual,
                    eTag: "abc",
                    lastModified: "yesterday"
                )
                XCTAssertNil(validators.eTag)
                XCTAssertNil(validators.lastModified)
            }
        }
    }

    func testShellNotModifiedNeverFreezesUsage() {
        XCTAssertFalse(RefreshPolicy.acceptsNotModified(forecastLoaded: false))
        XCTAssertFalse(RefreshPolicy.acceptsNotModified(forecastLoaded: true))
        XCTAssertEqual(
            RefreshPolicy.htmlShellLoad(statusCode: 200, didReloadAfterNotModified: false),
            .fetch
        )
        XCTAssertEqual(
            RefreshPolicy.htmlShellLoad(statusCode: 304, didReloadAfterNotModified: false),
            .reloadForLiveUsage
        )
        XCTAssertEqual(
            RefreshPolicy.htmlShellLoad(statusCode: 304, didReloadAfterNotModified: true),
            .failed
        )
    }

    func testNetworkRefreshOnlyOnReconnect() {
        XCTAssertFalse(NetworkRefreshGate.shouldRefresh(previousSatisfied: nil, nowSatisfied: true))
        XCTAssertFalse(NetworkRefreshGate.shouldRefresh(previousSatisfied: true, nowSatisfied: true))
        XCTAssertFalse(NetworkRefreshGate.shouldRefresh(previousSatisfied: false, nowSatisfied: false))
        XCTAssertTrue(NetworkRefreshGate.shouldRefresh(previousSatisfied: false, nowSatisfied: true))
    }

    func testReconnectDoesNotSkipBackoffOrPause() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        XCTAssertTrue(
            NetworkRefreshGate.shouldRefreshOnReconnect(
                previousSatisfied: false,
                nowSatisfied: true,
                phase: .scheduled(now)
            )
        )
        XCTAssertFalse(
            NetworkRefreshGate.shouldRefreshOnReconnect(
                previousSatisfied: false,
                nowSatisfied: true,
                phase: .backingOff(until: now, attempt: 1)
            )
        )
        XCTAssertFalse(
            NetworkRefreshGate.shouldRefreshOnReconnect(
                previousSatisfied: false,
                nowSatisfied: true,
                phase: .pausedSleep
            )
        )
        XCTAssertFalse(
            NetworkRefreshGate.shouldRefreshOnReconnect(
                previousSatisfied: false,
                nowSatisfied: true,
                phase: .pausedLocked
            )
        )
    }
}
