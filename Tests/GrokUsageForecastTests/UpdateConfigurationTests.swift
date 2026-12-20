import XCTest
import GrokUsageForecast

final class UpdateConfigurationTests: XCTestCase {
    func testFeedURLConstantIsHTTPS() {
        XCTAssertTrue(UpdateConfiguration.isValidFeedURL(UpdateConfiguration.feedURLString))
        XCTAssertEqual(
            UpdateConfiguration.feedURLString,
            "https://raw.githubusercontent.com/tradersnow222/grok-usage-forecast/main/appcast.xml"
        )
    }

    func testRejectsMissingOrNonHTTPSFeedURL() {
        XCTAssertFalse(UpdateConfiguration.isValidFeedURL(nil))
        XCTAssertFalse(UpdateConfiguration.isValidFeedURL(""))
        XCTAssertFalse(UpdateConfiguration.isValidFeedURL("   "))
        XCTAssertFalse(UpdateConfiguration.isValidFeedURL("http://example.com/appcast.xml"))
        XCTAssertFalse(UpdateConfiguration.isValidFeedURL("not a url"))
    }

    func testRejectsEmptyPlaceholderOrInvalidPublicKey() {
        XCTAssertFalse(UpdateConfiguration.isValidPublicEDKey(nil))
        XCTAssertFalse(UpdateConfiguration.isValidPublicEDKey(""))
        XCTAssertFalse(UpdateConfiguration.isValidPublicEDKey("   "))
        XCTAssertFalse(UpdateConfiguration.isValidPublicEDKey("$(SPARKLE_PUBLIC_ED_KEY)"))
        XCTAssertFalse(UpdateConfiguration.isValidPublicEDKey("not-a-key"))
        XCTAssertFalse(UpdateConfiguration.isValidPublicEDKey("c2hvcnQ="))
    }

    func testAcceptsThirtyTwoByteBase64PublicKey() {
        XCTAssertTrue(
            UpdateConfiguration.isValidPublicEDKey("pfIShU4dEXqPd5ObYNfDBiQWcXozk7estwzTnF9BamQ=")
        )
        XCTAssertTrue(
            UpdateConfiguration.isValidPublicEDKey("  pfIShU4dEXqPd5ObYNfDBiQWcXozk7estwzTnF9BamQ=  ")
        )
    }

    func testUpdaterStartsOnlyWhenFeedAndKeyAreValid() {
        let key = "pfIShU4dEXqPd5ObYNfDBiQWcXozk7estwzTnF9BamQ="
        XCTAssertTrue(
            UpdateConfiguration.shouldStartUpdater(
                feedURL: UpdateConfiguration.feedURLString,
                publicEDKey: key
            )
        )
        XCTAssertFalse(
            UpdateConfiguration.shouldStartUpdater(
                feedURL: UpdateConfiguration.feedURLString,
                publicEDKey: ""
            )
        )
        XCTAssertFalse(
            UpdateConfiguration.shouldStartUpdater(
                feedURL: "http://example.com/appcast.xml",
                publicEDKey: key
            )
        )
    }

    func testUpdateAvailableLabel() {
        XCTAssertEqual(UpdateConfiguration.updateAvailableLabel(version: nil), "Update available")
        XCTAssertEqual(UpdateConfiguration.updateAvailableLabel(version: "  "), "Update available")
        XCTAssertEqual(
            UpdateConfiguration.updateAvailableLabel(version: "1.3.0"),
            "Update available: 1.3.0"
        )
        assertNoDash(UpdateConfiguration.updateAvailableLabel(version: "1.3.0"))
    }

    private func assertNoDash(_ text: String) {
        XCTAssertFalse(text.contains("\u{2014}"))
        XCTAssertFalse(text.contains("\u{2013}"))
    }
}
