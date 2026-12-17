import Foundation

public struct ParsedDashboard: Equatable, Sendable {
    public let usagePercent: Double
    public let cycleStart: Date?
    public let cycleReset: Date?

    public init(usagePercent: Double, cycleStart: Date?, cycleReset: Date?) {
        self.usagePercent = usagePercent
        self.cycleStart = cycleStart
        self.cycleReset = cycleReset
    }
}
