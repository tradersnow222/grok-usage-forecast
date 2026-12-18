import XCTest
import GrokUsageForecast

final class WelcomeCopyTests: XCTestCase {
    func testSignedOutWelcomeCopy() {
        XCTAssertEqual(WelcomeCopy.title, "Track your Grok usage")
        XCTAssertEqual(
            WelcomeCopy.subtitle,
            "See weekly burn pace and run-out time right from your menu bar."
        )
        XCTAssertEqual(WelcomeCopy.signInTitle, "Sign In to Grok")
        XCTAssertEqual(WelcomeCopy.syncingUsage, "Syncing usage...")
        XCTAssertEqual(
            WelcomeCopy.bullets.map(\.symbol),
            ["lock.shield", "hand.raised", "person.crop.circle.badge.checkmark"]
        )
        XCTAssertEqual(
            WelcomeCopy.bullets.map(\.text),
            [
                "100% on-device (no servers, no telemetry)",
                "Zero Keychain prompts or Full Disk Access",
                "Isolated local sign-in session"
            ]
        )
        let copy = [
            WelcomeCopy.title,
            WelcomeCopy.subtitle,
            WelcomeCopy.signInTitle,
            WelcomeCopy.syncingUsage
        ] + WelcomeCopy.bullets.map(\.text)
        assertNoDash(copy.joined(separator: "\n"))
    }

    func testSignedOutMenuBarSymbol() {
        XCTAssertEqual(MenuBarCopy.signedOutSymbol, "gauge.with.dots.needle.33percent")
        XCTAssertFalse(MenuBarCopy.signedOutSymbol.isEmpty)
        assertNoDash(MenuBarCopy.signedOutSymbol)
    }

    private func assertNoDash(_ text: String) {
        XCTAssertFalse(text.contains("—"))
        XCTAssertFalse(text.contains("–"))
    }
}
