import Foundation

/// Dashboard page matching for cursor.com and grok.com.
///
/// The first load uses `entryURL` (`cursor.com/dashboard?tab=usage`) so an
/// existing cursor.com session can hand off to grok.com. After a real
/// dashboard load, later refreshes prefer that resolved URL, usually
/// `preferredUsageURL`, and skip the accounts.spacexsi.com cookie-chain hop.
/// Sign-out clears the remembered URL and the next load uses `entryURL` again.
/// Both hosts count as dashboards once the path contains "dashboard".
public enum DashboardURL {
    public static let entryURL = URL(string: "https://cursor.com/dashboard?tab=usage")!
    public static let preferredUsageURL = URL(string: "https://grok.com/dashboard/usage")!
    public static let cookieChainGraceSeconds: TimeInterval = 4.5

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

    /// Cookie-chain and the accounts.spacexsi.com SSO host are intermediate hops.
    public static func isCookieChainURL(_ url: URL) -> Bool {
        if url.path.lowercased().contains("cookie-chain") { return true }
        let host = url.host?.lowercased() ?? ""
        return host == "accounts.spacexsi.com" || host.hasSuffix(".accounts.spacexsi.com")
    }

    public static func isSignInURL(_ url: URL) -> Bool {
        let path = url.path.lowercased()
        if path.contains("/login") || path.contains("/sign-in") || path.contains("/signin") || path.contains("sign_in") {
            return true
        }
        let host = url.host?.lowercased() ?? ""
        return host == "authenticator.cursor.sh" || host.hasSuffix(".authenticator.cursor.sh")
    }

    /// An SSO hop is not the finished dashboard. Cookie-chain always counts.
    /// Other auth hosts count only while the document is still empty.
    public static func isIntermediateHop(_ url: URL, domLength: Int) -> Bool {
        if isCookieChainURL(url) { return true }
        guard domLength == 0, !isDashboard(url), !isSignInURL(url) else { return false }
        let host = url.host?.lowercased() ?? ""
        return host.contains("spacexsi.com") || host.contains("auth") || host.contains("sso")
    }

    /// Remembered dashboard, or `entryURL` when nothing usable is stored.
    public static func loadURL(remembered: URL?) -> URL {
        guard let remembered, let clean = rememberableDashboardURL(remembered) else {
            return entryURL
        }
        return clean
    }

    /// Dashboard URL worth storing. Query and fragment are dropped.
    /// Cookie-chain and sign-in pages are not stored.
    public static func rememberableDashboardURL(_ url: URL) -> URL? {
        guard var components = URLComponents(url: url, resolvingAgainstBaseURL: false) else { return nil }
        components.query = nil
        components.fragment = nil
        guard let clean = components.url else { return nil }
        guard isDashboard(clean), !isCookieChainURL(clean), !isSignInURL(clean) else { return nil }
        return clean
    }

    /// Sign-out drops the remembered page, so the next load is `entryURL`.
    public static func urlAfterSignOut() -> URL {
        entryURL
    }

    /// A direct grok.com load that lands on sign-in should retry through `entryURL` once.
    public static func shouldFallbackToEntry(pageURL: URL, attemptedDirect: Bool, alreadyFellBack: Bool) -> Bool {
        attemptedDirect && !alreadyFellBack && isSignInURL(pageURL)
    }

    /// Where to go when a cookie-chain hop is still an empty document.
    /// An allowed `dest` wins. A cookie-chain page with no allowed dest uses
    /// `preferredUsageURL`. Other empty auth hops wait unless `dest` is allowed.
    public static func navigationAfterCookieChain(pageURL: URL?, domLength: Int, destination: URL?) -> URL? {
        guard domLength == 0, let pageURL else { return nil }
        let chain = isCookieChainURL(pageURL)
        guard chain || isIntermediateHop(pageURL, domLength: domLength) else { return nil }
        if let destination, isDashboard(destination), !isCookieChainURL(destination) {
            return destination
        }
        return chain ? preferredUsageURL : nil
    }

    /// `dest` from `/api/cookie-chain` when it is an allowed dashboard URL.
    public static func cookieChainDestination(in data: Data) -> URL? {
        guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return nil
        }
        for key in ["dest", "destination"] {
            if let url = dashboardDestination(object[key]) {
                return url
            }
        }
        return nil
    }

    private static func dashboardDestination(_ value: Any?) -> URL? {
        if let text = value as? String {
            return allowedDestination(text)
        }
        guard let object = value as? [String: Any] else { return nil }
        for key in ["url", "href"] {
            if let text = object[key] as? String, let url = allowedDestination(text) {
                return url
            }
        }
        return nil
    }

    private static func allowedDestination(_ text: String) -> URL? {
        guard let url = URL(string: text), isDashboard(url), !isCookieChainURL(url) else { return nil }
        return url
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
        let merged = pending?.merging(latest: parsed) ?? parsed
        guard DashboardURL.canSettle(pageURL: pageURL, payloadPath: payloadPath) else {
            pending = merged
            return .hold
        }
        pending = nil
        return .settle(merged)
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
