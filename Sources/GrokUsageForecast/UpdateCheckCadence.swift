import Foundation

// User rule: pure update cadence stays out of the app target so swift test can cover it.
public enum UpdateCheckCadence {
    /// App-driven background checks run every 15 minutes.
    /// Sparkle 2 clamps SUScheduledCheckInterval to a 1 hour minimum, so the app timer covers the shorter cadence.
    public static let fifteenMinuteInterval: TimeInterval = 900

    /// Sparkle 2 release builds clamp scheduled checks to this minimum.
    public static let sparkleMinimumScheduledInterval: TimeInterval = 3600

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

    /// Decide whether a 15 minute background check may fire.
    public static func shouldStartBackgroundCheck(
        automaticallyChecksForUpdates: Bool,
        canCheckForUpdates: Bool,
        sessionInProgress: Bool,
        checkInFlight: Bool,
        lastCheckDate: Date?,
        now: Date,
        interval: TimeInterval = fifteenMinuteInterval
    ) -> Bool {
        guard automaticallyChecksForUpdates else { return false }
        guard canCheckForUpdates else { return false }
        guard !sessionInProgress else { return false }
        guard !checkInFlight else { return false }
        return isBackgroundCheckDue(
            lastCheckDate: lastCheckDate,
            now: now,
            interval: interval,
            isEnabled: true
        )
    }

    /// Prefer the later of Sparkle's last check and the app's last attempt so back-to-back triggers stay gated.
    public static func latestCheckDate(_ first: Date?, _ second: Date?) -> Date? {
        switch (first, second) {
        case let (left?, right?):
            return max(left, right)
        case let (left?, nil):
            return left
        case let (nil, right?):
            return right
        case (nil, nil):
            return nil
        }
    }
}
