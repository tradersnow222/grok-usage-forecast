import Foundation

/// Decides whether a saved cycle may be restored on launch.
/// Cycles saved by v1.0.0 were never marked verified and may be the fabricated UTC month end.
/// A saved 28-31 day billing end must not hide a live 7-day usage reset.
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

    /// Live weekly usage replaces a saved monthly billing window. A monthly payload does not replace a weekly one.
    /// An in-memory weekly cycle that has already reset does not hide the live window.
    public static func preferred(saved: CycleWindow?, live: CycleWindow, now: Date) -> CycleWindow {
        guard let saved, saved.reset > now else { return live }
        if CycleWindow.isWeekly(live), !CycleWindow.isWeekly(saved) {
            return live
        }
        if CycleWindow.isWeekly(saved), !CycleWindow.isWeekly(live) {
            return saved
        }
        return live
    }

    /// Replacing a long billing window with the real weekly cycle is a correction, not a finished cycle.
    public static func shouldArchive(previous: CycleWindow, next: CycleWindow) -> Bool {
        if CycleWindow.isWeekly(next), !CycleWindow.isWeekly(previous) {
            return false
        }
        return true
    }
}
