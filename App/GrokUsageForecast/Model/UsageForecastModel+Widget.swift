import Foundation
import GrokUsageForecast
#if canImport(WidgetKit)
import WidgetKit
#endif

extension UsageForecastModel {
    var percentLeftValue: Double? {
        guard isSignedIn, let forecast else { return nil }
        return ForecastDisplay.percentLeft(usagePercent: forecast.usagePercent)
    }

    var percentLeftText: String? {
        percentLeftValue.map(ForecastDisplay.percentLeftText)
    }

    var safePaceText: String? {
        guard let percentLeftValue, let cycle else { return nil }
        let pace = ForecastDisplay.safeDailyPacePercent(
            percentLeft: percentLeftValue,
            now: Date(),
            reset: cycle.reset
        )
        return ForecastDisplay.safePaceText(pace)
    }

    /// Countdown when the cycle is known. Unknown cycles stay on the syncing copy.
    var resetLine: String {
        guard cycle != nil, let text = forecast?.resetCountdownText, !text.isEmpty else {
            return "Syncing reset window..."
        }
        return text
    }

    func publishWidgetSnapshot(now: Date) {
        let known = cycle != nil
        let snapshot = WidgetForecastSnapshot.assembled(
            isSignedIn: isSignedIn,
            usagePercent: forecast?.usagePercent,
            projectedEndPercent: forecast?.projectedPercentAtReset,
            band: forecast?.band,
            runOutText: forecast?.runOutAt == nil ? nil : forecast?.heroTitle,
            resetText: known ? forecast?.resetCountdownText : nil,
            cycleKnown: known,
            sparkline: sparkSamples.map(\.percent),
            updatedAt: lastUpdated,
            now: now,
            reset: cycle?.reset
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
