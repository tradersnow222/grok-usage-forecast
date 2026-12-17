import Foundation

/// Dashboard page matching for cursor.com and grok.com.
///
/// The web view loads `entryURL` (`cursor.com/dashboard?tab=usage`). That page
/// redirects to `grok.com/dashboard/usage`. Keeping the cursor.com entry URL
/// preserves cookies already stored for cursor.com. Loading grok.com directly
/// would skip that handoff. Both hosts count as dashboards once the path
/// contains "dashboard".
public enum DashboardURL {
    public static let entryURL = URL(string: "https://cursor.com/dashboard?tab=usage")!

    public static func isDashboardHost(_ host: String) -> Bool {
        let host = host.lowercased()
        return host == "grok.com" || host.hasSuffix(".grok.com")
            || host == "cursor.com" || host.hasSuffix(".cursor.com")
    }

    public static func isDashboard(_ url: URL) -> Bool {
        guard let host = url.host else { return false }
        return isDashboardHost(host) && url.path.lowercased().contains("dashboard")
    }

    /// A parsed payload may settle when the page is already a dashboard, or when
    /// a usage or billing response arrives on a grok.com or cursor.com host.
    public static func canSettle(pageURL: URL?, payloadPath: String) -> Bool {
        guard let url = pageURL, let host = url.host, isDashboardHost(host) else { return false }
        if url.path.lowercased().contains("dashboard") { return true }
        let path = payloadPath.lowercased()
        return path.contains("usage") || path.contains("billing")
    }

    public static func isUsageAPI(_ path: String) -> Bool {
        let path = path.lowercased()
        return path.contains("/dashboard/api/dashboard/") && path.contains("usage")
    }
}

/// Holds a parsed dashboard until the web view URL is a dashboard page.
///
/// A payload that arrives before `didFinish` (redirect or SPA navigation) stays
/// here. `replayIfReady` applies it on `didFinish` and on later poll ticks.
public struct HeldUsageParse: Equatable, Sendable {
    public private(set) var pending: ParsedDashboard?

    public init() {}

    public enum Decision: Equatable, Sendable {
        case waiting
        case hold
        case settle(ParsedDashboard)
    }

    public mutating func receive(parsed: ParsedDashboard?, pageURL: URL?, payloadPath: String) -> Decision {
        guard let parsed else { return .waiting }
        guard DashboardURL.canSettle(pageURL: pageURL, payloadPath: payloadPath) else {
            pending = parsed
            return .hold
        }
        pending = nil
        return .settle(parsed)
    }

    public mutating func replayIfReady(pageURL: URL?) -> ParsedDashboard? {
        guard let pending else { return nil }
        guard DashboardURL.canSettle(pageURL: pageURL, payloadPath: "") else { return nil }
        self.pending = nil
        return pending
    }

    public mutating func clear() {
        pending = nil
    }
}
