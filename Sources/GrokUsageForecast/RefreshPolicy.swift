import Foundation

// KISS: pure decisions the app uses for refresh and reconnect.
public enum HTMLShellLoad: Equatable, Sendable {
    /// Load the SPA shell with no conditional validators.
    case fetch
    /// A shell 304 is not unchanged usage. Load again so the live usage fetch runs.
    case reloadForLiveUsage
    /// A second shell 304 is a failed load, not an unchanged usage snapshot.
    case failed
}

public enum RefreshPolicy {
    /// The SPA HTML shell never sends conditional validators.
    /// Scheduled, wake, reconnect, and manual refreshes all load the page
    /// so the live usage fetch runs. Stored ETag and Last-Modified values are ignored.
    public static func spaShellConditionalHeaders(eTag: String?, lastModified: String?) -> [String: String] {
        _ = (eTag, lastModified)
        return [:]
    }

    public static func conditionalValidators(
        forecastLoaded: Bool,
        isManual: Bool,
        eTag: String?,
        lastModified: String?
    ) -> (eTag: String?, lastModified: String?) {
        _ = (forecastLoaded, isManual, eTag, lastModified)
        return (nil, nil)
    }

    /// An HTML shell HTTP 304 is never treated as "usage unchanged".
    public static func acceptsNotModified(forecastLoaded: Bool) -> Bool {
        _ = forecastLoaded
        return false
    }

    public static func htmlShellLoad(statusCode: Int, didReloadAfterNotModified: Bool) -> HTMLShellLoad {
        guard statusCode == 304 else { return .fetch }
        if didReloadAfterNotModified { return .failed }
        return .reloadForLiveUsage
    }
}

public enum NetworkRefreshGate {
    public static func shouldRefresh(previousSatisfied: Bool?, nowSatisfied: Bool) -> Bool {
        previousSatisfied == false && nowSatisfied
    }

    /// Reconnect must not skip 429/5xx backoff or a sleep/lock pause.
    public static func shouldRefreshOnReconnect(
        previousSatisfied: Bool?,
        nowSatisfied: Bool,
        phase: RefreshMachine.Phase
    ) -> Bool {
        guard shouldRefresh(previousSatisfied: previousSatisfied, nowSatisfied: nowSatisfied) else {
            return false
        }
        if case .scheduled = phase {
            return true
        }
        return false
    }
}
