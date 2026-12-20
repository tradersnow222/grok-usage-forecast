import XCTest
import GrokUsageForecast

final class UpdateBannerStateTests: XCTestCase {
    func testAvailableVersionShowsBannerAndGearBadge() {
        let state = UpdateBannerState.make(availableVersion: "1.3.2")
        XCTAssertTrue(state.isVisible)
        XCTAssertEqual(state.title, "Update available (v1.3.2)")
        XCTAssertEqual(state.actionLabel, "Update")
        XCTAssertTrue(state.showGearBadge)
        assertNoDash(state.title)
        assertNoDash(state.actionLabel)
    }

    func testVersionAlreadyPrefixedAvoidsDoubleV() {
        let state = UpdateBannerState.make(availableVersion: "v1.3.2")
        XCTAssertTrue(state.isVisible)
        XCTAssertEqual(state.title, "Update available (v1.3.2)")
        XCTAssertEqual(state.actionLabel, "Update")
        XCTAssertTrue(state.showGearBadge)
        XCTAssertFalse(state.title.contains("vv"))
    }

    func testNilOrEmptyVersionHidesBannerAndGearBadge() {
        for version in [nil, "", "   "] as [String?] {
            let state = UpdateBannerState.make(availableVersion: version)
            XCTAssertFalse(state.isVisible)
            XCTAssertEqual(state.title, "")
            XCTAssertEqual(state.actionLabel, "Update")
            XCTAssertFalse(state.showGearBadge)
        }
    }

    private func assertNoDash(_ text: String) {
        XCTAssertFalse(text.contains("\u{2014}"))
        XCTAssertFalse(text.contains("\u{2013}"))
    }
}
