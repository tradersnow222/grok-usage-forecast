import Foundation

public struct CycleWindow: Codable, Equatable, Sendable {
    public let start: Date
    public let reset: Date

    public init(start: Date, reset: Date) {
        self.start = start
        self.reset = reset
    }

    /// Both billing dates are used as given.
    /// A single future reset within 7 days is a weekly window.
    /// A single future reset within 31 days is a rolling month that ends on that reset.
    /// Missing dates stay nil. A reset further than 31 days stays nil.
    /// This does not invent a UTC calendar month end.
    /// User rule: correctness over a guessed window.
    public static func resolve(start: Date?, reset: Date?, now: Date) -> CycleWindow? {
        if let start, let reset, reset > start {
            return CycleWindow(start: start, reset: reset)
        }
        guard start == nil, let reset else { return nil }
        let untilReset = reset.timeIntervalSince(now)
        guard untilReset > 0 else { return nil }
        let week: TimeInterval = 7 * 86_400
        if untilReset <= week {
            let weekStart = reset.addingTimeInterval(-week)
            guard reset > weekStart else { return nil }
            return CycleWindow(start: weekStart, reset: reset)
        }
        let month: TimeInterval = 31 * 86_400
        guard untilReset <= month else { return nil }
        let monthStart = reset.addingTimeInterval(-month)
        guard monthStart <= now, reset > monthStart else { return nil }
        return CycleWindow(start: monthStart, reset: reset)
    }
}
