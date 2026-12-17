import Foundation

public struct UsageSnapshot: Codable, Equatable, Sendable {
    public let recordedAt: Date
    public let usagePercent: Double

    public init(recordedAt: Date, usagePercent: Double) {
        self.recordedAt = recordedAt
        self.usagePercent = usagePercent
    }
}
