import XCTest
import GrokUsageForecast

final class WidgetPlacementTests: XCTestCase {
    func testDefaultOriginIsTopRight() {
        let origin = WidgetPlacement.origin(
            savedX: nil,
            savedY: nil,
            width: 280,
            height: 230,
            visibleX: 0,
            visibleY: 0,
            visibleWidth: 1440,
            visibleHeight: 900
        )
        XCTAssertEqual(origin.x, 1136, accuracy: 0.001)
        XCTAssertEqual(origin.y, 646, accuracy: 0.001)
    }

    func testSavedOriginIsClampedIntoTheVisibleFrame() {
        let origin = WidgetPlacement.origin(
            savedX: -500,
            savedY: 5000,
            width: 280,
            height: 230,
            visibleX: 0,
            visibleY: 0,
            visibleWidth: 1440,
            visibleHeight: 900
        )
        XCTAssertEqual(origin.x, 0, accuracy: 0.001)
        XCTAssertEqual(origin.y, 670, accuracy: 0.001)
    }
}
