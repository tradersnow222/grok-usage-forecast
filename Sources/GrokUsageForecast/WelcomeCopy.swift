import Foundation

// User rule: pure display copy stays out of the view. Files stay under 300 lines.
public struct WelcomeBullet: Equatable, Sendable {
    public let symbol: String
    public let text: String

    public init(symbol: String, text: String) {
        self.symbol = symbol
        self.text = text
    }
}

/// Signed-out welcome card and the first-snapshot status line.
public enum WelcomeCopy {
    public static let title = "Track your Grok usage"
    public static let subtitle = "See weekly burn pace and run-out time right from your menu bar."
    public static let signInTitle = "Sign In to Grok"
    public static let syncingUsage = "Syncing usage..."

    public static let bullets: [WelcomeBullet] = [
        WelcomeBullet(symbol: "lock.shield", text: "100% on-device (no servers, no telemetry)"),
        WelcomeBullet(symbol: "hand.raised", text: "Zero Keychain prompts or Full Disk Access"),
        WelcomeBullet(
            symbol: "person.crop.circle.badge.checkmark",
            text: "Isolated local sign-in session"
        )
    ]
}
