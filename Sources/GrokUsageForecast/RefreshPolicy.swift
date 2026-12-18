import Foundation

// KISS: pure decisions the app uses for refresh and reconnect.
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
