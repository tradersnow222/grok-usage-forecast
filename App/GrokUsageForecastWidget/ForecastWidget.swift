import SwiftUI
import WidgetKit

struct ForecastWidgetEntry: TimelineEntry {
    let date: Date
    let snapshot: WidgetForecastSnapshot
}

struct ForecastTimelineProvider: TimelineProvider {
    func placeholder(in context: Context) -> ForecastWidgetEntry {
        ForecastWidgetEntry(date: Date(), snapshot: .placeholder)
    }

    func getSnapshot(in context: Context, completion: @escaping (ForecastWidgetEntry) -> Void) {
        completion(entry())
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<ForecastWidgetEntry>) -> Void) {
        let current = entry()
        let refresh = current.date.addingTimeInterval(15 * 60)
        completion(Timeline(entries: [current], policy: .after(refresh)))
    }

    private func entry() -> ForecastWidgetEntry {
        ForecastWidgetEntry(date: Date(), snapshot: WidgetSnapshotStore.readDefault())
    }
}

struct ForecastWidget: Widget {
    private let kind = "GrokUsageForecast"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: ForecastTimelineProvider()) { entry in
            ForecastWidgetView(entry: entry)
        }
        .configurationDisplayName(AppBranding.displayName)
        .description("Percent left and a safe daily pace.")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

@main
struct GrokUsageForecastWidgetBundle: WidgetBundle {
    var body: some Widget {
        ForecastWidget()
    }
}
