import Foundation

// KISS: pure decisions the app uses for refresh, reconnect, and widget placement.
public enum RefreshPolicy {
    public static func conditionalValidators(
        forecastLoaded: Bool,
        isManual: Bool,
        eTag: String?,
        lastModified: String?
    ) -> (eTag: String?, lastModified: String?) {
        guard forecastLoaded, !isManual else { return (nil, nil) }
        let tag = (eTag?.isEmpty == false) ? eTag : nil
        let modified = (lastModified?.isEmpty == false) ? lastModified : nil
        return (tag, modified)
    }

    /// A 304 is only a no-op once a forecast is already on screen.
    public static func acceptsNotModified(forecastLoaded: Bool) -> Bool {
        forecastLoaded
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
