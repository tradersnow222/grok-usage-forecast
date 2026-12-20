import Foundation

public enum RefreshInterval: Int, Codable, CaseIterable, Equatable, Sendable {
    case thirtySeconds = 30
    case oneMinute = 60
    case twoMinutes = 120
    case fiveMinutes = 300
    case fifteenMinutes = 900

    public var seconds: TimeInterval { TimeInterval(rawValue) }

    public var segmentTitle: String {
        switch self {
        case .thirtySeconds:
            return "30s"
        case .oneMinute:
            return "1m"
        case .twoMinutes:
            return "2m"
        case .fiveMinutes:
            return "5m"
        case .fifteenMinutes:
            return "15m"
        }
    }

    // Default refresh interval used by callers is 60 seconds.
    public static let `default` = RefreshInterval.oneMinute
}
