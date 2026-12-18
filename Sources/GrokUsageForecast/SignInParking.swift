import Foundation

// KISS: pure gate for the off-screen sign-in window. AppKit ordering stays in the app.
public enum SignInParking: Equatable, Sendable {
    case skip
    case parkOffscreen

    /// Visible sign-in stays put. A second park, or a missing web view, does nothing.
    public static func decision(isPresenting: Bool, isParked: Bool, hasWebView: Bool) -> SignInParking {
        if isPresenting || isParked || !hasWebView {
            return .skip
        }
        return .parkOffscreen
    }
}
