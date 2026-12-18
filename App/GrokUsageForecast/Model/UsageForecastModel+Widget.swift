import Foundation
import GrokUsageForecast
#if canImport(WidgetKit)
import WidgetKit
#endif

extension UsageForecastModel {
    var usagePercentValue: Double? {
        guard isSignedIn else { return nil }
        if let forecast {
            return forecast.usagePercent
        }
        return latestUsagePercent
    }

    var latestUsagePercent: Double? {
        snapshots.max(by: { $0.recordedAt < $1.recordedAt })?.usagePercent
    }

    /// Countdown when the cycle is known. Unknown cycles stay on the syncing copy.
    var resetLine: String {
        guard cycle != nil, let text = forecast?.resetCountdownText, !text.isEmpty else {
            return "Syncing reset window..."
        }
        return text
    }

    /// One writer. Publishes engine outputs. A nil cycle keeps percent left and drops the countdown.
    func publishWidgetSnapshot(now: Date) {
        let known = cycle != nil && forecast != nil
        let usage = forecast?.usagePercent ?? (cycle == nil ? latestUsagePercent : nil)
        let snapshot = WidgetForecastSnapshot.assembled(
            isSignedIn: isSignedIn,
            usagePercent: usage,
            projectedEndPercent: forecast?.projectedPercentAtReset,
            band: forecast?.band,
            runOutText: forecast?.runOutAt == nil ? nil : forecast?.heroTitle,
            resetText: known ? forecast?.resetCountdownText : nil,
            cycleKnown: known,
            sparkline: sparkSamples.map(\.percent),
            updatedAt: isSignedIn ? lastUpdated : nil,
            now: now,
            reset: cycle?.reset,
            confidence: known ? forecast?.confidence.rawValue : nil,
            lowerBoundPercent: known ? forecast?.lowerBoundPercent : nil,
            upperBoundPercent: known ? forecast?.upperBoundPercent : nil,
            percentLeft: known ? forecast?.percentLeft : nil,
            safeDailyPacePercent: known ? forecast?.safeDailyPacePercent : nil,
            dailyBurnPercent: known ? forecast?.dailyBurnPercent : nil,
            burnReady: known && (forecast?.burnReady ?? false),
            burnRateMode: burnRateMode.rawValue
        )
        do {
            try WidgetSnapshotStore.writeDefault(snapshot)
            reloadWidgetTimelines()
        } catch {
            logger.error("Could not write the widget snapshot")
        }
    }

    private func reloadWidgetTimelines() {
        #if canImport(WidgetKit)
        WidgetCenter.shared.reloadAllTimelines()
        #endif
    }
}
