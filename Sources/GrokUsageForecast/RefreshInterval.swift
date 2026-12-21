import Foundation

// User rule: simplicity first. Refresh is automatic at the fastest safe cadence.
public enum RefreshInterval: Int, Codable, Equatable, Sendable {
    case thirtySeconds = 30

    public var seconds: TimeInterval { TimeInterval(rawValue) }

    /// Automatic refresh cadence used by callers is 30 seconds.
    public static let `default` = RefreshInterval.thirtySeconds

    /// Legacy saved intervals from earlier versions are ignored.
    public static func automaticCadence(storedRawValue: Int?) -> RefreshInterval {
        _ = storedRawValue
        return .default
    }
}
