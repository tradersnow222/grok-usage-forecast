import Foundation
import GrokUsageForecast
#if canImport(WidgetKit)
import WidgetKit
#endif

extension UsageForecastModel {
    var percentLeftValue: Double? {
        guard isSignedIn else { return nil }
        if let forecast {
            return forecast.percentLeft
        }
        guard cycle == nil, let latestUsagePercent else { return nil }
        return ForecastDisplay.percentLeft(usagePercent: latestUsagePercent)
    }

    var percentLeftText: String? {
        percentLeftValue.map(ForecastDisplay.percentLeftText)
    }

    /// Safe pace stays unknown until a real cycle exists. The number is the engine output.
    var safePaceText: String? {
        guard isSignedIn, cycle != nil, let forecast else { return nil }
        return ForecastDisplay.safePaceText(forecast.safeDailyPacePercent)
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
            safeDailyPacePercent: known ? forecast?.safeDailyPacePercent : nil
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
