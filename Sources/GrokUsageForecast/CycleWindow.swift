import Foundation

public struct CycleWindow: Codable, Equatable, Sendable {
    public let start: Date
    public let reset: Date

    public init(start: Date, reset: Date) {
        self.start = start
        self.reset = reset
    }

    /// A real billing window, or a weekly reset that falls within the next 7 days.
    /// Missing dates stay nil. This does not invent a UTC calendar month.
    /// User rule: correctness over a guessed window.
    public static func resolve(start: Date?, reset: Date?, now: Date) -> CycleWindow? {
        if let start, let reset, reset > start {
            return CycleWindow(start: start, reset: reset)
        }
        guard start == nil, let reset else { return nil }
        let week: TimeInterval = 7 * 86_400
        let untilReset = reset.timeIntervalSince(now)
        guard untilReset > 0, untilReset <= week else { return nil }
        let weekStart = reset.addingTimeInterval(-week)
        guard reset > weekStart else { return nil }
        return CycleWindow(start: weekStart, reset: reset)
    }
}
