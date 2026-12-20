import Foundation
import GrokUsageForecast
#if canImport(WidgetKit)
import WidgetKit
#endif

extension UsageForecastModel {
    var usagePercentValue: Double? {
        guard isSignedIn else { return nil }
        return ForecastDisplay.visibleUsagePercent(
            forecastPercent: forecast?.usagePercent,
            cycleReset: cycle?.reset,
            now: Date()
        )
    }

    /// Countdown when the cycle is known. Unknown cycles stay on the syncing copy.
    var resetLine: String {
        guard cycle != nil, let text = forecast?.resetCountdownText, !text.isEmpty else {
            return "Syncing reset window..."
        }
        return text
    }

    /// One writer. Publishes engine outputs. A missing current-cycle forecast stays on Syncing.
    func publishWidgetSnapshot(now: Date) {
        let known = cycle != nil && forecast != nil
        let usage = ForecastDisplay.visibleUsagePercent(
            forecastPercent: forecast?.usagePercent,
            cycleReset: cycle?.reset,
            now: now
        )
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
