import XCTest
@testable import GrokUsageForecast

final class SignInParkingTests: XCTestCase {
    func testVisibleSignInIsNotParked() {
        XCTAssertEqual(
            SignInParking.decision(isPresenting: true, isParked: false, hasWebView: true),
            .skip
        )
    }

    func testHiddenWebViewIsParkedOnce() {
        XCTAssertEqual(
            SignInParking.decision(isPresenting: false, isParked: false, hasWebView: true),
            .parkOffscreen
        )
        XCTAssertEqual(
            SignInParking.decision(isPresenting: false, isParked: true, hasWebView: true),
            .skip
        )
    }

    func testMissingWebViewIsNotParked() {
        XCTAssertEqual(
            SignInParking.decision(isPresenting: false, isParked: false, hasWebView: false),
            .skip
        )
    }
}
