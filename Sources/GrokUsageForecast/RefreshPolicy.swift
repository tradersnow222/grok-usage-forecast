import Foundation

// KISS: pure decisions the app uses for refresh, reconnect, and widget placement.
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
}

public enum WidgetPlacement {
    public static func origin(
        savedX: Double?,
        savedY: Double?,
        width: Double,
        height: Double,
        visibleX: Double,
        visibleY: Double,
        visibleWidth: Double,
        visibleHeight: Double,
        margin: Double = 24
    ) -> (x: Double, y: Double) {
        let defaultX = visibleX + visibleWidth - width - margin
        let defaultY = visibleY + visibleHeight - height - margin
        var x = savedX ?? defaultX
        var y = savedY ?? defaultY
        let minX = visibleX
        let minY = visibleY
        let maxX = visibleX + max(0, visibleWidth - width)
        let maxY = visibleY + max(0, visibleHeight - height)
        x = min(max(x, minX), maxX)
        y = min(max(y, minY), maxY)
        return (x, y)
    }
}
