import Foundation

// User rule: pure update configuration stays out of the app target so swift test can cover it.
public enum UpdateConfiguration {
    public static let feedURLString =
        "https://raw.githubusercontent.com/tradersnow222/grok-usage-forecast/main/appcast.xml"

    public static func shouldStartUpdater(feedURL: String?, publicEDKey: String?) -> Bool {
        isValidFeedURL(feedURL) && isValidPublicEDKey(publicEDKey)
    }

    public static func isValidFeedURL(_ value: String?) -> Bool {
        guard let raw = trimmed(value), !raw.isEmpty else { return false }
        guard let url = URL(string: raw) else { return false }
        guard url.scheme?.lowercased() == "https" else { return false }
        guard let host = url.host, !host.isEmpty else { return false }
        return true
    }

    /// Sparkle EdDSA public keys are 32 raw bytes, encoded as standard base64.
    public static func isValidPublicEDKey(_ value: String?) -> Bool {
        guard let raw = trimmed(value), !raw.isEmpty else { return false }
        guard !raw.contains("$(") else { return false }
        guard let data = Data(base64Encoded: raw), data.count == 32 else { return false }
        return true
    }

    public static func updateAvailableLabel(version: String?) -> String {
        let trimmedVersion = trimmed(version) ?? ""
        if trimmedVersion.isEmpty {
            return "Update available"
        }
        return "Update available: \(trimmedVersion)"
    }

    private static func trimmed(_ value: String?) -> String? {
        value?.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
