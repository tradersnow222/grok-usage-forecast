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
        let snapshot = WidgetForecastSnapshot.hostSnapshot(
            isSignedIn: isSignedIn,
            forecast: forecast,
            cycleReset: cycle?.reset,
            sparkline: sparkSamples.map(\.percent),
            updatedAt: lastUpdated,
            now: now,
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
