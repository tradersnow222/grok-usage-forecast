import Foundation

// User rule: pure update cadence stays out of the app target so swift test can cover it.
public enum UpdateCheckCadence {
    public static let hourlyInterval: TimeInterval = 3600

    public static func isBackgroundCheckDue(
        lastCheckDate: Date?,
        now: Date,
        interval: TimeInterval,
        isEnabled: Bool
    ) -> Bool {
        guard isEnabled else { return false }
        guard interval > 0 else { return false }
        guard let lastCheckDate else { return true }
        let elapsed = now.timeIntervalSince(lastCheckDate)
        // Clock skew can put lastCheckDate in the future. Treat that as due so checks do not stall.
        if elapsed < 0 { return true }
        return elapsed >= interval
    }
}
