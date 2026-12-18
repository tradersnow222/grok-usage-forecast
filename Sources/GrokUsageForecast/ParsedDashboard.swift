import Foundation

/// Weekly usage resets outrank a short rolling window, which outranks a monthly billing end.
public enum ResetRank: Int, Comparable, Sendable {
    case none = 0
    case monthly = 1
    case shortWindow = 2
    case weekly = 3

    public static func < (lhs: ResetRank, rhs: ResetRank) -> Bool {
        lhs.rawValue < rhs.rawValue
    }
}

public struct ParsedDashboard: Equatable, Sendable {
    public let usagePercent: Double
    public let cycleStart: Date?
    public let cycleReset: Date?
    public let resetRank: ResetRank

    public init(
        usagePercent: Double,
        cycleStart: Date?,
        cycleReset: Date?,
        resetRank: ResetRank = .none
    ) {
        self.usagePercent = usagePercent
        self.cycleStart = cycleStart
        self.cycleReset = cycleReset
        self.resetRank = resetRank
    }

    /// Newest usage percent, higher-priority reset. A monthly billing end never replaces a weekly reset.
    public func merging(latest: ParsedDashboard) -> ParsedDashboard {
        let chosen = preferredReset(over: latest)
        let start = startDate(chosen: chosen, latest: latest)
        let rank = chosen.cycleReset == nil ? max(resetRank, latest.resetRank) : chosen.resetRank
        return ParsedDashboard(
            usagePercent: latest.usagePercent,
            cycleStart: start,
            cycleReset: chosen.cycleReset ?? latest.cycleReset ?? cycleReset,
            resetRank: rank
        )
    }

    private func preferredReset(over latest: ParsedDashboard) -> ParsedDashboard {
        if latest.resetRank > resetRank { return latest }
        if resetRank > latest.resetRank { return self }
        guard let latestReset = latest.cycleReset else { return self }
        guard let current = cycleReset else { return latest }
        if Self.isDateOnly(current), !Self.isDateOnly(latestReset) { return latest }
        return self
    }

    private func startDate(chosen: ParsedDashboard, latest: ParsedDashboard) -> Date? {
        if chosen.resetRank >= .shortWindow {
            return chosen.cycleStart
        }
        return chosen.cycleStart ?? latest.cycleStart ?? cycleStart
    }

    /// DOM ranges are midnight. A timestamp such as 6:09 AM is the real reset.
    private static func isDateOnly(_ date: Date) -> Bool {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0) ?? .current
        let parts = calendar.dateComponents([.hour, .minute, .second], from: date)
        return parts.hour == 0 && parts.minute == 0 && parts.second == 0
    }
}
