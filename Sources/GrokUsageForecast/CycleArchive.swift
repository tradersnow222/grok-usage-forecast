import Foundation

public struct CycleArchive: Codable, Equatable, Sendable {
    public let start: Date
    public let reset: Date
    public let finalUsagePercent: Double
    public let dailyBurnPercent: Double

    public init(start: Date, reset: Date, finalUsagePercent: Double, dailyBurnPercent: Double) {
        self.start = start
        self.reset = reset
        self.finalUsagePercent = finalUsagePercent
        self.dailyBurnPercent = dailyBurnPercent
    }

    public static func completed(start: Date, reset: Date, finalUsagePercent: Double) -> CycleArchive {
        let days = max(reset.timeIntervalSince(start) / 86_400, 1.0 / 24.0)
        let burn = finalUsagePercent / days
        let daily = burn.isFinite && burn >= 0 ? burn : 0
        return CycleArchive(
            start: start,
            reset: reset,
            finalUsagePercent: finalUsagePercent,
            dailyBurnPercent: daily
        )
    }
}

public enum SnapshotHistory {
    /// Archives `previous` when the window changes, then keeps samples for `cycle`.
    public static func transition(
        snapshots: [UsageSnapshot],
        archives: [CycleArchive],
        from previous: CycleWindow?,
        to cycle: CycleWindow,
        appending snapshot: UsageSnapshot
    ) -> (snapshots: [UsageSnapshot], archives: [CycleArchive]) {
        var archives = archives
        if let previous, previous != cycle, SavedCycleRestore.shouldArchive(previous: previous, next: cycle) {
            archives = archiving(snapshots, into: archives, cycle: previous)
        }
        var kept = snapshots.filter { $0.recordedAt >= cycle.start && $0.recordedAt <= cycle.reset }
        kept.append(snapshot)
        kept = CurrentCycleSamples.droppingResetCliff(kept)
        return (kept, archives)
    }

    private static func archiving(
        _ snapshots: [UsageSnapshot],
        into archives: [CycleArchive],
        cycle: CycleWindow
    ) -> [CycleArchive] {
        if archives.contains(where: { $0.start == cycle.start && $0.reset == cycle.reset }) {
            return archives
        }
        let samples = snapshots.filter { $0.recordedAt >= cycle.start && $0.recordedAt <= cycle.reset }
        guard let last = samples.max(by: { $0.recordedAt < $1.recordedAt }) else {
            return archives
        }
        var archives = archives
        archives.append(
            .completed(start: cycle.start, reset: cycle.reset, finalUsagePercent: last.usagePercent)
        )
        return archives
    }
}
