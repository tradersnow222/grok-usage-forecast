import Foundation

public struct CycleWindow: Codable, Equatable, Sendable {
    public let start: Date
    public let reset: Date

    /// Inferred length of a weekly usage window.
    public static let weeklyLength: TimeInterval = 7 * 86_400
    /// A window this short is weekly. One day of slack covers a 6:09 AM reset.
    public static let weeklyCutoff: TimeInterval = 8 * 86_400

    public init(start: Date, reset: Date) {
        self.start = start
        self.reset = reset
    }

    public static func isWeekly(_ window: CycleWindow) -> Bool {
        let span = window.reset.timeIntervalSince(window.start)
        return span > 0 && span <= weeklyCutoff
    }

    /// Both billing dates are used as given when they describe the same kind of window.
    /// A weekly reset within 8 days drops a 28-31 day monthly start.
    /// A single future reset within 8 days is a 7-day weekly window.
    /// A single future reset within 31 days is a rolling month that ends on that reset.
    /// Missing dates stay nil. A reset further than 31 days stays nil.
    /// This does not invent a UTC calendar month end.
    public static func resolve(start: Date?, reset: Date?, now: Date) -> CycleWindow? {
        if let reset, reset <= now { return nil }
        if let start, let reset, reset > start {
            let span = reset.timeIntervalSince(start)
            let untilReset = reset.timeIntervalSince(now)
            if span > weeklyCutoff, untilReset > 0, untilReset <= weeklyCutoff {
                return weeklyWindow(endingAt: reset)
            }
            return CycleWindow(start: start, reset: reset)
        }
        guard start == nil, let reset else { return nil }
        let untilReset = reset.timeIntervalSince(now)
        guard untilReset > 0 else { return nil }
        if untilReset <= weeklyCutoff {
            return weeklyWindow(endingAt: reset)
        }
        let month: TimeInterval = 31 * 86_400
        guard untilReset <= month else { return nil }
        let monthStart = reset.addingTimeInterval(-month)
        guard monthStart <= now, reset > monthStart else { return nil }
        return CycleWindow(start: monthStart, reset: reset)
    }

    private static func weeklyWindow(endingAt reset: Date) -> CycleWindow? {
        let start = reset.addingTimeInterval(-weeklyLength)
        guard reset > start else { return nil }
        return CycleWindow(start: start, reset: reset)
    }
}
