import XCTest
import GrokUsageForecast

final class RefreshPolicyTests: XCTestCase {
    func testConditionalHeadersWaitForALoadedForecast() {
        let blocked = RefreshPolicy.conditionalValidators(
            forecastLoaded: false,
            isManual: false,
            eTag: "abc",
            lastModified: "yesterday"
        )
        XCTAssertNil(blocked.eTag)
        XCTAssertNil(blocked.lastModified)

        let manual = RefreshPolicy.conditionalValidators(
            forecastLoaded: true,
            isManual: true,
            eTag: "abc",
            lastModified: "yesterday"
        )
        XCTAssertNil(manual.eTag)
        XCTAssertNil(manual.lastModified)

        let scheduled = RefreshPolicy.conditionalValidators(
            forecastLoaded: true,
            isManual: false,
            eTag: "abc",
            lastModified: ""
        )
        XCTAssertEqual(scheduled.eTag, "abc")
        XCTAssertNil(scheduled.lastModified)
    }

    func testNotModifiedIsIgnoredUntilForecastExists() {
        XCTAssertFalse(RefreshPolicy.acceptsNotModified(forecastLoaded: false))
        XCTAssertTrue(RefreshPolicy.acceptsNotModified(forecastLoaded: true))
    }

    func testNetworkRefreshOnlyOnReconnect() {
        XCTAssertFalse(NetworkRefreshGate.shouldRefresh(previousSatisfied: nil, nowSatisfied: true))
        XCTAssertFalse(NetworkRefreshGate.shouldRefresh(previousSatisfied: true, nowSatisfied: true))
        XCTAssertFalse(NetworkRefreshGate.shouldRefresh(previousSatisfied: false, nowSatisfied: false))
        XCTAssertTrue(NetworkRefreshGate.shouldRefresh(previousSatisfied: false, nowSatisfied: true))
    }
}
