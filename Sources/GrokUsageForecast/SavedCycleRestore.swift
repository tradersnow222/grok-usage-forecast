import Foundation

/// Decides whether a saved cycle may be restored on launch.
/// Cycles saved by v1.0.0 were never marked verified and may be the fabricated UTC month end.
public enum SavedCycleRestore {
    public static func restored(
        verified: Bool,
        start: Date?,
        reset: Date?,
        now: Date
    ) -> CycleWindow? {
        guard verified else { return nil }
        guard let window = CycleWindow.resolve(start: start, reset: reset, now: now) else { return nil }
        // A cycle that already reset is stale. Wait for the next live parse.
        guard window.reset > now else { return nil }
        return window
    }
}
