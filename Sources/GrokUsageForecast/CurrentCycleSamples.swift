import Foundation

/// Samples that belong to the active usage cycle.
/// Drops readings from before `cycle.start` and readings before a reset cliff.
public enum CurrentCycleSamples {
    /// A drop this large is a weekly rollover, not in-cycle noise.
    public static let cliffDropPercent: Double = 20

    /// Current-cycle samples, oldest first.
    public static func trimmed(
        _ snapshots: [UsageSnapshot],
        cycle: CycleWindow,
        now: Date
    ) -> [UsageSnapshot] {
        let inCycle = snapshots
            .filter { $0.recordedAt >= cycle.start && $0.recordedAt <= cycle.reset && $0.recordedAt <= now }
            .sorted { $0.recordedAt < $1.recordedAt }
        return droppingResetCliff(inCycle)
    }

    /// Keeps samples from the last sharp downward rollover onward.
    public static func droppingResetCliff(_ snapshots: [UsageSnapshot]) -> [UsageSnapshot] {
        let samples = snapshots.sorted { $0.recordedAt < $1.recordedAt }
        guard samples.count >= 2 else { return samples }
        var startIndex = 0
        for index in 1..<samples.count {
            let drop = samples[index - 1].usagePercent - samples[index].usagePercent
            if drop.isFinite, drop >= cliffDropPercent {
                startIndex = index
            }
        }
        return Array(samples[startIndex...])
    }
}
