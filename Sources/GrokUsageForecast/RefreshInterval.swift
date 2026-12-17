import Foundation

public enum RefreshInterval: Int, Codable, CaseIterable, Equatable, Sendable {
    case oneMinute = 60
    case twoMinutes = 120
    case fiveMinutes = 300
    case fifteenMinutes = 900

    public var seconds: TimeInterval { TimeInterval(rawValue) }

    // Default refresh interval used by callers is 300 seconds.
    public static let `default` = RefreshInterval.fiveMinutes
}
